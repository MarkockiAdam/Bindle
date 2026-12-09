import CryptoKit
import Foundation

struct FileInfo: Identifiable, Hashable {
    let url: URL
    let size: Int64
    let modified: Date
    let added: Date?
    var id: URL { url }
}

/// One card in Clean Up. `safe` cards start with everything ticked; "your call" cards start empty.
struct Finding: Identifiable, Equatable {
    enum Kind: Hashable { case duplicates, installers, screenshots, oldDownloads, large }
    let kind: Kind
    let title: String
    let reason: String
    let icon: String
    let safe: Bool
    var groups: [[FileInfo]]   // duplicates: one group per set of identical files, keeper first; other cards: one group
    var id: Kind { kind }
    var files: [FileInfo] { groups.flatMap { $0 } }
    /// Space this card can free. For duplicates the kept copy doesn't count.
    var bytes: Int64 { groups.reduce(0) { $0 + $1.dropFirst(kind == .duplicates ? 1 : 0).reduce(0) { $0 + $1.size } } }
}

enum Cleanup {
    static var homeRoots: [URL] {
        ["Desktop", "Documents", "Downloads", "Pictures", "Movies", "Music"].map { URL.homeDirectory.appendingPathComponent($0) }
    }

    /// The whole scan, off the main thread. Stops early if the task is cancelled (sheet closed, scope changed).
    static func run(_ roots: [URL], status: @escaping @Sendable (String) -> Void) async -> [Finding] {
        let all = files(in: roots, status: status)
        status("Comparing contents…")
        let copies = duplicates(all)
        let dupCard = Finding(kind: .duplicates, title: "Duplicates",
                              reason: "Byte-for-byte identical files. The first copy in each set is kept; the others go to the Trash.",
                              icon: "doc.on.doc", safe: true, groups: copies)
        return ([dupCard] + findings(all)).filter { !$0.groups.isEmpty }
    }

    private static let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey,
                                                    .addedToDirectoryDateKey, .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]

    /// Walks the folders once. Skips hidden files, app and library bundles, and anything only in iCloud
    /// (reading it would download it).
    static func files(in roots: [URL], status: @Sendable (String) -> Void = { _ in }) -> [FileInfo] {
        var out: [FileInfo] = []
        for root in roots {
            guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: Array(keys),
                                                              options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            while let url = walker.nextObject() as? URL {
                if Task.isCancelled { return out }
                guard let v = try? url.resourceValues(forKeys: keys), v.isRegularFile == true else { continue }
                if v.isUbiquitousItem == true, v.ubiquitousItemDownloadingStatus != .current { continue }
                out.append(FileInfo(url: url, size: Int64(v.fileSize ?? 0), modified: v.contentModificationDate ?? .distantPast,
                                    added: v.addedToDirectoryDate))
                if out.count % 500 == 0 { status("Looking through \(out.count.formatted()) files…") }
            }
        }
        return out
    }

    /// Same size, then same first 64 KB, then same full SHA-256. Only the few real candidates are read in full.
    static func duplicates(_ files: [FileInfo], minSize: Int64 = 100_000) -> [[FileInfo]] {
        var groups: [[FileInfo]] = []
        let sameSize = Dictionary(grouping: files.filter { $0.size >= minSize }, by: \.size).values.filter { $0.count > 1 }
        for candidates in sameSize {
            if Task.isCancelled { break }
            for sameHead in Dictionary(grouping: candidates, by: { hash($0.url, limit: 65_536) })
                .filter({ $0.key != nil && $0.value.count > 1 }).values {
                if sameHead[0].size <= 65_536 { groups.append(sameHead); continue }
                groups += Dictionary(grouping: sameHead, by: { hash($0.url, limit: nil) })
                    .filter { $0.key != nil && $0.value.count > 1 }.values
            }
        }
        return groups.map(keeperFirst).sorted { $0[0].size * Int64($0.count - 1) > $1[0].size * Int64($1.count - 1) }
    }

    static func hash(_ url: URL, limit: Int?) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var sha = SHA256(), read = 0
        while limit.map({ read < $0 }) ?? true {
            let want = min(1 << 20, limit.map { $0 - read } ?? 1 << 20)
            guard let chunk = try? handle.read(upToCount: want), !chunk.isEmpty else { break }
            sha.update(data: chunk)
            read += chunk.count
        }
        return sha.finalize().description
    }

    /// The copy to keep goes first: one whose name doesn't look copied ("copy", "(1)", " 2"), outside Downloads, oldest.
    static func keeperFirst(_ group: [FileInfo]) -> [FileInfo] {
        func score(_ f: FileInfo) -> (Int, Int, Date) {
            let name = f.url.deletingPathExtension().lastPathComponent.lowercased()
            let copied = name.contains("copy") || name.range(of: #"[ (]\d{1,2}\)?$"#, options: .regularExpression) != nil
            return (copied ? 1 : 0, f.url.path.contains("/Downloads/") ? 1 : 0, f.modified)
        }
        return group.sorted { score($0) < score($1) }
    }

    static func findings(_ files: [FileInfo], now: Date = .now) -> [Finding] {
        let home = URL.homeDirectory.path
        let downloads = home + "/Downloads/", desktop = home + "/Desktop/"
        func olderThan(_ days: Double, _ f: FileInfo) -> Bool { (f.added ?? f.modified) < now.addingTimeInterval(-days * 86_400) }
        func card(_ kind: Finding.Kind, _ title: String, _ icon: String, _ safe: Bool, _ reason: String, _ list: [FileInfo]) -> Finding {
            Finding(kind: kind, title: title, reason: reason, icon: icon, safe: safe,
                    groups: list.isEmpty ? [] : [list.sorted { $0.size > $1.size }])
        }

        let installers = files.filter {
            $0.url.path.hasPrefix(downloads) && ["dmg", "pkg", "mpkg", "iso"].contains($0.url.pathExtension.lowercased())
        }
        let shotPrefixes = ["screenshot", "screen shot", "cleanshot", "zrzut ekranu"]
        let screenshots = files.filter { f in
            let name = f.url.lastPathComponent.lowercased()
            return (f.url.path.hasPrefix(desktop) || f.url.path.hasPrefix(downloads))
                && shotPrefixes.contains { name.hasPrefix($0) } && olderThan(30, f)
        }
        let taken = Set((installers + screenshots).map(\.url))
        let oldDownloads = files.filter { $0.url.path.hasPrefix(downloads) && !taken.contains($0.url) && olderThan(90, $0) }
        let large = files.filter { $0.size >= 500_000_000 && $0.modified < now.addingTimeInterval(-180 * 86_400) }

        return [
            card(.installers, "Installers", "shippingbox", true,
                 "Disk images and installer packages in Downloads. Once the app is installed, these aren't needed.", installers),
            card(.screenshots, "Old screenshots", "camera.viewfinder", false,
                 "Screenshots on your Desktop or in Downloads that are more than a month old.", screenshots),
            card(.oldDownloads, "Old downloads", "arrow.down.circle", false,
                 "Files that have sat in Downloads for over three months.", oldDownloads),
            card(.large, "Large, untouched files", "externaldrive", false,
                 "Files over 500 MB that haven't changed in six months.", large),
        ]
    }
}

/// Clean Up's state: the scan result, what's ticked, and progress text.
@MainActor @Observable final class CleanupModel {
    private(set) var findings: [Finding]?
    private(set) var status = "Starting…"
    var marked: Set<URL> = []
    @ObservationIgnored private var task: Task<Void, Never>?

    func scan(_ roots: [URL]) {
        task?.cancel()
        findings = nil
        status = "Starting…"
        task = Task {
            let result = await Cleanup.run(roots) { text in Task { @MainActor in self.status = text } }
            guard !Task.isCancelled else { return }
            findings = result
            // Safe cards start ticked; for duplicates everything except the kept copy.
            marked = Set(result.filter(\.safe).flatMap { f in f.groups.flatMap { $0.dropFirst(f.kind == .duplicates ? 1 : 0) } }.map(\.url))
        }
    }

    func cancel() { task?.cancel() }

    /// Drops trashed files. A duplicate set with one file left is no longer a duplicate.
    func remove(_ urls: Set<URL>) {
        findings = findings?.compactMap { f in
            var f = f
            f.groups = f.groups.map { $0.filter { !urls.contains($0.url) } }.filter { $0.count > (f.kind == .duplicates ? 1 : 0) }
            return f.groups.isEmpty ? nil : f
        }
        marked.subtract(urls)
    }
}
