import QuickLook
import SwiftUI

@main
struct OneApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    init() {
        // Like Finder, Bindle reopens where you left it. It does this itself (Windows.saveSession) rather than through
        // macOS window restoration, which depends on a system setting and would otherwise open the tabs twice.
        UserDefaults.standard.set(false, forKey: "NSQuitAlwaysKeepsWindows")
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Windows.saveSession(); FinderSwitch.shared.bindleQuits() }
        }
        HotKey.register()
    }

    var body: some Scene {
        WindowGroup(for: Start.self) { $start in
            RootView(start: $start)
        } defaultValue: {
            Start(path: URL.homeDirectory.path, home: true)
        }
        .defaultSize(Layout.window)
        .windowResizability(.contentSize)   // the window is as big as StandardSize says: one size, or full screen
        .windowToolbarStyle(.unified)
        .handlesExternalEvents(matching: [])   // the delegate opens what's sent; SwiftUI would add a blank window each time
        .commands { OneCommands() }
    }
}

/// Quit always quits. macOS refuses to quit while a window shows a sheet (Clean Up), before any delegate
/// is asked, so ⌘Q, the Dock's Quit, logging out and shutting down all go through Windows.quit, which closes
/// the sheets first.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// A folder sent from another app, Terminal (`open .`) or Spotlight, once Bindle opens folders: a window for each.
    func application(_ application: NSApplication, open urls: [URL]) {
        // Folders and disks open. "Show in Finder" for a file arrives here as an open of the file (Bindle opens no
        // files), so a file is shown selected in its folder.
        MainActor.assumeIsolated {
            Windows.openFolders(urls.filter(\.isFolder))
            Windows.reveal(urls.filter { !$0.isFolder })
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated { FinderSwitch.launched(); FileDrag.start(); DiskImages.start() }
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(quit(_:reply:)),
                                                     forEventClass: AEEventClass(kCoreEventClass), andEventID: AEEventID(kAEQuitApplication))
    }
    @objc func quit(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) { MainActor.assumeIsolated { Windows.quit() } }
}

extension FocusedValues {
    @Entry var browser: Browser?
}

struct OneCommands: Commands {
    @FocusedValue(\.browser) private var browser
    @State private var atLogin = Windows.opensAtLogin
    @AppStorage("hotkey") private var hotkey = HotKey.label
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage("translucent") private var translucent = false

    /// Browsing shortcuts are off while typing in the palette or rename field, so ⌘⌫ never trashes files by surprise.
    private var idle: Bool {
        browser.map { b in [b, b.other].compactMap { $0 }.allSatisfy { !$0.palette && $0.renaming == nil && !$0.cleaning } } ?? false
    }
    private var hasSelection: Bool { idle && !(browser?.selection.isEmpty ?? true) }

    private func send(_ action: Selector) { NSApp.sendAction(action, to: nil, from: nil) }

    var body: some Commands {
        CommandGroup(replacing: .sidebar) {}   // no Hide Sidebar: the sidebar stays
        CommandGroup(replacing: .appTermination) {
            Button("Quit Bindle") { Windows.quit() }.keyboardShortcut("q")
        }
        CommandGroup(after: .appSettings) {
            // Bindings that act when set: menu items don't reliably run view modifiers like onChange.
            Toggle("Open at Login", isOn: Binding(get: { atLogin }, set: { atLogin = $0; Windows.opensAtLogin = $0 }))
            Button("Empty Trash\u{2026}") { browser?.emptyTrash() }
                .keyboardShortcut(.delete, modifiers: [.command, .shift]).disabled(browser == nil)
            Divider()
            Toggle("Replace Finder", isOn: Binding(get: { FinderSwitch.shared.on }, set: { FinderSwitch.shared.set($0) }))
            Picker("Search From Any App", selection: Binding(get: { hotkey }, set: { hotkey = $0; HotKey.register() })) {
                ForEach(HotKey.choices, id: \.label) { Text($0.label).tag($0.label) }
            }
        }
        // Copy and Paste act on files while browsing, and on text while you type in search or a name.
        CommandGroup(replacing: .pasteboard) {
            Button("Cut") { send(#selector(NSText.cut(_:))) }.keyboardShortcut("x")
            Button("Copy") { if hasSelection, let b = browser { b.copyFiles(b.selectedURLs) } else { send(#selector(NSText.copy(_:))) } }
                .keyboardShortcut("c")
            Button("Paste") { if idle, let b = browser { b.pasteFiles() } else { send(#selector(NSText.paste(_:))) } }
                .keyboardShortcut("v")
            Button("Select All") { if idle, let b = browser { b.selection = Set(b.items.map(\.url)) } else { send(#selector(NSText.selectAll(_:))) } }
                .keyboardShortcut("a")
        }
        CommandGroup(after: .newItem) {
            Button("New Tab") { Windows.newTab(browser?.url ?? URL.homeDirectory, from: NSApp.keyWindow) }
                .keyboardShortcut("t")
            Button("Open in New Tab") { browser?.selectedURLs.filter(\.isFolder).forEach { browser?.openTab($0) } }
                .keyboardShortcut(.downArrow, modifiers: [.command, .option]).disabled(!hasSelection)
            Button("New Folder") { browser?.newFolder() }
                .keyboardShortcut("n", modifiers: [.command, .shift]).disabled(!idle)
            Divider()
            Button("Open") { browser.map { $0.open($0.selectedURLs) } }
                .keyboardShortcut(.downArrow).disabled(!hasSelection)
            Button("Quick Look") { browser?.togglePreview() }
                .keyboardShortcut("y").disabled(!hasSelection)
            Button("Rename…") { browser?.renaming = browser?.selectedURLs.first }
                .keyboardShortcut("r").disabled(!hasSelection)
            Button("Copy Path") { browser.map { $0.copyPaths($0.selectedURLs) } }
                .keyboardShortcut("c", modifiers: [.command, .option]).disabled(!hasSelection)
            Button("Duplicate") { browser.map { $0.duplicate($0.selectedURLs) } }.disabled(!hasSelection)
            Button("Make Alias") { browser.map { $0.makeAlias($0.selectedURLs) } }
                .keyboardShortcut("l", modifiers: [.command, .control]).disabled(!hasSelection)
            Button("Compress") { browser.map { $0.compress($0.selectedURLs) } }.disabled(!hasSelection)
            ShareLink("Share\u{2026}", items: browser?.selectedURLs ?? []).disabled(!hasSelection)
            Button("Add to Sidebar") { browser?.selectedURLs.filter(\.isFolder).forEach(Pins.add) }
                .keyboardShortcut("t", modifiers: [.command, .control]).disabled(!hasSelection)
            Divider()
            Button("Move to Trash") { browser.map { $0.trash($0.selectedURLs) } }
                .keyboardShortcut(.delete).disabled(!hasSelection)
        }
        CommandGroup(before: .toolbar) {
            Button(browser?.other == nil ? "Split View" : "Close Split View") { browser?.toggleSplit?() }
                .keyboardShortcut("d").disabled(!idle)
            // A menu shortcut, because the file list would otherwise swallow Tab for focus movement.
            Button("Switch Pane") { browser?.switchPane?() }
                .keyboardShortcut(.tab, modifiers: []).disabled(!idle || browser?.other == nil)
            Button("Copy to Other Pane") { browser?.sendToOther(move: false) }
                .keyboardShortcut(KeyEquivalent(Character(UnicodeScalar(NSF5FunctionKey)!)), modifiers: [])
                .disabled(!hasSelection || browser?.other == nil)
            Button("Move to Other Pane") { browser?.sendToOther(move: true) }
                .keyboardShortcut(KeyEquivalent(Character(UnicodeScalar(NSF6FunctionKey)!)), modifiers: [])
                .disabled(!hasSelection || browser?.other == nil)
            Divider()
            Button("as List") { browser?.mode = .list }.keyboardShortcut("1").disabled(browser == nil)
            Button("as Grid") { browser?.mode = .grid }.keyboardShortcut("2").disabled(browser == nil)
            if let browser { SortMenu(browser: browser) }
            Divider()
            Button(browser?.showHidden == true ? "Hide Hidden Files" : "Show Hidden Files") { browser?.showHidden.toggle() }
                .keyboardShortcut(".", modifiers: [.command, .shift]).disabled(browser == nil)
            Button(browser?.inspector == true ? "Hide Info" : "Show Info") { browser?.inspector.toggle() }
                .keyboardShortcut("i").disabled(browser == nil)
            Picker("Appearance", selection: $appearance) {
                ForEach(Appearance.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            Toggle("Translucent Background", isOn: $translucent)
            Divider()
        }
        CommandMenu("Workspaces") { WorkspaceMenu(browser: browser) }
        CommandGroup(replacing: .help) {
            Button("Welcome to Bindle") { Welcome.shared.show(in: NSApp.keyWindow ?? browser?.window) }
        }
        CommandMenu("Go") {
            Button("Search Everything…  (\(HotKey.label) from any app)") { if browser?.palette == true { browser?.closePalette() } else { browser?.openPalette() } }
                .keyboardShortcut("k").disabled(browser == nil)
            Button("Search") { browser?.openPalette() }.keyboardShortcut("f").disabled(browser == nil)
            Divider()
            Button("Back") { browser?.goBack() }.keyboardShortcut("[").disabled(!idle || !(browser?.canGoBack ?? false))
            Button("Forward") { browser?.goForward() }.keyboardShortcut("]").disabled(!idle || !(browser?.canGoForward ?? false))
            Button("Enclosing Folder") { browser?.goUp() }.keyboardShortcut(.upArrow).disabled(!idle)
            Divider()
            ForEach(Place.favorites) { place in
                Button(place.name) { browser?.go(place.url) }
                    .keyboardShortcut(place.key, modifiers: [.command, .shift]).disabled(!idle)
            }
            Divider()
            Button("Clean Up…") { browser?.cleaning = true }
                .keyboardShortcut("k", modifiers: [.command, .shift]).disabled(!idle)
            Button("Open in Terminal") { browser?.openInTerminal() }
                .keyboardShortcut("t", modifiers: [.command, .option]).disabled(browser == nil)
        }
    }
}

enum Pane { case left, right }

enum Layout {
    /// Fits a 13-inch MacBook Air with the Dock showing, and leaves the files room even with Info open.
    static let window = CGSize(width: 1200, height: 760)
    /// The widest a folder's contents grow in full screen.
    static let column: CGFloat = 1080
    /// The frame around the page, and the page's corners: concentric with the window's own rounding.
    static let margin: CGFloat = 10
    static let sheetRadius: CGFloat = 14
    static let inspector: CGFloat = 280
}

/// One size, designed for, like CleanMyMac: every screen is laid out for exactly this window.
/// Full screen is the other layout, and there everything stretches to the display.
struct StandardSize: ViewModifier {
    let window: NSWindow?
    @State private var fullScreen = false

    func body(content: Content) -> some View {
        content
            // One point of give in height: macOS only offers full screen to windows that can resize at all.
            .frame(minWidth: Layout.window.width, maxWidth: fullScreen ? .infinity : Layout.window.width,
                   minHeight: Layout.window.height, maxHeight: fullScreen ? .infinity : Layout.window.height + 1)
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
                if let window, note.object as? NSWindow === window { Windows.allowFullScreen(window) }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.willEnterFullScreenNotification)) { note in
                if note.object as? NSWindow === window { fullScreen = true }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { note in
                if let window, note.object as? NSWindow === window { fullScreen = false; window.setContentSize(Layout.window) }
            }
    }
}


struct RootView: View {
    @State private var left: Browser
    @State private var right: Browser?
    @State private var active = Pane.left
    @FocusState private var focus: Pane?
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage("translucent") private var translucent = false
    @Environment(\.undoManager) private var undo
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openWindow) private var openWindow

    /// Kept up to date as you browse, so a window macOS reopens after a relaunch comes back where you left it.
    @Binding private var start: Start

    init(start: Binding<Start>) {
        _start = start
        let browser = Browser(url: URL(fileURLWithPath: start.wrappedValue.path))
        browser.home = start.wrappedValue.home == true
        _left = State(initialValue: browser)
    }

    /// Sidebar, toolbar, search, Info and the menus all act on the pane you're working in.
    private var browser: Browser { active == .right ? right ?? left : left }
    private var panes: [Browser] { [left] + (right.map { [$0] } ?? []) }
    private var toaster: Browser { panes.first { $0.toast != nil } ?? browser }
    private var worker: Browser? { panes.first { $0.job != nil } }

    var body: some View {
        // One continuous frame, no split-view seam: the sidebar sits straight on the window's glass, and the page
        // floats inside that frame as a sheet with the same margin on every side it doesn't share with the sidebar.
        HStack(spacing: 0) {
            Sidebar(browser: browser)
                .listStyle(.sidebar)
                .frame(width: 236)   // one size, designed for: the sidebar doesn't drift
                .layoutPriority(1)
            Group {
                if let right {
                    // Two equal halves with a hairline between, rather than AppKit's split view, which lays its
                    // panes out as if the toolbar weren't there and clips their headers.
                    HStack(spacing: 0) {
                        pane(left, .left)
                        Rule(vertical: true)
                        pane(right, .right)
                    }
                } else {
                    page(left, .left)
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity)   // the page gives way when Info opens; the sidebar never does
            // The page is a sheet of paper resting on the window's glass. Its corners are concentric with the window's
            // (window radius minus the margin), a hairline gives it an edge, and two shadows lift it: a tight one
            // for contact, a wide soft one for air. By night a faint light rim does what shadows can't.
            .clipShape(RoundedRectangle(cornerRadius: Layout.sheetRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Layout.sheetRadius, style: .continuous).strokeBorder(Paper.rim))
            .shadow(color: .black.opacity(0.07), radius: 1, y: 0.5)
            .shadow(color: .black.opacity(0.12), radius: 16, y: 6)
            .padding([.trailing, .bottom], Layout.margin)
            .padding(.top, 2)
            .toolbar { toolbar }
            // Info opens beside the page, on the frame's glass, and the page gives it room.
            if browser.inspector {
                Inspector(browser: browser)
                    .frame(width: Layout.inspector)
                    .overlay(alignment: .topTrailing) {
                        Button { browser.inspector = false } label: {
                            Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.secondary)
                                .frame(width: 26, height: 26)
                                .background(Paper.line, in: Circle())
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Close Info  ⌘I")
                        .accessibilityLabel("Close Info")
                        .padding(.top, 4).padding(.trailing, 14)
                    }
                    .padding(.bottom, Layout.margin)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(Motion.settle, value: browser.inspector)
        .background(GlassFrame())
        .containerBackground(for: .window) {
            ZStack { Rectangle().fill(translucent ? .ultraThinMaterial : .regularMaterial); GlassTint() }
        }
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .navigationTitle(browser.home ? "Home" : FileManager.default.displayName(atPath: browser.url.path))
        .toolbar(removing: .title)   // the folder's name is drawn large in the page itself
        .tint(Paper.accent)
        .preferredColorScheme(appearance.scheme)
        // The palette opens hundreds of times a day, so it appears instantly, Raycast-style: no animation.
        .overlay(alignment: .top) {
            if browser.palette {
                ZStack(alignment: .top) {
                    Color.black.opacity(0.28).ignoresSafeArea()   // enough to push the files back, in dark mode too
                        .onTapGesture { browser.closePalette() }
                    Palette(browser: browser).padding(.top, 56)
                }
            }
        }
        .overlay(alignment: .bottom) { toastLayer }
        .modifier(WelcomeOverlay(window: left.window))
        .sheet(isPresented: Bindable(browser).cleaning) { CleanupView(browser: browser) }
        .background { Color.clear.sheet(isPresented: Bindable(browser).savingWorkspace) { SaveWorkspace(browser: browser) } }
        .focusedSceneValue(\.browser, browser)
        .background(WindowReader { Windows.adopt($0, left) })
        .onReceive(NotificationCenter.default.publisher(for: .summonPalette)) { note in
            guard note.object as? NSWindow === left.window else { return }
            browser.summoned = true
            browser.palette = true
        }
        .onAppear {
            left.undo = undo
            wire()
            Windows.openWindow = openWindow
            Windows.openPending()
            if let path = start.right, right == nil {   // a workspace tab that was split
                toggleSplit()
                right?.go(URL(fileURLWithPath: path))
                focus = .left
            }
        }
        .onChange(of: focus) { if let focus { active = focus } }
        .onChange(of: active) { old, new in
            let from = old == .right ? right ?? left : left, to = new == .right ? right ?? left : left
            to.inspector = from.inspector
        }
        .onDisappear {   // these closures capture the view, which holds the browsers: a cycle that would keep closed windows alive
            for b in panes { b.toggleSplit = nil; b.switchPane = nil }
        }
        .onChange(of: left.url) { start.path = left.url.path }
        .onChange(of: left.home) { start.home = left.home ? true : nil }
        .onChange(of: start.home) { if start.home == true { left.home = true } }
        // A restored window gets its saved value after the view is built: catch up, without a Back step to the default folder.
        .onChange(of: start.path) { left.restore(start.path) }
        .onChange(of: right?.url) { start.right = right?.url.path }
        .modifier(StandardSize(window: left.window))
    }

    /// One side of the split. A thin accent line marks the side that menus and keys act on.
    private func pane(_ b: Browser, _ side: Pane) -> some View {
        page(b, side)
            .frame(minWidth: 280, maxWidth: .infinity)
            .overlay(alignment: .top) {
                Rectangle().fill(Paper.accent).frame(height: 2)
                    .opacity(active == side ? 1 : 0)
                    .animation(.easeOut(duration: 0.15), value: active)
            }
    }

    /// Home and a folder are different places, so going between them crossfades rather than snapping.
    /// Folder to folder stays instant, like Finder: it happens hundreds of times a day.
    private func page(_ b: Browser, _ side: Pane) -> some View {
        ZStack {
            if b.home { HomeView(browser: b).transition(.opacity) }
            else { FolderView(browser: b, pane: side, focus: $focus).transition(.opacity) }
        }
        .animation(Motion.calm(0.35), value: b.home)
    }

    /// Hands the browsers their window-level actions. Runs again on reappear, since onDisappear unhooks them.
    private func wire() {
        for b in panes {
            b.toggleSplit = toggleSplit
            b.switchPane = right == nil ? nil : { active = active == .right ? .left : .right; focus = active }
        }
    }

    /// ⌘D. The new pane opens on the same folder, ready to navigate somewhere else.
    private func toggleSplit() {
        if right == nil {
            let b = Browser(url: left.url)
            b.window = left.window
            b.undo = undo
            b.toggleSplit = toggleSplit
            left.other = b
            b.other = left
            right = b
            wire()
            focus = .right
        } else {
            left.other = nil
            left.switchPane = nil
            right = nil
            focus = .left
            active = .left
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button { browser.goBack() } label: { Label("Back", systemImage: "chevron.left") }
                .disabled(!browser.canGoBack).help("Back  ⌘[")
            Button { browser.goForward() } label: { Label("Forward", systemImage: "chevron.right") }
                .disabled(!browser.canGoForward).help("Forward  ⌘]")
        }
        ToolbarItem(placement: .primaryAction) {
            Segmented(options: [.init(label: "List  ⌘1", icon: "list.bullet", value: Browser.Mode.list),
                                .init(label: "Grid  ⌘2", icon: "square.grid.2x2", value: .grid)],
                      selection: Bindable(browser).mode)
                .disabled(browser.home).opacity(browser.home ? 0.45 : 1)
        }
        ToolbarItem(placement: .primaryAction) {
            ShareLink(items: browser.selectedURLs) { Label("Share", systemImage: "square.and.arrow.up") }
                .help("Share: AirDrop, Mail, Messages and more")
                .disabled(browser.selection.isEmpty)
        }
        ToolbarItem(placement: .primaryAction) {
            Button { browser.inspector.toggle() } label: { Label("Info", systemImage: browser.inspector ? "info.circle.fill" : "info.circle") }
                .help(browser.inspector ? "Hide Info  ⌘I" : "Show Info  ⌘I")
        }
    }

    private var toastLayer: some View {
        ZStack {
            if let worker, let job = worker.job {
                JobView(job: job) { worker.stopJob.stop = true }
                    .padding(.bottom, 44)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .opacity.combined(with: .offset(y: 14)).combined(with: .scale(scale: 0.96)),
                        removal: .opacity.combined(with: .scale(scale: 0.98))))
            } else if let toast = toaster.toast {
                ToastView(toast: toast) { toaster.toast = nil }
                    .padding(.bottom, 44)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .opacity.combined(with: .offset(y: 14)).combined(with: .scale(scale: 0.96)),
                        removal: .opacity.combined(with: .scale(scale: 0.98))))
                    .task(id: toast.id) {
                        try? await Task.sleep(for: .seconds(4))
                        if toaster.toast?.id == toast.id { toaster.toast = nil }
                    }
            }
        }
        .animation(Motion.settle, value: toaster.toast?.id)
        .animation(Motion.settle, value: worker?.job != nil)
    }
}

struct ToastView: View {
    let toast: Toast
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Mascot(size: 22)
            Text(toast.text).lineLimit(2)
            if let undo = toast.undo {
                Button("Undo") { undo(); dismiss() }
                    .buttonStyle(PressStyle()).fontWeight(.semibold)
                    .padding(.horizontal, 12).frame(height: 28)
                    .background(Paper.onInk.opacity(0.16), in: Capsule())
            }
        }
        .font(.callout)
        .foregroundStyle(Paper.onInk)
        .padding(.leading, 12).padding(.trailing, toast.undo == nil ? 18 : 8).frame(minHeight: 44)
        .floatingGlass(Capsule(), paper: Paper.ink, tint: 0.82)
        .shadow(color: .black.opacity(0.22), radius: 16, y: 8)
    }
}

/// A copy that takes a while: what's happening, how far along, and a way out.
struct JobView: View {
    let job: Job
    let stop: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Mascot(size: 30, mood: .calm)
            VStack(alignment: .leading, spacing: 6) {
                Text(job.title).fontWeight(.medium).lineLimit(1).truncationMode(.middle).frame(width: 300, alignment: .leading)
                Bar(value: job.fraction).frame(width: 300)
                    .animation(.linear(duration: 0.1), value: job.fraction)   // steady motion, no easing
                Text(job.detail).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    .lineLimit(1).frame(width: 300, alignment: .leading)
            }
            Button("Stop", action: stop).buttonStyle(PressStyle()).fontWeight(.semibold).foregroundStyle(Paper.accent)
        }
        .font(.callout)
        .padding(.horizontal, 18).padding(.vertical, 12)
        .floatingGlass(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.16), radius: 18, y: 8)
    }
}

/// The one filled button: ink on paper, for the main action of a card or sheet.
struct InkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Ink(configuration: configuration) }

    private struct Ink: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var enabled
        var body: some View {
            configuration.label
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Paper.onInk)
                .padding(.horizontal, 14).frame(height: 32)
                .background(Paper.ink, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .opacity(enabled ? 1 : 0.35)
                .contentShape(Rectangle())
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(Motion.press, value: configuration.isPressed)
        }
    }
}

/// Subtle press feedback for custom buttons: the interface visibly hears the click.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}
