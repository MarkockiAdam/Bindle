import AppKit
import SwiftUI

extension URL {
    /// One canonical form for folders, so sidebar, history and selection all compare equal.
    var dir: URL { URL(fileURLWithPath: path, isDirectory: true) }
    var isFolder: Bool {
        let v = try? resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .isAliasFileKey])
        if v?.isAliasFile == true { let to = destination; return to != self && to.isFolder }
        return (v?.isDirectory ?? false) && !(v?.isPackage ?? false)
    }
    /// Where a link or alias leads (the "Applications" shortcut in an installer's disk); anything else is itself.
    var destination: URL {
        guard (try? resourceValues(forKeys: [.isAliasFileKey]))?.isAliasFile == true else { return self }
        return (try? URL(resolvingAliasFileAt: self, options: [.withoutUI, .withoutMounting])) ?? self
    }
    /// "~/Documents/Work" instead of "/Users/me/Documents/Work".
    var tildePath: String { (path as NSString).abbreviatingWithTildeInPath }
}

func plural(_ n: Int, _ word: String = "item") -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }

func uniqueURL(_ url: URL) -> URL {
    let base = url.deletingPathExtension().lastPathComponent, ext = url.pathExtension
    var candidate = url, n = 2
    while FileManager.default.fileExists(atPath: candidate.path) {
        let name = ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"
        candidate = url.deletingLastPathComponent().appendingPathComponent(name)
        n += 1
    }
    return candidate
}

struct FileItem: Identifiable, Hashable {
    let url: URL
    let name: String
    let isFolder: Bool
    let size: Int64      // -1 for folders so they sort together
    let modified: Date
    var id: URL { url }

    /// "Kind" is ~90% of the cost of listing a folder (335 ms of 370 for 10,000 files), so it's read
    /// only for rows actually on screen; the URL caches it after the first look.
    var kind: String { (try? url.resourceValues(forKeys: [.localizedTypeDescriptionKey]))?.localizedTypeDescription ?? "" }

    static let keys: Set<URLResourceKey> = [.isDirectoryKey, .isPackageKey, .isAliasFileKey, .fileSizeKey, .contentModificationDateKey]

    init(_ url: URL) {
        let v = try? url.resourceValues(forKeys: Self.keys)
        self.url = url
        name = url.lastPathComponent
        isFolder = v?.isAliasFile == true ? url.isFolder : (v?.isDirectory ?? false) && !(v?.isPackage ?? false)
        size = isFolder ? -1 : Int64(v?.fileSize ?? 0)
        modified = v?.contentModificationDate ?? .distantPast
    }

    var sizeText: String { isFolder ? "--" : ByteCountFormatter.string(fromByteCount: size, countStyle: .file) }
    var icon: NSImage { NSWorkspace.shared.icon(forFile: url.path) }
}

struct Toast: Identifiable {
    let id = UUID()
    let text: String
    var undo: (() -> Void)?
}

enum Pins {
    static var list: [String] { (UserDefaults.standard.string(forKey: "pins") ?? "").split(separator: "\n").map(String.init) }
    static func add(_ url: URL) { if !list.contains(url.path) { save(list + [url.path]) } }
    static func remove(_ path: String) { save(list.filter { $0 != path }) }
    private static func save(_ paths: [String]) { UserDefaults.standard.set(paths.joined(separator: "\n"), forKey: "pins") }
}

/// One window's state: where you are, what's selected, and every file operation.
@MainActor @Observable final class Browser {
    enum Mode: String { case list, grid }

    private(set) var url: URL
    private(set) var items: [FileItem] = []
    private(set) var error: String?
    var selection: Set<URL> = []
    var sortOrder = [KeyPathComparator(\FileItem.name, comparator: .localizedStandard)] { didSet { sort() } }
    var showHidden = UserDefaults.standard.bool(forKey: "showHidden") {
        didSet { UserDefaults.standard.set(showHidden, forKey: "showHidden"); load() }
    }
    var mode = Mode(rawValue: UserDefaults.standard.string(forKey: "mode") ?? "") ?? .list {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: "mode") }
    }
    var palette = false
    /// What search opens with, from Home's example searches.
    var paletteText = ""
    /// Home: the greeting, search and shelves, shown in place of a folder.
    var home = false
    var inspector = false
    var preview: URL?
    var renaming: URL?
    var cleaning = false
    var savingWorkspace = false
    var toast: Toast?
    var job: Job?
    /// Stops the latest copy. ponytail: one Stop per window; two overlapping copies would need a list of jobs.
    @ObservationIgnored var stopJob = StopFlag()
    /// Search was opened by the global shortcut, so closing it should hand focus back to the previous app.
    var summoned = false

    @ObservationIgnored weak var window: NSWindow?
    /// Set while the window is split: the pane across, and the window's own handlers.
    @ObservationIgnored weak var other: Browser?
    @ObservationIgnored var switchPane: (() -> Void)?
    @ObservationIgnored var toggleSplit: (() -> Void)?

    @ObservationIgnored weak var undo: UndoManager?
    @ObservationIgnored private var back: [URL] = []
    @ObservationIgnored private var forward: [URL] = []
    @ObservationIgnored private var watcher: DispatchSourceFileSystemObject?
    @ObservationIgnored private var watched: URL?
    @ObservationIgnored private var reloadSoon: DispatchWorkItem?
    @ObservationIgnored private var typed = ""
    @ObservationIgnored private var typedAt = Date.distantPast

    init(url: URL = URL.homeDirectory) {
        self.url = url.dir
        load()
    }

    var canGoBack: Bool { !back.isEmpty }
    var canGoForward: Bool { !forward.isEmpty }
    var selectedURLs: [URL] { items.filter { selection.contains($0.url) }.map(\.url) }
    var selectedItem: FileItem? { selection.count == 1 ? items.first { selection.contains($0.url) } : nil }

    // MARK: Navigation

    func go(_ new: URL, select: URL? = nil) {
        let new = new.destination.dir
        home = false
        renaming = nil   // leaving a folder drops a half-typed name rather than blocking every shortcut
        if new != url {
            back.append(url)
            forward.removeAll()
            url = new
            load()
        }
        selection = select.flatMap { s in items.first { $0.url.path == s.path }.map { [$0.url] } } ?? []
    }

    /// A fresh window's saved folder arriving late: jump there with no Back step. Once you've browsed, it's ignored.
    func restore(_ path: String) {
        guard path != url.path, back.isEmpty else { return }
        url = URL(fileURLWithPath: path)
        load()
    }

    func goBack() {
        guard let previous = back.popLast() else { return }
        forward.append(url)
        let from = url
        url = previous
        load()
        selection = items.first { $0.url.path == from.path }.map { [$0.url] } ?? []
    }

    func goForward() {
        guard let next = forward.popLast() else { return }
        back.append(url)
        url = next
        load()
        selection = []
    }

    func goUp() {
        guard url.path != "/" else { return }
        go(url.deletingLastPathComponent(), select: url)
    }

    func load() {
        // The folder was deleted, renamed or its disk ejected (or a relaunch restored one that's gone):
        // land on the nearest folder that still exists instead of an error page.
        var dir = url
        while !FileManager.default.fileExists(atPath: dir.path), dir.path != "/" { dir = dir.deletingLastPathComponent() }
        if dir.path != url.path { url = dir.dir }
        let options: FileManager.DirectoryEnumerationOptions = showHidden ? [] : [.skipsHiddenFiles]
        do {
            items = try FileManager.default
                .contentsOfDirectory(at: url, includingPropertiesForKeys: Array(FileItem.keys), options: options)
                .map(FileItem.init)
            error = nil
        } catch {
            items = []
            self.error = error.localizedDescription
        }
        sort()
        let paths = Set(items.map(\.url))
        selection = selection.filter(paths.contains)
        watch()
    }

    private func sort() {
        items.sort(using: sortOrder)
        items = items.filter(\.isFolder) + items.filter { !$0.isFolder }
    }

    /// Reload when the folder changes on disk (downloads landing, other apps saving).
    private func watch() {
        guard watched != url else { return }
        watcher?.cancel()
        watched = url
        let fd = Darwin.open(url.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .delete, .rename], queue: .main)
        source.setEventHandler { [weak self, weak source] in
            MainActor.assumeIsolated {
                guard let self else { return }
                // The folder itself went away: watch afresh wherever load() lands.
                if let data = source?.data, !data.isDisjoint(with: [.delete, .rename]) { self.watched = nil }
                self.reloadSoon?.cancel()
                // A download or a big copy fires hundreds of events: reload once things settle,
                // and let changes made elsewhere ease into place instead of jumping.
                let work = DispatchWorkItem { [weak self] in
                    MainActor.assumeIsolated { withAnimation(Motion.settle) { self?.load() } }
                }
                self.reloadSoon = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
            }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        watcher = source
    }

    // MARK: Selection

    /// Grid clicks: plain, ⌘ toggle, ⇧ range, double-click opens. Uses the real click count so single clicks never wait.
    func click(_ target: URL) {
        let event = NSApp.currentEvent
        let flags = event?.modifierFlags ?? []
        if event?.clickCount == 2 { open([target]) }
        else if flags.contains(.command) { selection.formSymmetricDifference([target]) }
        else if flags.contains(.shift), let anchor = items.firstIndex(where: { selection.contains($0.url) }),
                let end = items.firstIndex(where: { $0.url == target }) {
            selection = Set(items[min(anchor, end)...max(anchor, end)].map(\.url))
        } else { selection = [target] }
    }

    func moveSelection(by delta: Int) {
        let current = items.lastIndex { selection.contains($0.url) }
        let next = current.map { $0 + delta } ?? 0
        guard items.indices.contains(next) else { return }
        selection = [items[next].url]
    }

    func typeSelect(_ text: String) {
        typed = Date.now.timeIntervalSince(typedAt) < 1 ? typed + text : text
        typedAt = .now
        if let hit = items.first(where: { $0.name.lowercased().hasPrefix(typed.lowercased()) }) { selection = [hit.url] }
    }

    func togglePreview() { preview = preview == nil ? selectedURLs.first : nil }

    /// Space: part of the name being typed (within a second), otherwise Quick Look.
    func space() {
        if Date.now.timeIntervalSince(typedAt) < 1, !typed.isEmpty { typeSelect(" ") } else { togglePreview() }
    }

    // MARK: File operations

    func open(_ urls: [URL]) {
        if NSEvent.modifierFlags.contains(.command), urls.allSatisfy(\.isFolder) { urls.forEach(openTab) }
        else if urls.count == 1, let only = urls.first, only.isFolder { go(only) }
        else { urls.forEach(DiskImages.open) }
    }

    /// Returns the undo, so callers with their own UI (Clean Up) can offer it too.
    @discardableResult func trash(_ urls: [URL]) -> (() -> Void)? {
        var moved: [(from: URL, to: URL)] = []
        var failure: Error?
        for url in urls {
            var result: NSURL?
            do {
                try FileManager.default.trashItem(at: url, resultingItemURL: &result)
                if let result { moved.append((url, result as URL)) }
            } catch { failure = error }
        }
        guard !moved.isEmpty else {
            if let failure { toast = Toast(text: failure.localizedDescription) }
            return nil
        }
        // Put each file back; if its name was taken meanwhile, alongside it. Say so if anything couldn't come back.
        let restore = { [weak self] in
            var lost = 0
            for m in moved {
                do { try FileManager.default.moveItem(at: m.to, to: uniqueURL(m.from)) } catch { lost += 1 }
            }
            if lost > 0 { self?.toast = Toast(text: "\(plural(lost)) couldn\u{2019}t be put back. They\u{2019}re still in the Trash.") }
        }
        undo?.registerUndo(withTarget: self) { _ in restore() }
        undo?.setActionName("Move to Trash")
        let note = failure.map { " \(plural(urls.count - moved.count)) couldn\u{2019}t be moved: \($0.localizedDescription)" } ?? ""
        toast = Toast(text: "Moved \(plural(moved.count)) to Trash.\(note)", undo: restore)
        return restore
    }

    func newFolder() {
        let folder = uniqueURL(url.appendingPathComponent("untitled folder"))
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
            withAnimation(Motion.settle) { load() }
            let made = items.first { $0.url.path == folder.path }?.url ?? folder   // the listed URL, so the row can match it
            selection = [made]
            renaming = made
        } catch { toast = Toast(text: error.localizedDescription) }
    }

    func rename(_ target: URL, to name: String) {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name != target.lastPathComponent, !name.contains("/") else { return }
        let dest = target.deletingLastPathComponent().appendingPathComponent(name)
        let caseOnly = name.lowercased() == target.lastPathComponent.lowercased()   // "note" → "Note" is the same name to the disk
        if !caseOnly, FileManager.default.fileExists(atPath: dest.path) {
            toast = Toast(text: "There\u{2019}s already an item named \u{201C}\(name)\u{201D}")
            return
        }
        do {
            if caseOnly { guard Darwin.rename(target.path, dest.path) == 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) } }
            else { try FileManager.default.moveItem(at: target, to: dest) }
            undo?.registerUndo(withTarget: self) { browser in
                do { try FileManager.default.moveItem(at: dest, to: target) }
                catch { browser.toast = Toast(text: "Couldn\u{2019}t undo the rename: \(error.localizedDescription)") }
            }
            withAnimation(Motion.settle) { load() }   // a renamed item slides to its new place
            selection = Set(items.filter { $0.url.path == dest.path }.map(\.url))
        } catch { toast = Toast(text: error.localizedDescription) }
    }

    /// Dropped files: move within a disk, copy across disks (like Finder). Hold ⌥ to always copy.
    /// A drop into this folder, or onto a folder inside it. Same disk moves, another disk copies, ⌥ always copies.
    func receive(_ urls: [URL], into target: URL? = nil) {
        let dir = target?.destination ?? url
        // Never into itself or one of its own subfolders (a recursive copy into itself would never end).
        let urls = urls.filter { dir.path != $0.path && !dir.path.hasPrefix($0.path + "/") }
        transfer(urls, into: dir, move: !NSEvent.modifierFlags.contains(.option), copyAcrossDisks: true)
    }

    /// ⌘C: real file references, so Finder, Mail and other apps can paste them too.
    func copyFiles(_ urls: [URL], to board: NSPasteboard = .general) {
        board.clearContents()
        board.writeObjects(urls as [NSURL])
        toast = Toast(text: "Copied \(plural(urls.count))")
    }

    /// ⌘V: copies whatever files are on the clipboard (from Bindle, Finder or anywhere) into this folder.
    func pasteFiles(from board: NSPasteboard = .general) {
        transfer(Self.files(on: board), move: false)
    }

    static func files(on board: NSPasteboard) -> [URL] {
        board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    /// F5 / F6: the selection goes to the folder open in the other pane.
    func sendToOther(move: Bool) {
        guard let other else { return }
        transfer(selectedURLs, into: other.url, move: move)
    }

    /// `copyAcrossDisks`: a dragged move only moves within one disk and copies to another, like Finder. F6 moves everywhere.
    private func transfer(_ urls: [URL], into target: URL? = nil, move: Bool, copyAcrossDisks: Bool = false) {
        let dir = target ?? url
        let jobs = urls.filter { source in
            dir.path != source.path && !dir.path.hasPrefix(source.path + "/")   // never into itself: a copy would nest forever
                && !(move && source.deletingLastPathComponent().path == dir.path)
        }
        guard !jobs.isEmpty else { return }
        // Moves on one disk are instant renames; everything else is a copy we can measure (and, for a move, delete after).
        let renames = move ? jobs.filter { sameVolume($0, dir) } : []
        // What actually happens to the originals: a drag to another disk copies, so it must say "Copying".
        let moving = move && (!copyAcrossDisks || renames.count == jobs.count)
        let title = "\(moving ? "Moving" : "Copying") \(jobs.count == 1 ? "\u{201C}\(jobs[0].lastPathComponent)\u{201D}" : plural(jobs.count))"
        let stop = StopFlag()
        stopJob = stop
        let over = StopFlag()   // set on the main actor when the job ends, so a late progress update can't bring the bar back
        Task.detached {
            let copies = jobs.filter { !renames.contains($0) }
            let total = copies.reduce(0) { $0 + byteCount($1) }
            if let free = freeSpace(dir), total > free {
                let f = ByteCountFormatter()
                let text = "Not enough space: needs \(f.string(fromByteCount: total)), \(f.string(fromByteCount: free)) free"
                await MainActor.run { self.toast = Toast(text: text) }
                return
            }
            let started = Date.now
            var done: Int64 = 0, lastShown = Date.distantPast, finished = 0
            var failure: Error?
            var renamed: [(from: URL, to: URL)] = []   // moves on one disk, which Undo can simply put back

            for source in jobs {
                let dest = uniqueURL(dir.appendingPathComponent(source.lastPathComponent))
                do {
                    if renames.contains(source) { try FileManager.default.moveItem(at: source, to: dest); renamed.append((source, dest)) }
                    else {
                        let base = done
                        try copyItem(source, to: dest) { copied in
                            done = base + copied
                            // Quick copies finish before a bar would mean anything, so it only appears after half a second.
                            if Date.now.timeIntervalSince(started) > 0.5, Date.now.timeIntervalSince(lastShown) > 0.1 {
                                lastShown = .now
                                let snapshot = Job(title: title, done: done, total: total, started: started)
                                Task { @MainActor in if !over.stop { self.job = snapshot } }
                            }
                            return !stop.stop
                        }
                        done = base + byteCount(dest)
                        if move && !copyAcrossDisks {
                            // Belt and braces before deleting an original: everything must have arrived.
                            guard byteCount(dest) == byteCount(source) else { throw CocoaError(.fileWriteUnknown) }
                            try FileManager.default.removeItem(at: source)
                        }
                    }
                    finished += 1
                } catch is CancellationError {
                    break
                } catch { failure = error }
            }
            let verb = moving ? "Moved" : "Copied"
            let text = failure?.localizedDescription
                ?? (stop.stop ? "\(moving ? "Move" : "Copy") stopped" + (finished > 0 ? ", \(finished) of \(jobs.count) done" : "")
                           : "\(verb) \(plural(jobs.count))")
            let back = renamed
            await MainActor.run {
                over.stop = true
                self.job = nil
                // Undo puts moved files back where they came from (alongside, if the name was taken meanwhile).
                // ponytail: copies and cross-disk moves have no undo; trashing a copy is the way back.
                var putBack: (() -> Void)?
                if !back.isEmpty {
                    let restore = { for m in back.reversed() { try? FileManager.default.moveItem(at: m.to, to: uniqueURL(m.from)) } }
                    self.undo?.registerUndo(withTarget: self) { _ in restore() }
                    self.undo?.setActionName("Move")
                    putBack = restore
                }
                self.toast = Toast(text: text, undo: putBack)
            }
        }
    }

    func copyPaths(_ urls: [URL]) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(urls.map(\.path).joined(separator: "\n"), forType: .string)
        toast = Toast(text: urls.count == 1 ? "Copied path" : "Copied \(urls.count) paths")
    }

    func openTab(_ folder: URL) { Windows.newTab(folder, from: window) }

    /// Opened from inside the app, so closing it should never hide the app (that's only for the global shortcut).
    func openPalette(_ text: String = "") {
        summoned = false
        paletteText = text
        palette = true
    }

    func closePalette() {
        palette = false
        if summoned { summoned = false; NSApp.hide(nil) }
    }

    func openInTerminal() {
        let terminal = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
        NSWorkspace.shared.open([url], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration())
    }
}


extension Browser {
    enum SortKey: String, CaseIterable { case name = "Name", modified = "Date Modified", size = "Size" }

    var sortKey: SortKey {
        let path = sortOrder.first?.keyPath
        return path == \FileItem.modified as PartialKeyPath<FileItem> ? .modified
            : path == \FileItem.size as PartialKeyPath<FileItem> ? .size : .name
    }
    var ascending: Bool { sortOrder.first?.order != .reverse }

    func sort(by key: SortKey, ascending: Bool) {
        let order: SortOrder = ascending ? .forward : .reverse
        switch key {
        case .name: sortOrder = [KeyPathComparator(\FileItem.name, comparator: .localizedStandard, order: order)]
        case .modified: sortOrder = [KeyPathComparator(\FileItem.modified, order: order)]
        case .size: sortOrder = [KeyPathComparator(\FileItem.size, order: order)]
        }
    }
}
