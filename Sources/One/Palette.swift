import SwiftUI

/// ⌘K: one field that finds anything on any disk, or jumps straight to a typed path.
struct Palette: View {
    let browser: Browser
    @State private var pending = false   // typed, but the debounced search hasn't started yet
    @State private var search = Search()
    @State private var text = ""
    @State private var kind = Search.Kind.any
    @State private var hereOnly = false
    @State private var contents = false
    @State private var index = 0
    @FocusState private var focused: Bool

    /// "~/Doc" or "/Volumes/T9" typed as text becomes a direct jump, no search needed.
    private var jump: Search.Hit? {
        guard text.hasPrefix("/") || text.hasPrefix("~") else { return nil }
        let path = (text as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let url = URL(fileURLWithPath: path)
        return Search.Hit(url: url, isFolder: url.isFolder, used: nil)
    }

    private var rows: [Search.Hit] { jump.map { [$0] } ?? (pending ? [] : search.hits) }
    @State private var query = Query()   // parsed once per edit: parsing looks up places and disks
    private var key: String { "\(text)|\(kind)|\(hereOnly)|\(contents)" }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.title3).foregroundStyle(Paper.accent)
                TextField(hereOnly ? "Search in \(browser.url.lastPathComponent)" : "Search your Mac: try \u{201C}pdfs from last week\u{201D}",
                          text: $text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 19))
                    .focused($focused)
                    .onKeyPress(phases: .down, action: handle)
                if search.busy { Spinner() }
            }
            .padding(.horizontal, 18).frame(height: 56)

            if jump == nil, !query.filters.isEmpty { understood.padding(.horizontal, 12).padding(.bottom, 8) }

            filters.padding(.horizontal, 12).padding(.bottom, 10)
            Rule()
            results
            Rule()
            footer
        }
        .frame(width: 680)
        .background(Paper.pane, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Paper.rim))
        .shadow(color: .black.opacity(0.28), radius: 40, y: 18)
        .onAppear {
            text = browser.paletteText
            // Set on the next turn: while the file list still holds focus, SwiftUI drops a request made on appear.
            DispatchQueue.main.async { focused = true }
        }
        .onExitCommand { browser.closePalette() }
        .onChange(of: key) { index = 0; pending = true }
        .onChange(of: text, initial: true) { query = Query.parse(text) }
        .task(id: key) {
            try? await Task.sleep(for: .milliseconds(120)) // debounce: wait for a pause in typing
            guard !Task.isCancelled else { return }
            pending = false
            guard jump == nil else { return }
            search.run(query, kind: kind, in: hereOnly ? browser.url : nil, contents: contents)
        }
    }

    /// What the typed phrase was understood as. Shown instantly while typing (no animation); × takes a phrase back out.
    private var understood: some View {
        HStack(spacing: 6) {
            Text("Understood").font(.caption).foregroundStyle(.secondary)
            ForEach(Array(query.filters.enumerated()), id: \.element) { i, filter in
                Button { text = Query.removing(filter, from: text) } label: {
                    HStack(spacing: 4) {
                        Text(filter.label)
                        Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).opacity(0.6)
                    }
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(Paper.wash([28, 205, 140, 265, 350][i % 5]), in: Capsule())
                }
                .buttonStyle(PressStyle())
                .help("Remove \u{201C}\(filter.phrase)\u{201D}")
            }
            Spacer(minLength: 0)
        }
    }

    private var filters: some View {
        HStack(spacing: 6) {
            ForEach(Search.Kind.allCases, id: \.self) { k in
                Chip(title: k.rawValue, on: kind == k) { kind = k }
            }
            Spacer(minLength: 8)
            Chip(title: "This folder", icon: "folder", on: hereOnly) { hereOnly.toggle() }
            Chip(title: "Contents", icon: "text.magnifyingglass", on: contents) { contents.toggle() }
        }
    }

    private var results: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    if rows.isEmpty {
                        Text(search.busy || pending ? "Searching…" : text.isEmpty ? "Nothing used recently" : "No matches")
                            .foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 40)
                    } else if query.isBare {
                        Text("Recent").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.top, 4)
                    }
                    ForEach(Array(rows.enumerated()), id: \.element.id) { i, hit in
                        HitRow(hit: hit, words: query.words, selected: i == index)
                            .id(i)
                            .onContinuousHover { if case .active = $0 { index = i } }
                            .onTapGesture { activate(hit, reveal: false) }
                    }
                }
                .padding(6)
            }
            .frame(height: 380)
            .onChange(of: index) { proxy.scrollTo(index) }
        }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            Hint(keys: "↩", label: "Open")
            Hint(keys: "⌘↩", label: "Show in folder")
            Hint(keys: "⌘Y", label: "Preview")
            Hint(keys: "esc", label: "Close")
            Spacer()
            if !rows.isEmpty { Text(plural(rows.count, "result")).foregroundStyle(.tertiary) }
        }
        .font(.caption)
        .padding(.horizontal, 14).frame(height: 32)
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        switch press.key {
        case .downArrow: index = min(index + 1, max(rows.count - 1, 0))
        case .upArrow: index = max(index - 1, 0)
        case .escape: browser.closePalette()
        case .return:
            guard rows.indices.contains(index) else { return .handled }
            activate(rows[index], reveal: press.modifiers.contains(.command))
        default:
            guard press.modifiers == .command, press.characters == "y", rows.indices.contains(index) else { return .ignored }
            browser.preview = rows[index].url
        }
        return .handled
    }

    private func activate(_ hit: Search.Hit, reveal: Bool) {
        browser.palette = false
        browser.summoned = false
        if reveal { browser.go(hit.url.deletingLastPathComponent(), select: hit.url) }
        else if hit.isFolder { browser.go(hit.url) }
        else { NSWorkspace.shared.open(hit.url) }
    }
}

private struct HitRow: View {
    let hit: Search.Hit
    let words: [String]
    let selected: Bool

    /// Bold the parts of the name you typed, so it's obvious why each result matched.
    private var name: AttributedString {
        var s = AttributedString(hit.name)
        for word in words {
            if let r = s.range(of: word, options: .caseInsensitive) { s[r].font = .body.weight(.semibold); s[r].foregroundColor = .primary }
        }
        return s
    }

    var body: some View {
        HStack(spacing: 10) {
            Thumb(url: hit.url, side: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).lineLimit(1).truncationMode(.middle)
                Text(hit.place).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
            }
            Spacer(minLength: 8)
            if let used = hit.used {
                Text(used, format: .relative(presentation: .named)).font(.caption).foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 10).frame(height: 44)
        .background(selected ? Paper.selection : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(Rectangle())
    }
}

private struct Chip: View {
    let title: String
    var icon: String?
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(.caption.weight(.medium))
            .padding(.horizontal, 9).padding(.vertical, 4)
            .foregroundStyle(on ? Paper.onInk : Paper.ink.opacity(0.75))
            .background(on ? Paper.ink : Paper.card, in: Capsule())
            .animation(.easeOut(duration: 0.15), value: on)
        }
        .buttonStyle(PressStyle())
    }
}

private struct Hint: View {
    let keys: String
    let label: String

    var body: some View {
        HStack(spacing: 5) {
            Text(keys).font(.caption2.monospaced().weight(.medium))
                .padding(.horizontal, 5).padding(.vertical, 1)
                .background(Paper.card, in: RoundedRectangle(cornerRadius: 4))
            Text(label)
        }
        .foregroundStyle(.secondary)
    }
}
