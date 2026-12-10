import AppKit
import CoreServices
import ImageIO
import SwiftUI

/// Finder's everyday file actions that aren't moves or copies: duplicate, compress, alias, open with.
/// The folder watcher shows the results; these only make them and say what happened.
extension Browser {
    /// "Report copy.pdf" beside "Report.pdf", like Finder; "Report copy 2.pdf" if that's taken.
    func duplicate(_ urls: [URL]) {
        var made: [URL] = []
        for source in urls {
            let ext = source.pathExtension, base = source.deletingPathExtension().lastPathComponent + " copy"
            let target = uniqueURL(source.deletingLastPathComponent().appendingPathComponent(ext.isEmpty ? base : "\(base).\(ext)"))
            do { try FileManager.default.copyItem(at: source, to: target); made.append(target) }
            catch { toast = Toast(text: "Couldn\u{2019}t duplicate \u{201C}\(source.lastPathComponent)\u{201D}: \(error.localizedDescription)"); break }
        }
        guard !made.isEmpty else { return }
        selection = Set(made)
        toast = Toast(text: "Duplicated \(plural(made.count))", undo: { [weak self] in self?.trash(made) })
    }

    /// One item becomes "Name.zip"; several become "Archive.zip", both beside the originals.
    func compress(_ urls: [URL]) {
        guard let first = urls.first else { return }
        let dir = first.deletingLastPathComponent()
        let zip = uniqueURL(dir.appendingPathComponent(urls.count == 1 ? "\(first.lastPathComponent).zip" : "Archive.zip"))
        let process = Process()
        if urls.count == 1 {   // ditto keeps resource forks and extended attributes, as Finder's own Compress does
            process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            process.arguments = ["-c", "-k", "--sequesterRsrc", "--keepParent", first.path, zip.path]
        } else {
            process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
            process.currentDirectoryURL = dir
            process.arguments = ["-r", "-y", "-q", zip.path] + urls.map(\.lastPathComponent)
        }
        toast = Toast(text: "Compressing \(plural(urls.count))\u{2026}")
        process.terminationHandler = { done in
            let ok = done.terminationStatus == 0
            Task { @MainActor [weak self] in
                guard let self else { return }
                if ok { self.selection = [zip]; self.toast = Toast(text: "Made \u{201C}\(zip.lastPathComponent)\u{201D}") }
                else { self.toast = Toast(text: "Couldn\u{2019}t compress \(plural(urls.count)).") }
            }
        }
        do { try process.run() } catch { toast = Toast(text: "Couldn\u{2019}t compress: \(error.localizedDescription)") }
    }

    /// A Finder alias: follows the original even if it's moved or renamed.
    func makeAlias(_ urls: [URL]) {
        var made: [URL] = []
        for source in urls {
            let target = uniqueURL(source.deletingLastPathComponent().appendingPathComponent("\(source.lastPathComponent) alias"))
            do {
                let data = try source.bookmarkData(options: .suitableForBookmarkFile, includingResourceValuesForKeys: nil, relativeTo: nil)
                try URL.writeBookmarkData(data, to: target)
                made.append(target)
            } catch { toast = Toast(text: "Couldn\u{2019}t make an alias: \(error.localizedDescription)"); break }
        }
        if !made.isEmpty { selection = Set(made); toast = Toast(text: "Made \(plural(made.count, "alias"))") }
    }

    func getInfo(_ urls: [URL]) {
        selection = Set(urls)
        inspector = true
    }
}

/// Every app that can open these, default first, like Finder's Open With.
enum OpenWith {
    static func apps(for urls: [URL]) -> (preferred: URL?, others: [URL]) {
        guard let first = urls.first else { return (nil, []) }
        let preferred = NSWorkspace.shared.urlForApplication(toOpen: first)
        let all = NSWorkspace.shared.urlsForApplications(toOpen: first)
        var seen = Set<String>()
        let others = all.filter { $0 != preferred && seen.insert(FileManager.default.displayName(atPath: $0.path)).inserted }
            .sorted { name($0).localizedStandardCompare(name($1)) == .orderedAscending }
        return (preferred, others)
    }

    static func name(_ app: URL) -> String {
        FileManager.default.displayName(atPath: app.path).replacingOccurrences(of: ".app", with: "")
    }

    static func open(_ urls: [URL], with app: URL) {
        NSWorkspace.shared.open(urls, withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }
}

/// One line of the Info panel's details: "Dimensions  4032 × 3024".
struct InfoRow: Hashable, Sendable { let label: String, value: String }

/// What the Info panel adds under Size and dates: what's inside, what it is (from Spotlight), where it lives,
/// and what you can do with it. Only rows that have something to say.
func moreInfo(_ url: URL, isFolder: Bool) -> [InfoRow] {
    var rows: [InfoRow] = []
    func add(_ label: String, _ value: String?) { if let value, !value.isEmpty { rows.append(InfoRow(label: label, value: value)) } }
    let keys: Set<URLResourceKey> = [.isApplicationKey, .isWritableKey, .isHiddenKey, .tagNamesKey, .isAliasFileKey,
                                     .volumeLocalizedNameKey, .volumeAvailableCapacityForImportantUsageKey]
    let values = try? url.resourceValues(forKeys: keys)
    let isApp = values?.isApplication ?? false

    if isFolder && !isApp, let inside = try? FileManager.default.contentsOfDirectory(atPath: url.path) {
        add("Contains", plural(inside.filter { !$0.hasPrefix(".") }.count))
    }
    if let md = MDItemCreateWithURL(nil, url as CFURL) {
        func number(_ key: CFString) -> Double? { (MDItemCopyAttribute(md, key) as? NSNumber)?.doubleValue }
        if let w = number(kMDItemPixelWidth), let h = number(kMDItemPixelHeight), w > 0 { add("Dimensions", "\(Int(w)) × \(Int(h))") }
        if let d = number(kMDItemDurationSeconds), d > 0 {
            let f = DateComponentsFormatter(); f.allowedUnits = d >= 3600 ? [.hour, .minute, .second] : [.minute, .second]
            f.zeroFormattingBehavior = .pad; add("Duration", f.string(from: d))
        }
        if let n = number(kMDItemNumberOfPages), n > 0 { add("Pages", "\(Int(n))") }
        if isApp { add("Version", MDItemCopyAttribute(md, kMDItemVersion) as? String) }
        if let from = (MDItemCopyAttribute(md, kMDItemWhereFroms) as? [String])?.lazy.compactMap({ URL(string: $0)?.host() }).first {
            add("From", from.hasPrefix("www.") ? String(from.dropFirst(4)) : from)
        }
        if let used = MDItemCopyAttribute(md, kMDItemLastUsedDate) as? Date { add("Opened", shortDate(used)) }
    }
    // Spotlight skips some places (and new files for a moment): images still say their size.
    if !isFolder, !rows.contains(where: { $0.label == "Dimensions" }), let src = CGImageSourceCreateWithURL(url as CFURL, nil),
       let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
       let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int {
        rows.insert(InfoRow(label: "Dimensions", value: "\(w) × \(h)"), at: 0)
    }
    if !isFolder, !isApp, let app = NSWorkspace.shared.urlForApplication(toOpen: url) { add("Opens with", OpenWith.name(app)) }
    if values?.isAliasFile == true, let original = try? URL(resolvingAliasFileAt: url) { add("Original", original.friendlyPath) }
    if let tags = values?.tagNames, !tags.isEmpty { add("Tags", tags.joined(separator: ", ")) }
    if let disk = values?.volumeLocalizedName {
        let free = values?.volumeAvailableCapacityForImportantUsage.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) }
        add("Disk", free.map { "\(disk), \($0) free" } ?? disk)
    }
    add("Access", values?.isWritable == false ? "Read only" : "Read and write")
    if values?.isHidden == true { add("Hidden", "Yes") }
    return rows
}

/// The Trash: your own, plus the one on every other disk (files trashed from an external disk stay on it).
enum TrashCan {
    static let home = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".Trash")

    static var folders: [URL] {
        let disks = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) ?? []
        return [home] + disks.filter { $0.path != "/" }.map { $0.appendingPathComponent(".Trashes/\(getuid())") }
    }

    /// Is this folder a Trash (where New Folder makes no sense and Empty Trash does)?
    static func contains(_ url: URL) -> Bool { folders.contains { $0.standardizedFileURL.path == url.standardizedFileURL.path } }

    /// Everything waiting in these Trash folders, except Finder's bookkeeping.
    static func items(in folders: [URL]) -> [URL] {
        folders.flatMap { (try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)) ?? [] }
            .filter { $0.lastPathComponent != ".DS_Store" }
    }

    /// Erases them for good. Returns how many went and how many wouldn't (locked, or in use).
    nonisolated static func empty(_ folders: [URL]) -> (removed: Int, failed: Int) {
        var removed = 0, failed = 0
        for url in items(in: folders) {
            do { try FileManager.default.removeItem(at: url); removed += 1 } catch { failed += 1 }
        }
        return (removed, failed)
    }
}

extension Browser {
    /// Empty Trash, after asking: it can't be undone. Asks as a sheet on this window, like Finder.
    func emptyTrash() {
        let count = TrashCan.items(in: TrashCan.folders).count
        guard count > 0 else { toast = Toast(text: "The Trash is already empty."); return }
        let alert = NSAlert()
        alert.messageText = "Empty the Trash?"
        alert.informativeText = "\(plural(count)) will be erased for good. You can\u{2019}t undo this."
        alert.alertStyle = .warning
        let erase = alert.addButton(withTitle: "Empty Trash")
        erase.hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        let go: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            let folders = TrashCan.folders
            Task { @MainActor [weak self] in
                let result = await Task.detached(priority: .userInitiated) { TrashCan.empty(folders) }.value
                guard let self else { return }
                self.toast = Toast(text: result.failed == 0 ? "Emptied the Trash."
                    : "Emptied the Trash, except \(plural(result.failed)) that couldn\u{2019}t be erased (locked or in use).")
                if TrashCan.contains(self.url) { withAnimation(Motion.settle) { self.load() } }
            }
        }
        if let window { alert.beginSheetModal(for: window, completionHandler: go) } else { go(alert.runModal()) }
    }
}
