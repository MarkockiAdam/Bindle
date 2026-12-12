import Carbon.HIToolbox
import ServiceManagement
import SwiftUI

/// What a window opens on. The UUID keeps two tabs of the same folder from being treated as one window.
struct Start: Codable, Hashable {
    var path: String
    var right: String?   // the second pane's folder, when the tab is split
    var home: Bool?      // showing Home rather than the folder (optional, so saved workspaces still decode)
    var id = UUID()
}

extension Notification.Name {
    static let summonPalette = Notification.Name("summonPalette")
}

/// Glue between SwiftUI windows and AppKit tabs.
@MainActor enum Windows {
    static var openWindow: OpenWindowAction?
    private static var tabHosts: [NSWindow] = []   // one per tab still opening, in order
    private static var paletteOnOpen = false
    private static let browsers = NSMapTable<NSWindow, Browser>.weakToWeakObjects()
    /// Tabs still to open for a workspace, and the window they join.
    private static var queue: [Start] = []
    private static var queueHost: NSWindow?
    private static var resumed = false
    /// Further windows still to reopen after a relaunch, each as its tabs.
    private static var windowsLeft: [[Start]] = []

    /// The tabs of `window`'s tab group, left to right, as they could be reopened.
    static func tabs(of window: NSWindow) -> [Start] {
        (window.tabbedWindows ?? [window]).compactMap { browsers.object(forKey: $0) }
            .map { Start(path: $0.url.path, right: $0.other?.url.path, home: $0.home ? true : nil) }
    }

    /// Opens a workspace as a new window, its tabs one after another (each waits for the previous window to exist).
    static func open(_ workspace: Workspace) {
        guard let first = workspace.tabs.first else { return }
        queue = workspace.tabs.dropFirst().map { Start(path: $0.path, right: $0.right) }
        queueHost = nil
        openWindow?(value: Start(path: first.path, right: first.right))
    }

    /// Opens `url` in a new window that joins `host` as a tab.
    static func newTab(_ url: URL, from host: NSWindow?) {
        let url = url.destination
        if let host { tabHosts.append(host) }
        openWindow?(value: Start(path: url.path))
    }

    /// Called once each window exists: becomes a tab if one was asked for, opens search if summoned.
    /// Every window opens in the middle of its screen. More windows step down and to the right, so none hides another.
    static func center(_ window: NSWindow) {
        guard !window.styleMask.contains(.fullScreen), let screen = window.screen ?? NSScreen.main else { return }
        let others = NSApp.windows.filter { $0 !== window && $0.isVisible && browsers.object(forKey: $0) != nil }.count
        let v = screen.visibleFrame, f = window.frame, step = CGFloat(others) * 26
        window.setFrameOrigin(NSPoint(x: (v.midX - f.width / 2 + step).rounded(), y: (v.midY - f.height / 2 - step).rounded()))
    }

    static func adopt(_ window: NSWindow, _ browser: Browser) {
        browser.window = window
        if Welcome.shared.showing, Welcome.shared.host == nil { Welcome.shared.host = window }   // the first window welcomes
        allowFullScreen(window)
        DispatchQueue.main.async { allowFullScreen(window) }   // SwiftUI sets its own limits after this
        browsers.setObject(browser, forKey: window)
        if let host = tabHosts.first, host !== window {
            tabHosts.removeFirst()
            host.addTabbedWindow(window, ordered: .above)
            window.makeKeyAndOrderFront(nil)
        } else {
            center(window)
            DispatchQueue.main.async { center(window) }   // after SwiftUI and state restoration place it
        }
        if !resumed { resumed = true; resume(browser) }
        if queueHost == nil, !queue.isEmpty { queueHost = window }
        if let host = queueHost {
            if queue.isEmpty { queueHost = nil }
            else { tabHosts.append(host); openWindow?(value: queue.removeFirst()) }
        }
        // This window's tabs are all open: on to the next window of the relaunch, which then gathers its own tabs.
        if queueHost == nil, queue.isEmpty, !windowsLeft.isEmpty {
            let next = windowsLeft.removeFirst()
            queue = Array(next.dropFirst())
            openWindow?(value: next[0])
        }
        if let file = selectOnOpen.removeValue(forKey: browser.url.path) { browser.go(browser.url, select: file) }
        if paletteOnOpen {
            paletteOnOpen = false
            browser.summoned = true
            browser.palette = true
        }
    }

    /// The window keeps one size, but full screen may still fill any display. SwiftUI's fixed-size mode turns
    /// full screen off and copies the fixed size into the full-screen limits, so this undoes both. Runs again
    /// whenever the window becomes active, in case SwiftUI has reapplied them.
    static func allowFullScreen(_ window: NSWindow) {
        window.collectionBehavior.remove(.fullScreenNone)
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.minFullScreenContentSize = Layout.window
        window.maxFullScreenContentSize = NSSize(width: 100_000, height: 100_000)
    }

    /// Closes every sheet, then quits once they've gone.
    static func quit() {
        let sheets = NSApp.windows.contains { $0.attachedSheet != nil }
        for case let browser as Browser in browsers.objectEnumerator() ?? NSEnumerator() {
            browser.cleaning = false; browser.savingWorkspace = false; browser.other?.cleaning = false
        }
        if sheets { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { NSApp.terminate(nil) } } else { NSApp.terminate(nil) }
    }

    /// On quit: every window's tabs, to reopen next launch. Saved back to front, so the window that was
    /// in front opens last and ends up in front again.
    static func saveSession() {
        var seen = Set<ObjectIdentifier>(), groups: [[Start]] = []
        // Closed windows can linger in orderedWindows (SwiftUI keeps them): only ones still on screen or in the Dock count.
        for window in NSApp.orderedWindows where browsers.object(forKey: window) != nil && !seen.contains(ObjectIdentifier(window))
            && (window.isVisible || window.isMiniaturized) {
            let group = window.tabbedWindows ?? [window]
            group.forEach { seen.insert(ObjectIdentifier($0)) }
            groups.append(tabs(of: window))
        }
        UserDefaults.standard.set(try? JSONEncoder().encode(Array(groups.reversed().filter { !$0.isEmpty })), forKey: "windows")
    }

    /// The first window of a launch becomes the first saved window's first tab; its other tabs, then the other
    /// windows, open one after another.
    /// ponytail: window sizes and a split's second pane in that very first tab aren't restored.
    private static func resume(_ browser: Browser) {
        guard let data = UserDefaults.standard.data(forKey: "windows"),
              let saved = try? JSONDecoder().decode([[Start]].self, from: data), let first = saved.first?.first else { return }
        browser.home = first.home == true
        if !browser.home { browser.restore(first.path) }
        queue = Array(saved[0].dropFirst().map { Start(path: $0.path, right: $0.right, home: $0.home) })
        windowsLeft = saved.dropFirst().map { $0.map { Start(path: $0.path, right: $0.right, home: $0.home) } }
    }

    /// Folders other apps asked Bindle to open, waiting for the first window if Bindle is still starting.
    private static var pending: [URL] = []

    /// Files to select once the window showing their folder opens.
    private static var selectOnOpen: [String: URL] = [:]

    /// "Show in Finder" from another app, once Bindle is the file viewer: each file's folder, with the file selected.
    static func reveal(_ urls: [URL]) {
        for url in urls where url.path != "/" {   // like Finder, a folder is shown selected in its parent too
            let parent = url.deletingLastPathComponent()
            selectOnOpen[parent.dir.path] = url
            openFolders([parent])
        }
    }

    static func openFolders(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        NSApp.activate()
        guard let openWindow else { pending += urls; return }
        urls.forEach { openWindow(value: Start(path: $0.path)) }
    }

    /// Brings forward the window already showing `url`, or opens one.
    static func show(_ url: URL) {
        let window = NSApp.windows.first { browsers.object(forKey: $0).map { !$0.home && $0.url.path == url.path } ?? false }
        guard let window else { openFolders([url]); return }
        NSApp.activate()
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
    }

    static func openPending() {
        let urls = pending
        pending = []
        DispatchQueue.main.async { openFolders(urls) }   // after this first window has settled
    }

    /// The system-wide shortcut: bring Bindle forward with search open, from any app.
    static func summon() {
        NSApp.activate()
        let target = NSApp.keyWindow ?? NSApp.mainWindow ?? NSApp.orderedWindows.first { $0.canBecomeMain }
        guard let target else {
            paletteOnOpen = true
            openWindow?(value: Start(path: URL.homeDirectory.path, home: true))
            return
        }
        if target.isMiniaturized { target.deminiaturize(nil) }
        target.makeKeyAndOrderFront(nil)
        NotificationCenter.default.post(name: .summonPalette, object: target)
    }

    static var opensAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set { try? newValue ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() }
    }
}

/// Search from anywhere. Carbon is still the only public API for a global hotkey without Accessibility permission.
/// macOS gives no error when the system already owns a combo (Spotlight takes ⇧⌘Space), so the user can pick another.
enum HotKey {
    static let choices: [(label: String, modifiers: Int)] = [
        ("⌃⇧Space", controlKey | shiftKey),
        ("⌃⌥⌘Space", controlKey | optionKey | cmdKey),
        ("⇧⌘Space", shiftKey | cmdKey),
    ]
    static var label: String {
        let saved = UserDefaults.standard.string(forKey: "hotkey")
        return choices.contains { $0.label == saved } ? saved! : choices[0].label
    }

    private static var ref: EventHotKeyRef?
    private static var installed = false

    /// Registers the saved choice, replacing any earlier one.
    static func register() {
        if !installed {
            installed = true
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                DispatchQueue.main.async { Windows.summon() }
                return noErr
            }, 1, &spec, nil, nil)
        }
        if let ref { UnregisterEventHotKey(ref) }
        let modifiers = choices.first { $0.label == label }!.modifiers
        let id = EventHotKeyID(signature: OSType(0x4F4E4521), id: 1) // "ONE!"
        RegisterEventHotKey(UInt32(kVK_Space), UInt32(modifiers), id, GetApplicationEventTarget(), 0, &ref)
    }
}

/// Hands back the NSWindow a SwiftUI view lives in.
struct WindowReader: NSViewRepresentable {
    let onWindow: (NSWindow) -> Void

    final class Probe: NSView {
        var onWindow: ((NSWindow) -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { onWindow?(window) }
        }
    }

    func makeNSView(context: Context) -> Probe {
        let probe = Probe()
        probe.onWindow = onWindow
        return probe
    }

    func updateNSView(_ nsView: Probe, context: Context) {}
}
