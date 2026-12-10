import QuickLook
import QuickLookThumbnailing
import SwiftUI

struct FolderView: View {
    let browser: Browser
    let pane: Pane
    var focus: FocusState<Pane?>.Binding

    var body: some View {
        VStack(spacing: 0) {
            FolderHeader(browser: browser).onTapGesture { focus.wrappedValue = pane }
            Group {
                if let error = browser.error {
                    Note(mood: .puzzled, title: "Bindle can\u{2019}t open this folder", text: error)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                } else if browser.items.isEmpty && TrashCan.contains(browser.url) {
                    Note(mood: .happy, title: "The Trash is empty", text: "Drag files here, or onto Trash in the sidebar, to throw them away.")
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                } else if browser.items.isEmpty {
                    VStack(spacing: 0) {
                        Note(mood: .calm, title: "Nothing here yet", text: "Drop files here, or make a folder with \u{21E7}\u{2318}N.")
                        Button { browser.newFolder() } label: { Label("New Folder", systemImage: "folder.badge.plus") }
                            .buttonStyle(QuietStyle()).focusable(false).padding(.top, -40)
                    }
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))   // the last file leaving eases this in
                } else if browser.mode == .list {
                    FileList(browser: browser).focused(focus, equals: pane)
                } else {
                    FileGrid(browser: browser).focused(focus, equals: pane)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { focus.wrappedValue = pane }   // empty or locked folders have no list to click into
            .dropDestination(for: URL.self) { urls, _ in browser.receive(urls); return true }
        }
        // In full screen the folder keeps a readable column, like Home: a name and its date stay within one glance.
        .frame(maxWidth: Layout.column)
        .frame(maxWidth: .infinity)
        .background(PageBackground())
        .quickLookPreview(Bindable(browser).preview, in: browser.items.map(\.url))
    }
}

/// Where you are, the folder itself, and one line that says what's in it.
struct FolderHeader: View {
    let browser: Browser

    /// Deep paths keep their start and the last two steps; the middle folds into "…".
    private var crumbs: [URL?] {
        let all = trail(browser.url)
        return all.count > 4 ? [all[0], nil] + all.suffix(2) : all
    }

    private var summary: String {
        let items = browser.items
        if !browser.selection.isEmpty {
            let bytes = items.filter { browser.selection.contains($0.url) && !$0.isFolder }.reduce(0) { $0 + $1.size }
            return "\(browser.selection.count) of \(items.count) selected"
                + (bytes > 0 ? " \u{00B7} \(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))" : "")
        }
        let folders = items.filter(\.isFolder).count, files = items.count - folders
        let parts = [files > 0 ? plural(files, "file") : nil, folders > 0 ? plural(folders, "folder") : nil].compactMap { $0 }
        guard !parts.isEmpty else { return browser.error == nil ? "Empty" : "Locked" }
        let newest = items.map(\.modified).max() ?? .distantPast
        let when = newest == .distantPast ? "" : Date.now.timeIntervalSince(newest) < 60 ? ", updated just now"
            : ", updated \(newest.formatted(.relative(presentation: .named)))"
        return parts.joined(separator: " and ") + when
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 6) {
                ForEach(Array(crumbs.enumerated()), id: \.offset) { i, url in
                    if i > 0 { Text("\u{203A}").foregroundStyle(.tertiary) }
                    if let url {
                        Button(FileManager.default.displayName(atPath: url.path)) { browser.go(url, select: nil) }
                            .buttonStyle(PressStyle())
                            .foregroundStyle(i == crumbs.count - 1 ? .primary : .secondary)
                            .lineLimit(1)
                            .help(url.friendlyPath)
                    } else {
                        Text("\u{2026}").foregroundStyle(.secondary)
                    }
                }
            }
            .font(.system(size: 13))
            HStack(spacing: 16) {
                FolderIcon(hue: Paper.hue(browser.url), size: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text(FileManager.default.displayName(atPath: browser.url.path))
                        .font(.serif(30)).kerning(-0.3).lineLimit(1).truncationMode(.middle)
                    Text(summary).font(.system(size: 13.5)).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
                }
                Spacer(minLength: 12)
                Group {
                    if TrashCan.contains(browser.url) {   // in the Trash: empty it, rather than make folders
                        Button { browser.emptyTrash() } label: {
                            Label("Empty Trash\u{2026}", systemImage: "trash.slash").font(.system(size: 12.5))
                        }
                        .disabled(browser.items.isEmpty)
                        .help("Erase everything in the Trash for good  \u{21E7}\u{2318}\u{232B}")
                    } else {
                        Button { browser.newFolder() } label: {
                            Label("New Folder", systemImage: "folder.badge.plus").font(.system(size: 12.5))
                        }
                        .help("New Folder  \u{21E7}\u{2318}N")
                    }
                }
                .buttonStyle(QuietStyle(small: true))
                .focusable(false)
                .alignmentGuide(VerticalAlignment.center) { $0[.bottom] - 4 }
                if !browser.items.isEmpty {
                    Menu { SortMenu(browser: browser) } label: {
                        HStack(spacing: 4) {
                            Text("Sort by \(browser.sortKey.rawValue)")
                            Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                        }
                        .font(.system(size: 12.5)).foregroundStyle(.secondary)
                    }
                    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                    .alignmentGuide(VerticalAlignment.center) { $0[.bottom] - 4 }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 28).padding(.top, 22).padding(.bottom, 18)
    }
}

/// An empty or locked folder: the character, a title, a line of help.
struct Note: View {
    var mood = Mascot.Mood.calm
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: 10) {
            Mascot(size: 72, mood: mood)
            Text(title).font(.serif(20)).padding(.top, 4)
            Text(text).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: 380)
        .padding(.bottom, 60)
    }
}

/// Shared keyboard behaviour for list and grid: ↩ opens, space previews, typing jumps to a name.
private struct FileKeys: ViewModifier {
    let browser: Browser
    func body(content: Content) -> some View {
        content
            // While a name is being edited these keys belong to the rename field: typing, ↩ to keep it.
            .onKeyPress(.return) { guard browser.renaming == nil else { return .ignored }; browser.open(browser.selectedURLs); return .handled }
            .onKeyPress(.space) { guard browser.renaming == nil else { return .ignored }; browser.space(); return .handled }
            .onKeyPress(characters: .alphanumerics, phases: .down) { press in
                guard browser.renaming == nil, press.modifiers.subtracting(.shift).isEmpty else { return .ignored }
                browser.typeSelect(press.characters)
                return .handled
            }
    }
}

/// The list: rows of paper, not a spreadsheet. No column headers or grid lines; sorting lives in the header's menu.
/// A plain scroll view rather than a List, like the grid: a List treats a drag inside itself as reordering
/// and refuses drops on its own folder rows.
struct FileList: View {
    let browser: Browser
    @State private var compact = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(browser.items) { item in
                        FileRow(item: item, browser: browser, compact: compact, selected: browser.selection.contains(item.url))
                            .id(item.url)
                            .onTapGesture { browser.click(item.url) }
                            .onHover { FileDrag.hover(item.url, browser, $0) }   // drags start in FileDrag
                            .contextMenu {
                                FileMenu(browser: browser, urls: browser.selection.contains(item.url) ? browser.selectedURLs : [item.url])
                            }
                    }
                    if !TrashCan.contains(browser.url) { NewFolderSlot(browser: browser, tile: false) }
                }
                .padding(.horizontal, 16).padding(.bottom, 16)
            }
            .background { Color.clear.contentShape(Rectangle()).onTapGesture { browser.selection = [] } }
            .contextMenu { FileMenu(browser: browser, urls: []) }
            .onGeometryChange(for: Bool.self) { $0.size.width < 520 } action: { compact = $0 }
            .onChange(of: browser.selection) {
                if let last = browser.selectedURLs.last { proxy.scrollTo(last) }
            }
        }
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.upArrow) { guard browser.renaming == nil else { return .ignored }; browser.moveSelection(by: -1); return .handled }
        .onKeyPress(.downArrow) { guard browser.renaming == nil else { return .ignored }; browser.moveSelection(by: 1); return .handled }
        .modifier(FileKeys(browser: browser))
    }
}

/// One row: the item and its two lines on the left, when and how big on the right.
/// Folders open their flap while files hover and gulp what's dropped in, like everywhere else.
private struct FileRow: View {
    let item: FileItem
    let browser: Browser
    let compact: Bool
    let selected: Bool
    @State private var hovering = false
    @State private var over = false
    @State private var drops = 0

    var body: some View {
        let row = HStack(spacing: 12) {
            ItemIcon(url: item.url, isFolder: item.isFolder, size: 28, open: over)
                .modifier(Gulp(trigger: drops))
                .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                if browser.renaming == item.url { NameField(browser: browser, url: item.url).frame(maxWidth: 340) }
                else { Text(item.name).fontWeight(.medium).lineLimit(1).truncationMode(.middle) }
                Detail(item: item).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            if !compact {
                Text(shortDate(item.modified)).foregroundStyle(.secondary).lineLimit(1)
                    .frame(width: 130, alignment: .leading)
            }
            Text(item.isFolder ? "" : item.sizeText).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
                .frame(width: 72, alignment: .trailing)
        }
        .font(.system(size: 13))
        .padding(.vertical, 8).padding(.horizontal, 10)
        .background(selected || over ? Paper.selection : hovering ? Paper.line.opacity(0.5) : .clear,
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.18), value: hovering)   // only the hover fades; selecting stays instant
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)

        if item.isFolder {
            row.dropDestination(for: URL.self) { urls, _ in
                browser.receive(urls, into: item.url)
                drops += 1
                return true
            } isTargeted: { over = $0 }
        } else {
            row
        }
    }
}

/// Sort by name, date or size, either way round. Shared by the folder header and the View menu.
struct SortMenu: View {
    let browser: Browser

    var body: some View {
        Picker("Sort By", selection: Binding(get: { browser.sortKey }, set: { browser.sort(by: $0, ascending: browser.ascending) })) {
            ForEach(Browser.SortKey.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        Picker("Order", selection: Binding(get: { browser.ascending }, set: { browser.sort(by: browser.sortKey, ascending: $0) })) {
            Text(browser.sortKey == .name ? "A to Z" : browser.sortKey == .size ? "Smallest First" : "Oldest First").tag(true)
            Text(browser.sortKey == .name ? "Z to A" : browser.sortKey == .size ? "Largest First" : "Newest First").tag(false)
        }
        .pickerStyle(.inline)
    }
}

/// The line under a name: what a file is, or how much a folder holds.
private struct Detail: View {
    let item: FileItem
    @State private var count: Int?

    var body: some View {
        Text(item.isFolder ? count.map { plural($0) } ?? " " : item.kind)
            .lineLimit(1)
            .animation(Motion.calm(0.35), value: count)
            .task(id: item) {   // the whole item, so a folder that just took a drop recounts
                guard item.isFolder else { return }
                let path = item.url.path   // read off the main thread: a slow disk must never stall scrolling
                count = await Task.detached(priority: .utility) {
                    (try? FileManager.default.contentsOfDirectory(atPath: path))?.filter { !$0.hasPrefix(".") }.count
                }.value
            }
    }
}

/// Renaming happens right where the name is. The name is selected without its extension, like Finder.
struct NameField: View {
    let browser: Browser
    let url: URL
    @State private var text = ""
    @State private var selection: TextSelection?
    @State private var done = false
    @FocusState private var focused: Bool

    var body: some View {
        TextField("Name", text: $text, selection: $selection)
            .textFieldStyle(.plain)
            .padding(.horizontal, 4).padding(.vertical, 1)
            .background(Paper.field, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Paper.accent, lineWidth: 1.5))
            .focused($focused)
            .onAppear {
                text = url.lastPathComponent
                let dot = url.isFolder ? nil : text.lastIndex(of: ".").flatMap { $0 == text.startIndex ? nil : $0 }
                selection = TextSelection(range: text.startIndex..<(dot ?? text.endIndex))
                focused = true
            }
            // A click (the New Folder button, a tile) can take focus back as it finishes: claim it again once it has.
            .task { try? await Task.sleep(for: .milliseconds(120)); if !done { focused = true } }
            .onSubmit(commit)
            .onExitCommand { done = true; browser.renaming = nil }
            .onChange(of: focused) { if !focused { commit() } }
    }

    private func commit() {
        guard !done else { return }
        done = true
        browser.renaming = nil
        browser.rename(url, to: text)
    }
}

struct FileGrid: View {
    let browser: Browser
    @State private var columns = 1
    private let tile: CGFloat = 124, gap: CGFloat = 8, inset: CGFloat = 20

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: tile), spacing: gap)], spacing: gap) {
                    ForEach(browser.items) { item in
                        Tile(item: item, browser: browser, selected: browser.selection.contains(item.url))
                            .id(item.url)
                            .onTapGesture { browser.click(item.url) }
                            .onHover { FileDrag.hover(item.url, browser, $0) }   // drags start in FileDrag
                            .contextMenu {
                                FileMenu(browser: browser, urls: browser.selection.contains(item.url) ? browser.selectedURLs : [item.url])
                            }
                    }
                    if !TrashCan.contains(browser.url) { NewFolderSlot(browser: browser, tile: true) }
                }
                .padding(inset)
            }
            .background { Color.clear.contentShape(Rectangle()).onTapGesture { browser.selection = [] } }
            .contextMenu { FileMenu(browser: browser, urls: []) }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                columns = max(1, Int((width - inset * 2 + gap) / (tile + gap)))
            }
            .onChange(of: browser.selection) {
                if let last = browser.selectedURLs.last { proxy.scrollTo(last) }
            }
        }
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.leftArrow) { guard browser.renaming == nil else { return .ignored }; browser.moveSelection(by: -1); return .handled }
        .onKeyPress(.rightArrow) { guard browser.renaming == nil else { return .ignored }; browser.moveSelection(by: 1); return .handled }
        .onKeyPress(.upArrow) { guard browser.renaming == nil else { return .ignored }; browser.moveSelection(by: -columns); return .handled }
        .onKeyPress(.downArrow) { guard browser.renaming == nil else { return .ignored }; browser.moveSelection(by: columns); return .handled }
        .modifier(FileKeys(browser: browser))
    }
}

/// A grid item. Folders lift their flap on hover, open wide while files hover over them, and gulp what's dropped in.
private struct Tile: View {
    let item: FileItem
    let browser: Browser
    let selected: Bool
    @State private var hovering = false
    @State private var over = false
    @State private var drops = 0

    var body: some View {
        let tile = VStack(spacing: 5) {
            ItemIcon(url: item.url, isFolder: item.isFolder, size: 66, open: over)
                .modifier(Gulp(trigger: drops))
                .frame(width: 76, height: 70)
                .offset(y: item.isFolder && hovering && !over ? -2 : 0)
                .animation(Motion.hover, value: hovering)
            Group {
                if browser.renaming == item.url { NameField(browser: browser, url: item.url) }
                else {
                    Text(item.name)
                        .lineLimit(item.name.contains(where: { $0 == " " || $0 == "-" || $0 == "_" }) ? 2 : 1)
                        .truncationMode(.middle)
                        .multilineTextAlignment(.center)
                }
            }
            .font(.callout)
            Detail(item: item).font(.caption).foregroundStyle(.secondary)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(selected ? Paper.selection : hovering ? Paper.line.opacity(0.5) : .clear,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.18), value: hovering)   // only the hover fades; selecting stays instant

        if item.isFolder {
            tile.dropDestination(for: URL.self) { urls, _ in
                browser.receive(urls, into: item.url)
                drops += 1
                return true
            } isTargeted: { over = $0 }
        } else {
            tile
        }
    }
}

/// The last place in a folder, as a tile in the grid or a row in the list: click it for a new folder.
/// Quiet until hovered, so it reads as a place to add rather than a file.
private struct NewFolderSlot: View {
    let browser: Browser
    let tile: Bool
    @State private var hovering = false

    var body: some View {
        Button { browser.newFolder() } label: {
            let badge = RoundedRectangle(cornerRadius: tile ? 12 : 7, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.3, dash: [4, 3]))
                .overlay { Image(systemName: "plus").font(.system(size: tile ? 20 : 12, weight: .medium)) }
            Group {
                if tile {
                    VStack(spacing: 5) {
                        badge.frame(width: 62, height: 52).frame(width: 76, height: 70)
                        Text("New Folder").font(.callout)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .top)
                } else {
                    HStack(spacing: 12) {
                        badge.frame(width: 28, height: 24).frame(width: 30, height: 30)
                        Text("New Folder").font(.system(size: 13, weight: .medium))
                        Spacer()
                    }
                    .padding(.vertical, 8).padding(.horizontal, 10)
                }
            }
            .foregroundStyle(hovering ? Paper.accent : Color.secondary.opacity(0.7))
            .background(hovering ? Paper.line.opacity(0.5) : .clear, in: RoundedRectangle(cornerRadius: tile ? 12 : 9, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)   // the new folder's name field gets the keys, not this button
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.18), value: hovering)
        .help("New Folder  \u{21E7}\u{2318}N")
    }
}

/// System icon right away, real thumbnail fades in when Quick Look has rendered it.
/// Icons and thumbnails, remembered so scrolling back or revisiting a folder never makes them again.
/// Keyed by path, size and modification date, so an edited file gets a fresh thumbnail.
@MainActor enum Thumbs {
    static let images = NSCache<NSString, NSImage>()
    static let icons = NSCache<NSString, NSImage>()
    static func key(_ url: URL, _ side: CGFloat) -> NSString {
        let stamp = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate?.timeIntervalSince1970 ?? 0
        return "\(url.path)|\(side)|\(stamp)" as NSString
    }
    static func icon(_ url: URL) -> NSImage {
        if let hit = icons.object(forKey: url.path as NSString) { return hit }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icons.setObject(icon, forKey: url.path as NSString)
        return icon
    }
}

struct Thumb: View {
    let url: URL
    let side: CGFloat
    @State private var made: NSImage?
    @Environment(\.displayScale) private var scale

    var body: some View {
        let thumbnail = made ?? Thumbs.images.object(forKey: Thumbs.key(url, side))
        ZStack {
            Image(nsImage: Thumbs.icon(url)).resizable().scaledToFit()
                .opacity(thumbnail == nil ? 1 : 0)
            if let thumbnail {
                Image(nsImage: thumbnail).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: max(3, side * 0.06), style: .continuous))
                    .shadow(color: .black.opacity(0.14), radius: 2, y: 1)
                    .transition(.opacity)
            }
        }
        .frame(width: side, height: side)
        .animation(Motion.calm(0.4), value: thumbnail == nil)
        .task(id: url) {
            made = nil
            let key = Thumbs.key(url, side)
            guard Thumbs.images.object(forKey: key) == nil else { return }
            let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: side, height: side),
                                                       scale: scale, representationTypes: .thumbnail)
            guard let image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage else { return }
            Thumbs.images.setObject(image, forKey: key)
            made = image
        }
    }
}

struct FileMenu: View {
    let browser: Browser
    let urls: [URL]

    var body: some View {
        if urls.isEmpty {
            Button("New Folder") { browser.newFolder() }
            Button("Open in Terminal") { browser.openInTerminal() }
            Button("Copy Path") { browser.copyPaths([browser.url]) }
        } else {
            Button("Open") { browser.open(urls) }
            if urls.allSatisfy(\.isFolder) { Button("Open in New Tab") { urls.forEach(browser.openTab) } }
            else { OpenWithMenu(urls: urls) }
            Divider()
            Button("Get Info") { browser.getInfo(urls) }
            if urls.count == 1 { Button("Rename…") { browser.renaming = urls[0] } }
            Button("Duplicate") { browser.duplicate(urls) }
            Button("Make Alias") { browser.makeAlias(urls) }
            Button("Quick Look") { browser.preview = urls.first }
            Divider()
            Button(urls.count == 1 ? "Compress \u{201C}\(urls[0].lastPathComponent)\u{201D}" : "Compress \(plural(urls.count))") { browser.compress(urls) }
            ShareLink(items: urls) { Label("Share\u{2026}", systemImage: "square.and.arrow.up") }   // AirDrop, Mail, Messages…
            Divider()
            Button("Copy") { browser.copyFiles(urls) }
            Button("Copy Path") { browser.copyPaths(urls) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(urls) }
            if let other = browser.other {
                Divider()
                Button("Copy to \u{201C}\(other.url.lastPathComponent)\u{201D}") { browser.selection = Set(urls); browser.sendToOther(move: false) }
                Button("Move to \u{201C}\(other.url.lastPathComponent)\u{201D}") { browser.selection = Set(urls); browser.sendToOther(move: true) }
            }
            if urls.allSatisfy(\.isFolder) { Button("Add to Sidebar") { urls.forEach(Pins.add) } }
            Divider()
            Button("Move to Trash") { browser.trash(urls) }
        }
    }
}

struct Inspector: View {
    let browser: Browser

    var body: some View {
        Group {
            if let item = browser.selectedItem {
                ItemInfo(item: item, browser: browser)
            } else if browser.selection.isEmpty {
                ItemInfo(item: FileItem(browser.url), browser: browser)   // nothing picked: the folder you're in
            } else {
                let bytes = browser.items.filter { browser.selection.contains($0.url) && !$0.isFolder }.reduce(0) { $0 + $1.size }
                Note(mood: .happy, title: "\(browser.selection.count) items",
                     text: bytes > 0 ? "\(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)) in files" : "Select one item to see its details.")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

private struct ItemInfo: View {
    let item: FileItem
    let browser: Browser
    @State private var folderSize: Int64?
    @State private var created: Date?
    @State private var more: [InfoRow] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ItemIcon(url: item.url, isFolder: item.isFolder, size: item.isFolder ? 120 : 200)
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                VStack(alignment: .leading, spacing: 3) {
                    Text(FileManager.default.displayName(atPath: item.url.path)).font(.serif(20)).kerning(-0.2).textSelection(.enabled)
                    Text(item.kind).font(.system(size: 13)).foregroundStyle(.secondary)
                }
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                    row("Size", item.isFolder ? folderSize.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "Calculating\u{2026}" : item.sizeText)
                    row("Created", created.map { shortDate($0) } ?? "--")
                    row("Modified", shortDate(item.modified))
                    if trail(item.url).count > 1 {   // iCloud Drive, Home and disks are starting points: no "where"
                        row("Where", item.url.deletingLastPathComponent().friendlyPath)
                    }
                }
                .modifier(InfoCard())
                if !more.isEmpty {
                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                        ForEach(more, id: \.self) { row($0.label, $0.value) }
                    }
                    .modifier(InfoCard())
                    .transition(.opacity)
                }
                HStack(spacing: 8) {
                    if item.url != browser.url { Button("Open") { browser.open([item.url]) }.buttonStyle(InkStyle()) }
                    Button("Copy Path") { browser.copyPaths([item.url]) }.buttonStyle(QuietStyle())
                }
            }
            .padding(20)
            // Exactly the panel's width: a long "Where" path would otherwise widen it past its edges.
            .frame(width: Layout.inspector, alignment: .leading)
        }
        .task(id: item.url) {
            created = (try? item.url.resourceValues(forKeys: [.creationDateKey]))?.creationDate
            let (url, isFolder) = (item.url, item.isFolder)
            let rows = await Task.detached(priority: .userInitiated) { moreInfo(url, isFolder: isFolder) }.value
            withAnimation(Motion.settle) { more = rows }
            folderSize = nil
            if item.isFolder { folderSize = await sizeOfFolder(item.url) }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary).gridColumnAlignment(.trailing)
            Text(value).textSelection(.enabled).lineLimit(3)
        }
    }
}

/// The Info panel's paper cards.
private struct InfoCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.system(size: 12.5))
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Paper.pane, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Paper.line))
    }
}

/// Runs off the main actor; stops early when the selection changes (the .task is cancelled).
func sizeOfFolder(_ url: URL) async -> Int64 {
    let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey]
    guard let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys)) else { return 0 }
    var total: Int64 = 0
    while let file = walker.nextObject() as? URL {
        if Task.isCancelled { return total }
        total += Int64((try? file.resourceValues(forKeys: keys))?.totalFileAllocatedSize ?? 0)
    }
    return total
}

/// Dates as people say them: "Today 18:49", "Yesterday 10:12", "3 Dec 23:01", "23 Nov 2025".
func shortDate(_ date: Date, now: Date = .now) -> String {
    let cal = Calendar.current
    let time = date.formatted(date: .omitted, time: .shortened)
    if cal.isDate(date, inSameDayAs: now) { return "Today \(time)" }
    if let y = cal.date(byAdding: .day, value: -1, to: now), cal.isDate(date, inSameDayAs: y) { return "Yesterday \(time)" }
    if cal.isDate(date, equalTo: now, toGranularity: .year) { return "\(date.formatted(.dateTime.day().month(.abbreviated))) \(time)" }
    return date == .distantPast ? "--" : date.formatted(.dateTime.day().month(.abbreviated).year())
}

extension URL {
    /// "iCloud Drive › Terra", "T9 › One Tool": the readable version of a path.
    var friendlyPath: String { trail(self).map { FileManager.default.displayName(atPath: $0.path) }.joined(separator: " \u{203A} ") }
}

/// The folders leading to `url`, from the place you think of as the start (iCloud Drive, Home, the disk), not from "/".
func trail(_ url: URL) -> [URL] {
    let roots = [URL.homeDirectory.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs"), URL.homeDirectory]
        + ((try? url.resourceValues(forKeys: [.volumeURLKey]).volume).map { [$0] } ?? [])
    let root = roots.first { url.pathComponents.starts(with: $0.pathComponents) }?.path ?? "/"
    var at = url, out = [url]
    while at.path != root && at.path != "/" { at = at.deletingLastPathComponent(); out.insert(at, at: 0) }
    return out
}

/// Open With: the default app first, then every other app that can open these.
struct OpenWithMenu: View {
    let urls: [URL]

    var body: some View {
        let apps = OpenWith.apps(for: urls)
        Menu("Open With") {
            if let app = apps.preferred {
                Button("\(OpenWith.name(app)) (default)") { OpenWith.open(urls, with: app) }
                if !apps.others.isEmpty { Divider() }
            }
            ForEach(apps.others, id: \.self) { app in
                Button(OpenWith.name(app)) { OpenWith.open(urls, with: app) }
            }
            Divider()
            Button("Other\u{2026}") {
                let panel = NSOpenPanel()
                panel.directoryURL = URL(fileURLWithPath: "/Applications")
                panel.allowedContentTypes = [.application]
                if panel.runModal() == .OK, let app = panel.url { OpenWith.open(urls, with: app) }
            }
        }
    }
}
