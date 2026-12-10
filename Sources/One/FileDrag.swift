import AppKit

/// Drags files out of Bindle the way Finder does: an AppKit dragging session carrying every selected file,
/// offering move and delete as well as copy, so the Dock's Trash, Finder, Mail and every other app accept it.
/// (SwiftUI's own drag offers copy only, and the Dock's Trash ignores that.)
@MainActor final class FileDrag: NSObject, NSDraggingSource {
    static let shared = FileDrag()
    /// The file row under the pointer, as rows report it on hover.
    private var hovered: (url: URL, browser: Browser)?
    /// Where a press started on a file row: a drag begins once it moves a few points.
    private var press: (point: NSPoint, window: NSWindow, url: URL, browser: Browser)?
    private var dragged: (urls: [URL], browser: Browser)?

    static func hover(_ url: URL, _ browser: Browser, _ inside: Bool) {
        if inside { shared.hovered = (url, browser) } else if shared.hovered?.url == url { shared.hovered = nil }
    }

    static func start() {
        NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { shared.handle($0) }
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        switch event.type {
        case .leftMouseDown:
            press = nil
            if let (url, browser) = hovered, browser.renaming == nil, !browser.palette,
               let window = event.window, window === browser.window {
                press = (event.locationInWindow, window, url, browser)
            }
        case .leftMouseUp:
            press = nil
        case .leftMouseDragged:
            guard let p = press, event.window === p.window, let view = p.window.contentView,
                  hypot(event.locationInWindow.x - p.point.x, event.locationInWindow.y - p.point.y) > 4 else { return event }
            press = nil
            // A selected file brings the whole selection, in the folder's order; any other file goes alone.
            let b = p.browser
            let urls = b.selection.contains(p.url) ? b.items.map(\.url).filter { b.selection.contains($0) } : [p.url]
            let origin = view.convert(p.point, from: nil)
            let items = urls.prefix(64).enumerated().map { i, url in
                let item = NSDraggingItem(pasteboardWriter: url as NSURL)
                let icon = NSWorkspace.shared.icon(forFile: url.path)
                let step = CGFloat(min(i, 4)) * 5   // a small fanned stack, like Finder's
                item.setDraggingFrame(NSRect(x: origin.x - 24 + step, y: origin.y - 24 - step, width: 48, height: 48), contents: icon)
                return item
            }
            dragged = (urls, b)
            let session = view.beginDraggingSession(with: items, event: event, source: self)
            session.animatesToStartingPositionsOnCancelOrFail = true
            return nil
        default: break
        }
        return event
    }

    nonisolated func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .move, .generic, .link, .delete] : [.copy, .move, .generic]
    }

    /// Dropped on the Dock's Trash. The Dock usually moves the files itself; if they're still here, Bindle trashes
    /// them, with Undo. Either way Bindle says what happened.
    nonisolated func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        MainActor.assumeIsolated {
            defer { dragged = nil }
            guard operation == .delete, let (urls, browser) = dragged else { return }
            let left = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
            if !left.isEmpty { browser.trash(left) }
            else { browser.toast = Toast(text: "Moved \(plural(urls.count)) to Trash.") }
        }
    }
}
