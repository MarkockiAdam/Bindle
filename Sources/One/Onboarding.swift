import SwiftUI
import UniformTypeIdentifiers

/// First run: what Bindle does, the permissions it needs and why, how to use it, and how to make it your Finder.
/// Shown once over the first window; Help › Welcome to Bindle shows it again. Plan: Design/ONBOARDING.md.
@MainActor @Observable final class Welcome {
    static let shared = Welcome()
    /// Raise to show the onboarding again after an update that's worth a tour.
    static let version = 1

    /// Over which window it's showing, if it is.
    var host: NSWindow?
    var showing = UserDefaults.standard.integer(forKey: "welcomed") < Welcome.version
    /// Whether Bindle may read Desktop, Documents and Downloads yet. Until the permissions page, it doesn't, so
    /// macOS's three prompts come when you click Allow, with the reason beside them, not at random on first launch.
    var ready = UserDefaults.standard.integer(forKey: "welcomed") >= Welcome.version
    /// nil until asked.
    var folders: Bool?
    var fullDisk = Welcome.probeFullDisk()

    nonisolated static let protected = [URL.desktopDirectory, .documentsDirectory, .downloadsDirectory]
    nonisolated static func isProtected(_ url: URL) -> Bool { protected.contains { url.path == $0.path || url.path.hasPrefix($0.path + "/") } }

    func show(in window: NSWindow?) { host = window; showing = true }

    func finish() {
        UserDefaults.standard.set(Welcome.version, forKey: "welcomed")
        open()
        showing = false
        host = nil
    }

    /// Lets the sidebar and Home read the protected folders, asking macOS if it hasn't been asked yet.
    func open() {
        guard !ready else { return }
        ready = true
        Tree.forget()
    }

    /// Reads each folder off the main thread: macOS's prompt blocks the read until it's answered, one at a time.
    func askFolders() async {
        let ok = await Task.detached { Welcome.protected.allSatisfy { (try? FileManager.default.contentsOfDirectory(atPath: $0.path)) != nil } }.value
        folders = ok
        open()
    }

    /// Only Full Disk Access can read the privacy database itself; nothing is read from it.
    nonisolated static func probeFullDisk() -> Bool {
        guard let handle = FileHandle(forReadingAtPath: "/Library/Application Support/com.apple.TCC/TCC.db") else { return false }
        try? handle.close()
        return true
    }

    func refresh() {
        fullDisk = Welcome.probeFullDisk()
        if fullDisk { folders = true }
    }

    static func openSettings(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }
}

/// Replace Finder: one switch for everything macOS lets an app take over from Finder.
/// - "Show in Finder" in other apps shows the file in Bindle (the NSFileViewer setting; apps read it when they start).
/// - Finder rests while Bindle runs: no windows and no dot in the Dock. When something makes Finder open a folder
///   (Terminal's `open .`, Spotlight, another app), Bindle opens that folder and closes Finder's window.
/// macOS keeps two things: folders' and disks' default app is Finder's (folders refuse any change; disks change but
/// can't be handed back without a dialog), and Finder's
/// Dock icon is pinned unless System Integrity Protection is switched off. Bindle works around the first and leaves the second.
@MainActor @Observable final class FinderSwitch {
    static let shared = FinderSwitch()
    private static let finder = "com.apple.finder"
    private static let finderURL = URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")
    /// Apple events wait on Finder, and on the user the first time macOS asks: never on the main thread.
    private static let events = DispatchQueue(label: "finder-events")

    private(set) var on = UserDefaults.standard.bool(forKey: "replaceFinder")
    /// False when macOS's "control Finder" permission was refused: folders opened elsewhere then stay in Finder.
    private(set) var allowed = true

    func set(_ on: Bool) {
        self.on = on
        UserDefaults.standard.set(on, forKey: "replaceFinder")
        let me = Bundle.main.bundleIdentifier! as CFString
        CFPreferencesSetAppValue("NSFileViewer" as CFString, on ? me : nil, kCFPreferencesAnyApplication)
        CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
        if on { takeOver() } else { startFinder() }   // turning on also moves Finder's open windows into Bindle
    }

    static func launched() {
        let center = NSWorkspace.shared.notificationCenter
        // Finder coming forward, by launch or by a folder opened from elsewhere: take its folder windows.
        center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { if shared.on, app?.bundleIdentifier == finder { shared.takeOver(delay: 0.25) } }
        }
        // Finder started for something with no window (emptying the Trash): quit it once you're back in Bindle.
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { if shared.on, !finderHasWindows() { shared.quitFinder() } }
        }
        if shared.on { shared.takeOver() }
    }

    /// Leaves the Mac as it was: the Desktop comes back with Finder.
    func bindleQuits() { if on { startFinder() } }

    /// Opens Finder's folder windows in Bindle and closes them; then Finder quits if nothing of its own is open
    /// (Get Info, a copy in progress, AirDrop and the Trash stay with Finder).
    private func takeOver(delay: Double = 0) {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: Self.finder).isEmpty else { return }
        Self.events.asyncAfter(deadline: .now() + delay) {
            var error: NSDictionary?
            let result = NSAppleScript(source: Self.script)?.executeAndReturnError(&error)
            let urls = (result?.stringValue ?? "").split(separator: "\n").compactMap { URL(string: String($0)) }
            let refused = (error?[NSAppleScript.errorNumber] as? Int) == -1743   // errAEEventNotPermitted
            DispatchQueue.main.async {
                self.allowed = !refused
                if !urls.isEmpty { Windows.openFolders(urls) }
                if !Self.finderHasWindows() { self.quitFinder() }
            }
        }
    }

    nonisolated private static let script = """
    tell application "Finder"
        set found to {}
        repeat with w in (get every Finder window)
            try
                set u to URL of (target of w as alias)
                if u does not contain "/.Trash/" then
                    set end of found to u
                    close w
                end if
            end try
        end repeat
        set AppleScript's text item delimiters to linefeed
        return found as text
    end tell
    """

    private func quitFinder() {
        NSRunningApplication.runningApplications(withBundleIdentifier: Self.finder).forEach { $0.terminate() }
    }

    private func startFinder() {
        guard NSRunningApplication.runningApplications(withBundleIdentifier: Self.finder).isEmpty else { return }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        NSWorkspace.shared.openApplication(at: Self.finderURL, configuration: config)
    }

    /// Ordinary windows (layer 0) only: the Desktop is drawn by Finder too, on a lower layer.
    nonisolated static func finderHasWindows() -> Bool {
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: finder).first?.processIdentifier,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return false }
        return list.contains { ($0[kCGWindowOwnerPID as String] as? pid_t) == pid && ($0[kCGWindowLayer as String] as? Int) == 0 }
    }
}

/// Puts the onboarding over the window that's welcoming.
struct WelcomeOverlay: ViewModifier {
    let window: NSWindow?
    func body(content: Content) -> some View {
        content
            .overlay {
                if Welcome.shared.showing, let window, Welcome.shared.host === window { Onboarding().transition(.opacity) }
            }
            .animation(.easeOut(duration: 0.25), value: Welcome.shared.showing)
    }
}

/// The paper card over the window, with its five pages.
struct Onboarding: View {
    @State private var page = 0
    @State private var forward = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let welcome = Welcome.shared
    private let last = 4

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial).overlay(Paper.pane.opacity(0.35)).ignoresSafeArea()
                .onTapGesture {}   // the app underneath waits
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    if page < last {
                        Button("Skip") { welcome.finish() }.buttonStyle(PressStyle())
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                            .keyboardShortcut(.cancelAction)
                    }
                }
                .frame(height: 18)
                ZStack {
                    content.id(page).transition(transition)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                footer
            }
            .padding(.horizontal, 36).padding(.top, 18).padding(.bottom, 24)
            .frame(width: 760, height: 540)
            .background(Paper.pane, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Paper.rim))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: .black.opacity(0.18), radius: 40, y: 18)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in welcome.refresh() }
    }

    /// Pages slide the way you're going. Onboarding is seen once, so it may move more than daily actions do.
    private var transition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(insertion: .opacity.combined(with: .offset(x: forward ? 28 : -28)),
                           removal: .opacity.combined(with: .offset(x: forward ? -28 : 28)))
    }

    private func go(_ to: Int) {
        forward = to > page
        withAnimation(.easeOut(duration: 0.3)) { page = to }
    }

    @ViewBuilder private var content: some View {
        switch page {
        case 0: Hello()
        case 1: Features()
        case 2: Permissions()
        case 3: HowTo()
        default: MakeItYours()
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(0...last, id: \.self) { i in
                    Capsule().fill(i == page ? Paper.accent : Paper.ink.opacity(0.15))
                        .frame(width: i == page ? 18 : 6, height: 6)
                }
            }
            .animation(.easeOut(duration: 0.25), value: page)
            .accessibilityElement().accessibilityLabel("Page \(page + 1) of \(last + 1)")
            Spacer()
            if page > 0 { Button("Back") { go(page - 1) }.buttonStyle(QuietStyle()) }
            Button(page == 0 ? "Get started" : page == last ? "Start using Bindle" : "Continue") {
                if page == 2 { welcome.open() }   // past permissions, the sidebar may read every folder
                if page == last { welcome.finish() } else { go(page + 1) }
            }
            .buttonStyle(InkStyle()).keyboardShortcut(.defaultAction)
        }
    }
}

// MARK: Pages

private struct Title: View {
    let eyebrow: String, title: String, text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(eyebrow.uppercased()).font(.system(size: 11, weight: .semibold)).tracking(0.8).foregroundStyle(Paper.accent)
            Text(title).font(.serif(30))
            Text(text).font(.system(size: 14)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A key cap, like the ones on the website.
struct KeyCap: View {
    let key: String
    var body: some View {
        Text(key).font(.system(size: 11.5, weight: .semibold, design: .rounded)).foregroundStyle(Paper.ink)
            .padding(.horizontal, 6).frame(minWidth: 22, minHeight: 22)
            .background(Paper.field, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Paper.rim))
            .shadow(color: .black.opacity(0.08), radius: 0, y: 1)
    }
}

/// Things that come in, one after another, once.
private struct Stagger: ViewModifier {
    let index: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 10)
            .onAppear { withAnimation(.easeOut(duration: 0.35).delay(0.08 + Double(index) * 0.06)) { shown = true } }
    }
}

private struct Hello: View {
    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Mascot(size: 84).modifier(Stagger(index: 0))
            VStack(spacing: 8) {
                Text("Meet Bindle").font(.serif(44))
                Text("A calmer, faster Finder for your Mac. One search for every disk, two folders side by side,\nand a little folder that tells you what just happened.")
                    .font(.system(size: 15)).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .modifier(Stagger(index: 1))
            Text("Takes about a minute").font(.system(size: 12)).foregroundStyle(.tertiary).modifier(Stagger(index: 2))
            Spacer()
        }
    }
}

private struct Features: View {
    private let items: [(icon: String, title: String, text: String, keys: [String])] = [
        ("magnifyingglass", "Search everything", "Ask the way you'd say it: \u{201C}pdfs from this week\u{201D}. Every disk, as you type.", ["⌘", "K"]),
        ("rectangle.split.2x1", "Side by side", "Two folders at once, and tabs for the rest. Drag between them.", ["⌘", "D"]),
        ("sparkles", "Clean Up", "Duplicates and forgotten installers, found for you. Nothing goes without your say-so.", ["⇧", "⌘", "K"]),
        ("house", "Home", "Recent files and your places, the moment Bindle opens.", []),
    ]
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Title(eyebrow: "What it does", title: "Everything Finder does, calmer.",
                  text: "Four things you'll use every day.")
            Grid(horizontalSpacing: 14, verticalSpacing: 14) {
                ForEach(0..<2) { row in
                    GridRow {
                        ForEach(0..<2) { col in
                            let i = row * 2 + col, item = items[i]
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Image(systemName: item.icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(Paper.accent)
                                        .frame(width: 32, height: 32)
                                        .background(Paper.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    Spacer()
                                    HStack(spacing: 3) { ForEach(item.keys, id: \.self) { KeyCap(key: $0) } }
                                }
                                Text(item.title).font(.system(size: 15, weight: .semibold))
                                Text(item.text).font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(16)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .background(Paper.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .modifier(Stagger(index: i))
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 6)
    }
}

private struct Permissions: View {
    private let welcome = Welcome.shared
    @State private var asking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Title(eyebrow: "Permissions", title: "Let Bindle see your files.",
                  text: "macOS asks before any app reads your folders. Allow these once, and Bindle won't interrupt you later.")
            VStack(spacing: 10) {
                row(icon: "folder", title: "Desktop, Documents and Downloads",
                    text: "Needed to show and search your own folders. macOS asks for each one.",
                    status: welcome.folders) {
                    if welcome.folders == false {
                        Button("Open Settings") { Welcome.openSettings("Privacy_FilesAndFolders") }.buttonStyle(QuietStyle(small: true))
                    } else if welcome.folders == nil {
                        if asking { Spinner() } else {
                            Button("Allow") { asking = true; Task { await welcome.askFolders(); asking = false } }
                                .buttonStyle(InkStyle()).controlSize(.small)
                        }
                    }
                }
                .modifier(Stagger(index: 0))
                row(icon: "internaldrive", title: "Full Disk Access", badge: "Recommended",
                    text: "Every file on every disk, Library and other drives included. Turn on Bindle in the list that opens.",
                    status: welcome.fullDisk ? true : nil) {
                    if !welcome.fullDisk {
                        Button("Open Settings") { Welcome.openSettings("Privacy_AllFiles") }.buttonStyle(QuietStyle(small: true))
                    }
                }
                .modifier(Stagger(index: 1))
            }
            HStack(spacing: 8) {
                Image(systemName: "lock.fill").font(.system(size: 11)).foregroundStyle(Paper.positive)
                Text("Your files never leave your Mac. Search uses the Spotlight index macOS already keeps.")
                    .font(.system(size: 12.5)).foregroundStyle(.secondary)
            }
            .modifier(Stagger(index: 2))
            Spacer(minLength: 0)
        }
        .padding(.top, 6)
        .task { if welcome.ready || welcome.fullDisk { await welcome.askFolders() } }   // already decided: no prompt, just the ticks
    }

    private func row<Action: View>(icon: String, title: String, badge: String? = nil, text: String, status: Bool?,
                                   @ViewBuilder action: () -> Action) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 16, weight: .medium)).foregroundStyle(Paper.accent)
                .frame(width: 36, height: 36)
                .background(Paper.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(title).font(.system(size: 14, weight: .semibold))
                    if let badge { Badge(text: badge, tint: Paper.accent) }
                }
                Text(text).font(.system(size: 12.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if status == true {
                Label("Allowed", systemImage: "checkmark.circle.fill").labelStyle(.titleAndIcon)
                    .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Paper.positive)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            } else if status == false {
                HStack(spacing: 8) {
                    Text("Not allowed").font(.system(size: 12.5, weight: .medium)).foregroundStyle(Paper.warning)
                    action()
                }
            } else {
                action()
            }
        }
        .padding(14)
        .background(Paper.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .animation(.easeOut(duration: 0.2), value: status)
    }
}

private struct HowTo: View {
    private let keys: [([String], String)] = [
        (["⌘", "K"], "Search everything"),
        ([HotKey.label], "Search from any app"),
        (["Space"], "Quick Look"),
        (["⌘", "D"], "Split view"),
        (["⌘", "T"], "New tab"),
        (["↩"], "Open"),
        (["⌘", "R"], "Rename"),
        (["⌘", "⌫"], "Move to Trash"),
        (["⌘", "Z"], "Undo, even a move"),
        (["⌘", "↑"], "Enclosing folder"),
    ]
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Title(eyebrow: "How to use it", title: "Ten keys, and you're fast.",
                  text: "Everything else is where you'd expect: drag to move, double-click to open, right-click for more.")
            Grid(alignment: .leading, horizontalSpacing: 28, verticalSpacing: 18) {
                ForEach(0..<5) { r in
                    GridRow {
                        ForEach(0..<2) { c in
                            let (k, label) = keys[r + c * 5]
                            HStack(spacing: 10) {
                                HStack(spacing: 3) { ForEach(k, id: \.self) { KeyCap(key: $0) } }.frame(width: 92, alignment: .leading)
                                Text(label).font(.system(size: 14))
                            }
                            .modifier(Stagger(index: r + c))
                        }
                    }
                }
            }
            .padding(.horizontal, 22).padding(.vertical, 26)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Paper.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            Spacer(minLength: 0)
        }
        .padding(.top, 6)
    }
}

private struct MakeItYours: View {
    private let welcome = Welcome.shared
    @State private var atLogin = Windows.opensAtLogin
    @AppStorage("hotkey") private var hotkey = HotKey.label

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Title(eyebrow: "Make it your Finder", title: "Bindle, wherever you open a folder.",
                  text: "Choose how far Bindle goes. You can change any of these later from the Bindle menu.")
            VStack(spacing: 0) {
                option("Replace Finder",
                       "Folders, disks and \u{201C}Show in Finder\u{201D} from every app open here, and Finder rests while Bindle runs. Desktop icons hide until you quit Bindle. Turn off to put Finder back.",
                       isOn: Binding(get: { FinderSwitch.shared.on }, set: { FinderSwitch.shared.set($0) }))
                Rule().padding(.leading, 44)
                option("Open at login", "Bindle is ready the moment your Mac is.",
                       isOn: Binding(get: { atLogin }, set: { atLogin = $0; Windows.opensAtLogin = $0 }))
                Rule().padding(.leading, 44)
                HStack(spacing: 14) {
                    Image(systemName: "command").frame(width: 16).foregroundStyle(Paper.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Search from any app").font(.system(size: 13.5, weight: .semibold))
                        Text("Brings Bindle forward with search open.").font(.system(size: 12.5)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Segmented(options: HotKey.choices.map { .init(label: $0.label, value: $0.label) },
                              selection: Binding(get: { hotkey }, set: { hotkey = $0; HotKey.register() }))
                }
                .padding(.vertical, 12)
            }
            .padding(.horizontal, 16)
            .background(Paper.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .modifier(Stagger(index: 0))
            VStack(alignment: .leading, spacing: 6) {
                tip("pin", "Keep Bindle in the Dock: right-click its icon, then Options › Keep in Dock.")
                tip("info.circle", "Finder\u{2019}s icon stays in the Dock: macOS keeps it there. Click it and Finder opens until you\u{2019}re back in Bindle.")
            }
            .modifier(Stagger(index: 1))
            Spacer(minLength: 0)
        }
        .padding(.top, 6)
    }

    private func option(_ title: String, _ text: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 14) {
            Toggle(title, isOn: isOn).toggleStyle(PaperCheck()).labelsHidden().frame(width: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13.5, weight: .semibold))
                Text(text).font(.system(size: 12.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .onTapGesture { isOn.wrappedValue.toggle() }
    }

    private func tip(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: icon).font(.system(size: 11)).foregroundStyle(.secondary).frame(width: 14)
            Text(text).font(.system(size: 12.5)).foregroundStyle(.secondary)
        }
    }
}
