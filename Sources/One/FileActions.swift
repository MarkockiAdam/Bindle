import AppKit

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
