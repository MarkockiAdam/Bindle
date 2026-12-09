import AppKit

/// Whole-Mac search, backed by the Spotlight index macOS already keeps for every disk.
@Observable final class Search {
    enum Kind: String, CaseIterable {
        case any = "Everything", folder = "Folders", image = "Images", pdf = "PDFs",
             video = "Video", audio = "Audio", app = "Apps"
        var type: String? {
            switch self {
            case .any: nil
            case .folder: "public.folder"
            case .image: "public.image"
            case .pdf: "com.adobe.pdf"
            case .video: "public.movie"
            case .audio: "public.audio"
            case .app: "com.apple.application"
            }
        }
    }

    struct Hit: Identifiable, Hashable {
        let url: URL
        let isFolder: Bool
        let used: Date?
        var id: URL { url }
        var name: String { url.lastPathComponent }
        var place: String { url.deletingLastPathComponent().friendlyPath }
    }

    private(set) var hits: [Hit] = []
    private(set) var busy = false

    @ObservationIgnored private let query = NSMetadataQuery()
    @ObservationIgnored private var words: [String] = []
    @ObservationIgnored private var bare = true   // nothing typed: Recent
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init() {
        for name in [NSNotification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate,
                     .NSMetadataQueryGatheringProgress] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: query, queue: .main) { [weak self] _ in
                self?.collect()
            })
        }
    }

    deinit {
        query.stop()
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    /// Every word must appear in the name (or the contents, if asked), and every parsed filter must hold.
    /// A bare query = Recent: files opened in the last 30 days, or changed or downloaded in the last 7.
    func run(_ q: Query, kind: Kind, in folder: URL?, contents: Bool) {
        query.stop()
        words = q.words
        bare = q.isBare
        var parts: [NSPredicate] = words.map { word in
            let name = NSPredicate(format: "%K LIKE[cd] %@", NSMetadataItemFSNameKey, "*\(word)*")
            guard contents else { return name }
            let body = NSPredicate(format: "%K LIKE[cd] %@", "kMDItemTextContent", "*\(word)*")
            return NSCompoundPredicate(orPredicateWithSubpredicates: [name, body])
        }
        for type in [kind.type].compactMap({ $0 }) + q.types {
            parts.append(type == Query.screenCapture ? NSPredicate(format: "kMDItemIsScreenCapture == 1")
                                                      : NSPredicate(format: "%K == %@", "kMDItemContentTypeTree", type))
        }
        if let ext = q.ext { parts.append(NSPredicate(format: "%K LIKE[c] %@", NSMetadataItemFSNameKey, "*.\(ext)")) }
        if let after = q.after { parts.append(NSPredicate(format: "%K >= %@", NSMetadataItemFSContentChangeDateKey, after as NSDate)) }
        if let before = q.before { parts.append(NSPredicate(format: "%K < %@", NSMetadataItemFSContentChangeDateKey, before as NSDate)) }
        if let min = q.minSize { parts.append(NSPredicate(format: "%K > %lld", NSMetadataItemFSSizeKey, min)) }
        if let max = q.maxSize { parts.append(NSPredicate(format: "%K < %lld", NSMetadataItemFSSizeKey, max)) }
        if q.isBare {
            let opened = NSPredicate(format: "%K > %@", NSMetadataItemLastUsedDateKey, Date.now.addingTimeInterval(-30 * 86_400) as NSDate)
            // Folders count only when opened: their change date moves whenever anything inside them changes.
            let changed = NSPredicate(format: "%K > %@ && %K != %@", NSMetadataItemFSContentChangeDateKey,
                                      Date.now.addingTimeInterval(-7 * 86_400) as NSDate, "kMDItemContentType", "public.folder")
            parts.append(NSCompoundPredicate(orPredicateWithSubpredicates: [opened, changed]))
        }
        // Spotlight rejects an AND group with a single member.
        query.predicate = parts.count == 1 ? parts[0] : NSCompoundPredicate(andPredicateWithSubpredicates: parts)
        query.searchScopes = [folder ?? q.folder ?? (q.isBare ? URL.homeDirectory as Any : NSMetadataQueryLocalComputerScope)]
        query.sortDescriptors = [NSSortDescriptor(key: words.isEmpty ? NSMetadataItemFSContentChangeDateKey : NSMetadataItemLastUsedDateKey,
                                                  ascending: false)]
        hits = []
        busy = true
        query.start()
    }

    private func collect() {
        query.disableUpdates()
        // Once gathered, stop: live updates (caches change constantly) would re-rank thousands of results on the main thread.
        // (enable first: a query stopped while paused would start paused next time and never report back.)
        defer { query.enableUpdates(); if !query.isGathering { query.stop() } }
        busy = query.isGathering
        if bare && busy { return } // Recent fills in once, not on every partial batch
        var found: [Hit] = []
        // Recent scans deeper: app caches change constantly and crowd the newest results.
        for i in 0..<min(query.resultCount, bare ? 30_000 : 3000) {
            guard let item = query.result(at: i) as? NSMetadataItem,
                  let path = item.value(forAttribute: NSMetadataItemPathKey) as? String,
                  !Self.isNoise(path), !(bare && path.contains("/Library/")) else { continue }
            let type = item.value(forAttribute: "kMDItemContentType") as? String
            let opened = item.value(forAttribute: NSMetadataItemLastUsedDateKey) as? Date
            let changed = item.value(forAttribute: NSMetadataItemFSContentChangeDateKey) as? Date
            found.append(Hit(url: URL(fileURLWithPath: path), isFolder: type == "public.folder" || type == "public.volume",
                             used: [opened, changed].compactMap { $0 }.max()))
        }
        hits = Array(found.sorted { rank($0) < rank($1) }.prefix(60))
    }

    /// Lower is better: exact name, then prefix, then word start, then anywhere. Folders and recent use break ties.
    private func rank(_ hit: Hit) -> (Int, Int, Int, Double) {
        let name = hit.name.lowercased(), first = words.first ?? ""
        let match = first.isEmpty ? 0
            : name == first || name.hasPrefix(first + ".") ? 0
            : name.hasPrefix(first) ? 1
            : name.contains(" " + first) || name.contains("-" + first) || name.contains("_" + first) ? 2 : 3
        if first.isEmpty { return (0, 0, 0, -(hit.used?.timeIntervalSince1970 ?? 0)) } // Recent: newest first
        let buried = hit.url.path.contains("/Library/") ? 1 : 0
        return (match, buried, hit.isFolder ? 0 : 1, -(hit.used?.timeIntervalSince1970 ?? 0))
    }

    private static func isNoise(_ path: String) -> Bool {
        path.contains("/.") || path.hasPrefix("/System/") || path.hasPrefix("/usr/") || path.hasPrefix("/private/")
            || path.hasPrefix("/Library/Developer/") || path.contains("/node_modules/")
            || path.localizedCaseInsensitiveContains("/cache/") || path.localizedCaseInsensitiveContains("/caches/")
    }
}
