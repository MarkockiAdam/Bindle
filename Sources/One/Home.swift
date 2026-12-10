import SwiftUI

/// Home: hello, one search for everything, what you had open, and the places you go most.
struct HomeView: View {
    let browser: Browser
    @State private var recent = Search()
    @State private var width: CGFloat = 900

    private static let examples = ["photos from last month", "big videos in downloads", "pdfs from this week"]

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: .now)
        let part = hour < 5 ? "Good night" : hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"
        let first = (NSFullUserName().split(separator: " ").first.map(String.init) ?? "").prefix(1).uppercased()
            + (NSFullUserName().split(separator: " ").first?.dropFirst() ?? "")
        return first.isEmpty ? part : "\(part), \(first)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(greeting).font(.serif(40)).kerning(-0.6)
                    Text("Ask for anything on your Mac, the way you\u{2019}d say it.")
                        .font(.system(size: 15)).foregroundStyle(.secondary).padding(.top, 6)
                    searchField.padding(.top, 22)
                    HStack(spacing: 8) {
                        Text("Try").font(.system(size: 12.5)).foregroundStyle(.secondary)
                        ForEach(Self.examples, id: \.self) { text in
                            Button(text) { browser.openPalette(text) }
                                .buttonStyle(PressStyle())
                                .font(.system(size: 13))
                                .padding(.horizontal, 12).frame(height: 30)
                                .background(Paper.card, in: Capsule())
                        }
                    }
                    .padding(.top, 12)
                }
                .modifier(Rise(index: 0))
                section("Jump back in") { recents }.modifier(Rise(index: 1))
                section("Places") {
                    Grid(horizontalSpacing: 16) {
                        GridRow { ForEach(Place.favorites.dropFirst().prefix(3)) { Shelf(place: $0, browser: browser) } }
                    }
                }
                .modifier(Rise(index: 2))
                Grid(horizontalSpacing: 16) {
                    GridRow(alignment: .top) {
                        Storage().frame(maxHeight: .infinity, alignment: .top)
                        cleanUp.frame(maxHeight: .infinity, alignment: .top)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .modifier(Rise(index: 3))
            }
            .padding(.horizontal, 56).padding(.top, 44).padding(.bottom, 48)
            .frame(maxWidth: 1080, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 - 112 }
            .frame(maxWidth: .infinity)
        }
        .background(Paper.pane)
        .task { recent.run(Query.parse(""), kind: .any, in: nil, contents: false) }
    }

    /// Looks like a field, opens the real search: one search box in the whole app.
    private var searchField: some View {
        Button { browser.openPalette() } label: {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").font(.title3).foregroundStyle(Paper.accent)
                Text("photos from Japan last spring").font(.system(size: 17)).foregroundStyle(.tertiary)
                Spacer()
                Text("⌘K").font(.callout).foregroundStyle(.secondary)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Paper.card, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .padding(.horizontal, 18).frame(height: 56)
            .background(Paper.field, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Paper.line))
            .shadow(color: .black.opacity(0.06), radius: 12, y: 6)
        }
        .buttonStyle(PressStyle())
        .frame(maxWidth: 680)
    }

    @ViewBuilder private var recents: some View {
        let fit = max(2, Int((width + 16) / (150 + 16)))
        let files = Array(recent.hits.filter { !$0.isFolder && !$0.url.isFolder }.prefix(fit))
        if files.isEmpty {
            Text(recent.busy ? "Looking\u{2026}" : "Files you open will show up here.").foregroundStyle(.secondary)
                .frame(height: 170, alignment: .center)
        } else {
            Grid(horizontalSpacing: 16) {
                GridRow {
                    ForEach(files) { hit in RecentCard(hit: hit, browser: browser) }
                    ForEach(files.count..<fit, id: \.self) { _ in Color.clear.frame(height: 1) }   // keep card widths steady
                }
            }
        }
    }

    private var cleanUp: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Clean Up").font(.serif(20))
                Text("Duplicates, old installers and forgotten downloads. Nothing goes without your say-so.")
                    .font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 14)
                Button("Have a look") { browser.cleaning = true }.buttonStyle(InkStyle())
            }
            Spacer(minLength: 0)
            Mascot(size: 40, mood: .happy)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Paper.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.serif(20)).kerning(-0.2)
            content()
        }
    }
}

/// Home's parts rise into place one after another. Home is seen a few times a day, so it can afford it.
private struct Rise: ViewModifier {
    let index: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 12)
            .onAppear {
                withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.5).delay(Double(index) * 0.05)) { shown = true }
            }
    }
}

private struct RecentCard: View {
    let hit: Search.Hit
    let browser: Browser
    @State private var hovering = false

    var body: some View {
        Button { NSWorkspace.shared.open(hit.url) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Thumb(url: hit.url, side: 96)
                    .frame(maxWidth: .infinity).frame(height: 124)
                    .background(Paper.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .offset(y: hovering ? -2 : 0)
                Text(hit.name).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle).padding(.top, 10)
                Text(hit.used.map { $0.formatted(.relative(presentation: .named)) } ?? hit.place)
                    .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1).padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(PressStyle())
        .onHover { hovering = $0 }
        .animation(.spring(duration: 0.25, bounce: 0.15), value: hovering)
        .help(hit.url.deletingLastPathComponent().friendlyPath)
        .contextMenu {
            Button("Open") { NSWorkspace.shared.open(hit.url) }
            Button("Show in Folder") { browser.go(hit.url.deletingLastPathComponent(), select: hit.url) }
        }
    }
}

/// A favourite place as a shelf: its newest files fanned out, how much is in it, how fresh.
private struct Shelf: View {
    let place: Place
    let browser: Browser
    @State private var newest: [URL] = []
    @State private var count = 0
    @State private var latest: Date?
    @State private var hovering = false

    var body: some View {
        Button { browser.go(place.url) } label: {
            VStack(alignment: .leading, spacing: 2) {
                ZStack {
                    if newest.isEmpty {
                        FolderIcon(hue: Paper.hue(place.url), size: 72, open: hovering)
                    }
                    ForEach(Array(newest.enumerated()), id: \.element) { i, url in
                        let spread = CGFloat(i) - CGFloat(newest.count - 1) / 2
                        Thumb(url: url, side: 70)
                            .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
                            .rotationEffect(.degrees(spread * (hovering ? 9 : 6)))
                            .offset(x: spread * (hovering ? 38 : 30), y: spread == 0 ? -4 : 0)
                            .zIndex(spread == 0 ? 1 : 0)
                    }
                }
                .frame(maxWidth: .infinity).frame(height: 96)
                Text(place.name).font(.serif(20)).padding(.top, 14)
                Text(subtitle).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1).padding(.top, 2)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Paper.wash(Paper.hue(place.url)), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .offset(y: hovering ? -2 : 0)
        }
        .buttonStyle(PressStyle())
        .onHover { hovering = $0 }
        .animation(.spring(duration: 0.3, bounce: 0.15), value: hovering)
        .task(id: Welcome.shared.ready) {
            guard Welcome.shared.ready || !Welcome.isProtected(place.url) else { return }   // asked on the permissions page
            let keys: [URLResourceKey] = [.contentModificationDateKey, .isDirectoryKey]
            let all = (try? FileManager.default.contentsOfDirectory(at: place.url, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
            let dated = all.map { ($0, (try? $0.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast) }
                .sorted { $0.1 > $1.1 }
            count = all.count
            latest = dated.first?.1
            newest = dated.map(\.0).filter { !$0.isFolder }.prefix(3).map { $0 }
        }
    }

    private var subtitle: String {
        guard count > 0 else { return "Empty" }
        guard let latest, latest != .distantPast else { return plural(count) }
        return "\(plural(count)) \u{00B7} newest \(latest.formatted(.relative(presentation: .named)))"
    }
}

/// The disk your home is on: what's free, as a bar you can read at a glance.
private struct Storage: View {
    private let info: (name: String, free: Int64, total: Int64) = {
        let v = try? URL.homeDirectory.resourceValues(forKeys: [.volumeLocalizedNameKey, .volumeTotalCapacityKey])
        return (v?.volumeLocalizedName ?? "This Mac", freeSpace(URL.homeDirectory) ?? 0, Int64(v?.volumeTotalCapacity ?? 0))
    }()

    var body: some View {
        let used = info.total > 0 ? Double(info.total - info.free) / Double(info.total) : 0
        VStack(alignment: .leading, spacing: 4) {
            Text(info.name).font(.serif(20))
            Text("\(roundBytes(info.free)) free of \(roundBytes(info.total))")
                .font(.system(size: 13)).foregroundStyle(.secondary)
            Spacer(minLength: 14)
            Capsule().fill(Paper.line).frame(height: 8)
                .overlay(alignment: .leading) {
                    GeometryReader { g in Capsule().fill(used > 0.9 ? Paper.warning : Paper.accent).frame(width: g.size.width * used) }
                }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Paper.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
