import SwiftUI

struct Place: Identifiable {
    let name: String
    let url: URL
    let key: KeyEquivalent
    var id: URL { url }

    static let favorites: [Place] = {
        let home = URL.homeDirectory
        let icloud = home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs")
        return [
            Place(name: FileManager.default.displayName(atPath: home.path), url: home.dir, key: "h"),
            Place(name: "Desktop", url: home.appendingPathComponent("Desktop").dir, key: "d"),
            Place(name: "Documents", url: home.appendingPathComponent("Documents").dir, key: "o"),
            Place(name: "Downloads", url: home.appendingPathComponent("Downloads").dir, key: "l"),
            Place(name: "Applications", url: URL(fileURLWithPath: "/Applications").dir, key: "a"),
        ] + (FileManager.default.fileExists(atPath: icloud.path)
             ? [Place(name: "iCloud Drive", url: icloud.dir, key: "i")] : [])
    }()
}

struct Volume: Identifiable {
    let url: URL
    let name: String
    let total: Int64
    let free: Int64
    let ejectable: Bool
    let readOnly: Bool
    var id: URL { url }

    static func all() -> [Volume] {
        let keys: [URLResourceKey] = [.volumeLocalizedNameKey, .volumeTotalCapacityKey,
                                      .volumeAvailableCapacityForImportantUsageKey, .volumeIsEjectableKey, .volumeIsRemovableKey,
                                      .volumeIsInternalKey, .volumeIsReadOnlyKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? []
        return urls.map { url in
            let v = try? url.resourceValues(forKeys: Set(keys))
            return Volume(url: url.dir, name: v?.volumeLocalizedName ?? url.lastPathComponent,
                          total: Int64(v?.volumeTotalCapacity ?? 0), free: freeSpace(url) ?? 0,
                          ejectable: (v?.volumeIsEjectable ?? false) || (v?.volumeIsRemovable ?? false) || v?.volumeIsInternal == false,
                          readOnly: v?.volumeIsReadOnly ?? false)
        }
    }
}

/// Subfolders and item counts for the sidebar tree, read once and forgotten whenever you browse somewhere.
/// ponytail: a plain cache cleared on navigation; a folder changed meanwhile shows its old count until then.
enum Tree {
    nonisolated(unsafe) static var kids: [URL: [URL]] = [:]
    nonisolated(unsafe) static var counts: [URL: Int] = [:]

    private static func read(_ url: URL) {
        guard MainActor.assumeIsolated({ Welcome.shared.ready }) || !Welcome.isProtected(url) else { return }   // asked on the permissions page
        let all = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
                                                                  options: [.skipsHiddenFiles])) ?? []
        counts[url] = all.count
        kids[url] = all.filter(\.isFolder).map(\.dir)
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }
    static func subfolders(_ url: URL) -> [URL] { if kids[url] == nil { read(url) }; return kids[url] ?? [] }
    static func count(_ url: URL) -> Int { if counts[url] == nil { read(url) }; return counts[url] ?? 0 }
    static func forget() { kids = [:]; counts = [:] }
}

/// A folder in the sidebar tree. Children are read only when you open it.
struct Node: Identifiable, Hashable {
    let url: URL
    var name: String?
    var id: URL { url }
    var kids: [Node]? { let k = Tree.subfolders(url); return k.isEmpty ? nil : k.map { Node(url: $0) } }
    static func == (a: Node, b: Node) -> Bool { a.url == b.url }
    func hash(into h: inout Hasher) { h.combine(url) }
}

/// Selection tag for Home, which isn't a folder.
let homeTag = URL(string: "one:home")!

struct Sidebar: View {
    let browser: Browser
    @AppStorage("pins") private var pins = ""
    @AppStorage("appearance") private var appearance = Appearance.system
    @Environment(\.colorScheme) private var scheme
    @State private var volumes = Volume.all()
    @State private var stamp = 0   // bumped after files move, so folder counts are read again

    private var pinned: [Node] { pins.split(separator: "\n").map { Node(url: URL(fileURLWithPath: String($0)).dir) } }

    /// Outside the list, so the search bar spans exactly the width of a row's highlight (a sidebar list
    /// insets its rows' content further than their highlight) and stays put while the list scrolls.
    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                Mascot(size: 26)
                Text("Bindle").font(.serif(18))
            }
            .padding(.leading, 8)
            Button { browser.openPalette() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium))
                        .frame(width: 20)
                    Text("Search").lineLimit(1)
                    Spacer(minLength: 4)
                    Text("⌘K").font(.system(size: 11)).foregroundStyle(.tertiary)
                }
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .padding(.leading, 6).padding(.trailing, 8).frame(height: 28)
                .background(Paper.line, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(PressStyle())
            .help("Search every disk  ⌘K")
        }
        .padding(.horizontal, 10).padding(.top, 2)
    }

    // The list ends above the footer, so rows never slide underneath your name.
    var body: some View {
        VStack(spacing: 0) { list; footer }
    }

    private var list: some View {
        List(selection: Binding(get: { browser.home ? homeTag : browser.url as URL? },
                                set: { url in
                                    guard let url else { return }
                                    if url == homeTag { browser.home = true; browser.selection = [] } else { browser.go(url) }
                                })) {
            Section {
                Label("Home", systemImage: "house").tag(homeTag)
                Button { browser.cleaning = true } label: { Label("Clean Up", systemImage: "sparkles") }
                    .buttonStyle(.plain)
                    .help("Find duplicates and clutter  ⇧⌘K")
                TrashRow(browser: browser)
            }
            Section("Places") {
                OutlineGroup(Place.favorites.map { Node(url: $0.url, name: $0.name) }, children: \.kids) { node in
                    FolderRow(node: node, browser: browser, stamp: stamp).tag(node.url as URL?)
                }
            }
            if !pinned.isEmpty {
                Section("Pinned") {
                    OutlineGroup(pinned, children: \.kids) { node in
                        FolderRow(node: node, browser: browser, pinned: pins.contains(node.url.path), stamp: stamp).tag(node.url as URL?)
                    }
                }
            }
            Section("Disks") {
                ForEach(volumes) { volume in
                    VolumeRow(volume: volume) { eject(volume) }.tag(volume.url as URL?)
                }
            }
        }
        .scrollContentBackground(.hidden)   // the sidebar sits straight on the window's frame: one surface
        .softEdges()
        .safeAreaInset(edge: .top, spacing: 10) { header }
        .dropDestination(for: URL.self) { urls, _ in   // dropped on the sidebar itself, not on a folder: pin it
            urls.filter(\.isFolder).forEach(Pins.add)
            return true
        }
        .onChange(of: browser.url) { Tree.forget() }
        .onChange(of: browser.toast?.id) { Tree.forget(); stamp += 1 }   // every move, copy and trash ends with a toast
        .onChange(of: Welcome.shared.ready) { Tree.forget(); stamp += 1 }   // past the permissions page: count them now
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didMountNotification)) { _ in volumes = Volume.all() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didUnmountNotification)) { _ in volumes = Volume.all() }
    }

    /// Clean Up, then you: your name, the space left, and light or dark.
    private var footer: some View {
        HStack(spacing: 10) {
                Avatar(name: NSFullUserName())
                VStack(alignment: .leading, spacing: 1) {
                    Text((NSFullUserName().split(separator: " ").first.map(String.init) ?? NSUserName()).capitalized).font(.system(size: 12.5, weight: .semibold))
                    if let free = freeSpace(URL.homeDirectory) {
                        Text("\(roundBytes(free)) free").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button { appearance = scheme == .dark ? .light : .dark } label: {
                    Image(systemName: scheme == .dark ? "sun.max" : "moon")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .background(Paper.line, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(PressStyle())
                .help(scheme == .dark ? "Light mode" : "Dark mode")
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 12)
    }

    private func eject(_ volume: Volume) {
        for b in [browser, browser.other].compactMap({ $0 }) where b.url.pathComponents.starts(with: volume.url.pathComponents) {
            b.go(URL.homeDirectory)
        }
        Task.detached {
            do { try NSWorkspace.shared.unmountAndEjectDevice(at: volume.url) }
            catch { await MainActor.run { browser.toast = Toast(text: "Couldn't eject \(volume.name): \(error.localizedDescription)") } }
        }
    }
}

/// "158 GB", "1.2 TB": free space at a glance, without the decimals the system formatter adds.
func roundBytes(_ bytes: Int64) -> String {
    let gb = Double(bytes) / 1e9
    return gb >= 1000 ? String(format: "%.1f TB", gb / 1000) : gb >= 1 ? String(format: "%.0f GB", gb) : String(format: "%.0f MB", gb * 1000)
}

/// A folder you can drop onto: its flap opens while files hover, and it gulps them down.
private struct FolderRow: View {
    let node: Node
    let browser: Browser
    var pinned = false
    var stamp = 0
    @State private var over = false
    @State private var drops = 0

    var body: some View {
        Label {
            HStack(spacing: 4) {
                Text(node.name ?? FileManager.default.displayName(atPath: node.url.path)).lineLimit(1)
                Spacer(minLength: 4)
                Text("\(Tree.count(node.url))").font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
        } icon: {
            FolderIcon(hue: Paper.hue(node.url), size: 19, open: over).modifier(Gulp(trigger: drops))
        }
        .help(node.url.friendlyPath)
        .dropDestination(for: URL.self) { urls, _ in
            browser.receive(urls, into: node.url)
            drops += 1
            return true
        } isTargeted: { over = $0 }
        .contextMenu {
            Button("Open in New Tab") { browser.openTab(node.url) }
            if pinned { Button("Remove from Sidebar") { Pins.remove(node.url.path) } }
        }
    }
}

/// The Trash as a drop target: drag files here and they go to the Trash, with Undo. Click to look inside.
private struct TrashRow: View {
    let browser: Browser
    @State private var over = false
    @State private var drops = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let url = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".Trash")

    var body: some View {
        Button { browser.go(Self.url) } label: {
            Label {
                Text("Trash").foregroundStyle(over ? Paper.accent : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } icon: {
                Image(systemName: over ? "trash.fill" : "trash")
                    .foregroundStyle(over ? Paper.accent : .secondary)
                    .scaleEffect(over && !reduceMotion ? 1.15 : 1)
                    .animation(Motion.hover, value: over)
                    .modifier(Gulp(trigger: drops))
            }
        }
        .buttonStyle(.plain)
        // While files hover, the whole row lights up in the accent, so you know letting go will trash them.
        .background {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Paper.accent.opacity(0.18))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Paper.accent.opacity(0.5)))
                .padding(.horizontal, -8).padding(.vertical, -4)
                .opacity(over ? 1 : 0)
                .animation(Motion.hover, value: over)
        }
        .help("Drop files here to move them to the Trash")
        .contextMenu {
            Button("Open") { browser.go(Self.url) }
            Button("Empty Trash\u{2026}") { browser.emptyTrash() }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard !urls.isEmpty else { return false }
            browser.trash(urls)
            drops += 1
            return true
        } isTargeted: { over = $0 }
    }
}

private struct VolumeRow: View {
    let volume: Volume
    let eject: () -> Void

    private var used: Double { volume.total > 0 ? Double(volume.total - volume.free) / Double(volume.total) : 0 }

    var body: some View {
        Label {
            HStack(spacing: 6) {
                Text(volume.name).lineLimit(1)
                Spacer(minLength: 4)
                if !volume.readOnly {   // a mounted installer image is always "full"; that says nothing
                    Text(roundBytes(volume.free))
                        .font(.caption).monospacedDigit()
                        .foregroundStyle(used > 0.9 ? AnyShapeStyle(Paper.warning) : AnyShapeStyle(.secondary))
                }
                Group {   // a fixed slot, so free space lines up whether or not the disk ejects
                    if volume.ejectable {
                        Button(action: eject) { Image(systemName: "eject.fill").font(.system(size: 9)) }
                            .buttonStyle(.borderless).foregroundStyle(.tertiary).help("Eject \(volume.name)")
                    }
                }
                .frame(width: 12)
            }
        } icon: {
            Image(systemName: volume.ejectable ? "externaldrive" : "internaldrive")
        }
        .help("\(ByteCountFormatter.string(fromByteCount: volume.free, countStyle: .file)) free of \(ByteCountFormatter.string(fromByteCount: volume.total, countStyle: .file))")
    }
}
