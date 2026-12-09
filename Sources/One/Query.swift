import Foundation

/// Plain-English search: "pdfs from last week over 5 mb in downloads" becomes filters plus the words left over.
/// Every filter remembers the phrase it came from, so the palette can show it and remove it again.
struct Query {
    struct Filter: Hashable {
        let label: String
        let phrase: String
    }

    var words: [String] = []
    var types: [String] = []           // content types, all must match
    var ext: String?
    var after: Date?
    var before: Date?
    var minSize: Int64?
    var maxSize: Int64?
    var folder: URL?
    var filters: [Filter] = []

    /// Nothing typed that narrows the search: the palette shows Recent instead.
    var isBare: Bool { words.isEmpty && filters.isEmpty }

    /// Not a content type: Spotlight marks screen captures with their own attribute.
    static let screenCapture = "screen-capture"

    static let kinds: [(words: Set<String>, type: String, label: String)] = [
        (["pdf", "pdfs"], "com.adobe.pdf", "PDFs"),
        (["image", "images", "photo", "photos", "picture", "pictures", "pic", "pics"], "public.image", "Images"),
        (["screenshot", "screenshots", "screengrab", "screengrabs"], Query.screenCapture, "Screenshots"),
        (["video", "videos", "movie", "movies", "clip", "clips"], "public.movie", "Video"),
        (["audio", "song", "songs", "music", "recording", "recordings"], "public.audio", "Audio"),
        (["app", "apps", "application", "applications"], "com.apple.application", "Apps"),
        (["folder", "folders", "directory", "directories"], "public.folder", "Folders"),
        (["spreadsheet", "spreadsheets"], "public.spreadsheet", "Spreadsheets"),
        (["presentation", "presentations", "slides", "deck", "decks"], "public.presentation", "Presentations"),
        (["archive", "archives"], "public.archive", "Archives"),
    ]
    /// Unambiguous extensions only: "md" or "key" are just as likely to be part of a name.
    static let extensions: Set<String> = ["png", "jpg", "jpeg", "heic", "gif", "svg", "webp", "psd", "mp4", "mov", "mp3",
                                          "wav", "m4a", "zip", "dmg", "docx", "doc", "xlsx", "xls", "pptx", "csv", "txt",
                                          "json", "html", "swift", "py", "epub", "rtf"]
    static let filler: Set<String> = ["a", "an", "the", "my", "all", "any", "file", "files", "from", "with", "named",
                                      "called", "that", "are", "is", "and", "of", "show", "me", "find", "some", "in", "on", "inside"]
    static let months = ["january", "february", "march", "april", "may", "june", "july", "august",
                         "september", "october", "november", "december"]

    static func parse(_ text: String, now: Date = .now, places: [(name: String, url: URL)] = Query.places) -> Query {
        var q = Query()
        let t = text.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        let cal = Calendar.current
        var i = 0

        func take(_ n: Int, _ label: String) {
            q.filters.append(Filter(label: label, phrase: t[i..<i + n].joined(separator: " ")))
            i += n
        }
        func at(_ k: Int) -> String? { t.indices.contains(i + k) ? t[i + k] : nil }
        func ago(_ n: Int, _ unit: String) -> Date? {
            let comp: Calendar.Component? = switch unit.hasSuffix("s") ? String(unit.dropLast()) : unit {
            case "day": .day
            case "week": .weekOfYear
            case "month": .month
            case "year": .year
            default: nil
            }
            return comp.flatMap { cal.date(byAdding: $0, value: -n, to: now) }
        }
        /// "5 mb", "5mb", "1.5 gb" → bytes and how many tokens it used.
        func size(_ k: Int) -> (Int64, Int)? {
            guard let a = at(k) else { return nil }
            let units: [String: Double] = ["kb": 1e3, "mb": 1e6, "gb": 1e9, "tb": 1e12]
            if let unit = units.first(where: { a.hasSuffix($0.key) }), let n = Double(a.dropLast(2)) {
                return (Int64(n * unit.value), 1)
            }
            if let n = Double(a), let u = at(k + 1), let unit = units[u] { return (Int64(n * unit), 2) }
            return nil
        }
        /// "march" → that month this year, or last year if March hasn't happened yet. "2024" → that year.
        /// "march 2024" uses both tokens; `used` says how many.
        func period(_ k: Int) -> (start: Date, end: Date, label: String, used: Int)? {
            guard let word = at(k) else { return nil }
            func year(_ s: String?) -> Int? { s.flatMap(Int.init).flatMap { (1990...2100).contains($0) ? $0 : nil } }
            if let m = months.firstIndex(where: { $0 == word || $0.prefix(3) == word }) {
                var y = cal.component(.year, from: now)
                if m + 1 > cal.component(.month, from: now) { y -= 1 }
                let named = year(at(k + 1))
                let start = cal.date(from: DateComponents(year: named ?? y, month: m + 1))!
                return (start, cal.date(byAdding: .month, value: 1, to: start)!, "\(months[m].capitalized) \(named ?? y)", named == nil ? 1 : 2)
            }
            if let y = year(word) {
                let start = cal.date(from: DateComponents(year: y))!
                return (start, cal.date(byAdding: .year, value: 1, to: start)!, "\(y)", 1)
            }
            return nil
        }

        /// "in downloads", "in my downloads folder", "on the t9 drive".
        func place() -> (name: String, url: URL, used: Int)? {
            var j = i + 1
            while j < t.count, ["my", "the", "a"].contains(t[j]) { j += 1 }
            guard let p = places.first(where: { t.dropFirst(j).starts(with: $0.name.lowercased().split(separator: " ").map(String.init)) })
            else { return nil }
            var end = j + p.name.split(separator: " ").count
            if end < t.count, ["folder", "drive", "disk"].contains(t[end]) { end += 1 }
            return (p.name, p.url, end - i)
        }

        while i < t.count {
            let w = t[i]
            if ["over", "above", ">"].contains(w), let s = size(1) {
                q.minSize = s.0; take(1 + s.1, "Over \(bytes(s.0))")
            } else if ["under", "below", "<"].contains(w), let s = size(1) {
                q.maxSize = s.0; take(1 + s.1, "Under \(bytes(s.0))")
            } else if ["bigger", "larger", "smaller", "more", "less"].contains(w), at(1) == "than", let s = size(2) {
                if ["smaller", "less"].contains(w) { q.maxSize = s.0; take(2 + s.1, "Under \(bytes(s.0))") }
                else { q.minSize = s.0; take(2 + s.1, "Over \(bytes(s.0))") }
            } else if ["big", "large", "huge"].contains(w) {
                q.minSize = 100_000_000; take(1, "Over 100 MB")
            } else if w == "today" {
                q.after = cal.startOfDay(for: now); take(1, "Today")
            } else if w == "yesterday" {
                q.before = cal.startOfDay(for: now)
                q.after = cal.date(byAdding: .day, value: -1, to: q.before!); take(1, "Yesterday")
            } else if ["recent", "recently", "new", "latest"].contains(w) {
                q.after = ago(7, "day"); take(1, "Last 7 days")
            } else if ["this", "last", "past"].contains(w), let unit = at(1), let n = ["week": 7, "month": 30, "year": 365][unit] {
                q.after = w == "this" ? cal.dateInterval(of: unit == "week" ? .weekOfYear : unit == "month" ? .month : .year, for: now)?.start
                                      : ago(n, "day")
                take(2, w == "this" ? "This \(unit)" : "Last \(n) days")
            } else if ["last", "past"].contains(w), let n = at(1).flatMap(Int.init), let unit = at(2), let date = ago(n, unit) {
                q.after = date; take(3, "Last \(n) \(unit)")
            } else if w == "older", at(1) == "than", let n = at(2).flatMap(Int.init), let unit = at(3), let date = ago(n, unit) {
                q.before = date; take(4, "Older than \(n) \(unit)")
            } else if ["in", "from", "during"].contains(w), let p = period(1) {
                q.after = p.start; q.before = p.end; take(1 + p.used, p.label)
            } else if w == "since", let p = period(1) {
                q.after = p.start; take(1 + p.used, "Since \(p.label)")
            } else if w == "before", let p = period(1) {
                q.before = p.start; take(1 + p.used, "Before \(p.label)")
            } else if ["in", "on", "inside"].contains(w), let p = place() {
                q.folder = p.url; take(p.used, "In \(p.name)")
            } else if let kind = kinds.first(where: { $0.words.contains(w) }) {
                q.types.append(kind.type); take(1, kind.label)
            } else if extensions.contains(w.hasPrefix(".") ? String(w.dropFirst()) : w) {
                q.ext = w.hasPrefix(".") ? String(w.dropFirst()) : w; take(1, ".\(q.ext!)")
            } else {
                if !filler.contains(w) { q.words.append(w) }
                i += 1
            }
        }
        return q
    }

    /// The text with one filter's phrase taken out: how a chip's × edits the query.
    static func removing(_ filter: Filter, from text: String) -> String {
        // Whole words only, so removing "today" leaves "todays-notes" alone.
        let pattern = "(?<![\\w-])" + NSRegularExpression.escapedPattern(for: filter.phrase) + "(?![\\w-])"
        guard let r = text.range(of: pattern, options: [.caseInsensitive, .regularExpression]) else { return text }
        return text.replacingCharacters(in: r, with: "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    static var places: [(name: String, url: URL)] {
        // Names only: Volume.all() also asks every disk for its free space, too slow to do per keystroke.
        let disks = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeLocalizedNameKey], options: [.skipHiddenVolumes]) ?? []
        return Place.favorites.map { ($0.name, $0.url) }
            + disks.map { ((try? $0.resourceValues(forKeys: [.volumeLocalizedNameKey]).volumeLocalizedName) ?? $0.lastPathComponent, $0) }
    }
}

private func bytes(_ n: Int64) -> String { ByteCountFormatter.string(fromByteCount: n, countStyle: .file) }
