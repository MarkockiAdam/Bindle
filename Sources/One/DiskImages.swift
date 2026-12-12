import AppKit
import UniformTypeIdentifiers

/// Opening a disk image mounts it, and Finder is what normally shows the disk afterwards. While Bindle stands in
/// for Finder nobody would, so a mounted image (opened here, in a browser or anywhere else) gets a Bindle window.
@MainActor enum DiskImages {
    static func start() {
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didMountNotification, object: nil, queue: .main) { note in
            guard let volume = note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL else { return }
            MainActor.assumeIsolated { mounted(volume) }
        }
    }

    /// Opens a file in its app. An image that's already mounted has nothing left to mount, so its disk is shown instead.
    static func open(_ url: URL) {
        guard FinderSwitch.shared.on, isImage(url) else { NSWorkspace.shared.open(url); return }
        Task {
            let volume = await Task.detached { volumes()[url.resolvingSymlinksInPath().path] }.value
            if let volume { Windows.show(volume) } else { NSWorkspace.shared.open(url) }
        }
    }

    private static func mounted(_ volume: URL) {
        // Only disks people see: not simulators' and installers' hidden mounts.
        guard FinderSwitch.shared.on, volume.deletingLastPathComponent().path == "/Volumes",
              (try? volume.resourceValues(forKeys: [.volumeIsBrowsableKey]))?.volumeIsBrowsable == true else { return }
        Task {
            // A plugged-in drive isn't an image: like Finder, it just appears in the sidebar.
            let isImage = await Task.detached { volumes().values.contains { $0.path == volume.path } }.value
            if isImage { Windows.show(volume) }
        }
    }

    nonisolated static func isImage(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension)?.conforms(to: .diskImage) ?? false
    }

    /// Mounted images, each with the disk it became.
    nonisolated private static func volumes() -> [String: URL] {
        let task = Process(), pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        task.arguments = ["info", "-plist"]
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        guard (try? task.run()) != nil else { return [:] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return volumes(in: data)
    }

    /// Reads `hdiutil info -plist`.
    nonisolated static func volumes(in plist: Data) -> [String: URL] {
        let root = (try? PropertyListSerialization.propertyList(from: plist, format: nil)) as? [String: Any]
        var found: [String: URL] = [:]
        for image in root?["images"] as? [[String: Any]] ?? [] {
            guard let path = image["image-path"] as? String,
                  let mount = (image["system-entities"] as? [[String: Any]])?.lazy.compactMap({ $0["mount-point"] as? String }).first
            else { continue }
            found[URL(fileURLWithPath: path).resolvingSymlinksInPath().path] = URL(fileURLWithPath: mount, isDirectory: true)
        }
        return found
    }
}
