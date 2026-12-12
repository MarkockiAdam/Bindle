import Foundation
import Testing
@testable import Bindle

/// Duplicate, Make Alias and Compress make their results beside the originals, with Finder's names.
@MainActor @Test func fileActionsMakeFinderNamedResults() async throws {
    let fm = FileManager.default
    let dir = fm.temporaryDirectory.appendingPathComponent("one-actions-\(UUID())")
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: dir) }
    let a = dir.appendingPathComponent("alpha.txt"), b = dir.appendingPathComponent("beta.txt")
    try Data("a".utf8).write(to: a)
    try Data("b".utf8).write(to: b)
    let browser = Browser(url: dir)

    browser.duplicate([a])
    browser.duplicate([a])
    #expect(fm.fileExists(atPath: dir.appendingPathComponent("alpha copy.txt").path))
    #expect(fm.fileExists(atPath: dir.appendingPathComponent("alpha copy 2.txt").path))

    browser.makeAlias([b])
    let alias = dir.appendingPathComponent("beta.txt alias")
    #expect(try URL(resolvingAliasFileAt: alias).lastPathComponent == "beta.txt")

    browser.compress([a])
    browser.compress([a, b])
    for _ in 0..<50 where !(fm.fileExists(atPath: dir.appendingPathComponent("alpha.txt.zip").path)
                             && fm.fileExists(atPath: dir.appendingPathComponent("Archive.zip").path)) {
        try await Task.sleep(for: .milliseconds(100))
    }
    #expect(fm.fileExists(atPath: dir.appendingPathComponent("alpha.txt.zip").path))
    #expect(fm.fileExists(atPath: dir.appendingPathComponent("Archive.zip").path))
}

@Test func emptyTrashErasesOnlyWhatsInTheGivenFolders() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("bindle-trash-\(UUID().uuidString)")
    let trash = root.appendingPathComponent("Trash"), keep = root.appendingPathComponent("Keep")
    for dir in [trash, keep, trash.appendingPathComponent("old folder")] { try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) }
    try Data("x".utf8).write(to: trash.appendingPathComponent("a.txt"))
    try Data("x".utf8).write(to: trash.appendingPathComponent("old folder/b.txt"))
    try Data("x".utf8).write(to: trash.appendingPathComponent(".DS_Store"))
    try Data("x".utf8).write(to: keep.appendingPathComponent("c.txt"))
    defer { try? FileManager.default.removeItem(at: root) }

    #expect(TrashCan.items(in: [trash]).count == 2)   // .DS_Store isn't counted
    let result = TrashCan.empty([trash])
    #expect(result.removed == 2 && result.failed == 0)
    #expect(TrashCan.items(in: [trash]).isEmpty)
    #expect(FileManager.default.fileExists(atPath: trash.path))                        // the Trash itself stays
    #expect(FileManager.default.fileExists(atPath: keep.appendingPathComponent("c.txt").path))   // nothing else is touched
}

/// An installer's disk has an "Applications" link to drop the app on: links to folders are folders, others aren't.
@Test func linksToFoldersAreFolders() throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent("bindle-links-\(UUID().uuidString)")
    defer { try? fm.removeItem(at: root) }
    let apps = root.appendingPathComponent("Apps"), file = root.appendingPathComponent("a.txt")
    try fm.createDirectory(at: apps, withIntermediateDirectories: true)
    try Data("x".utf8).write(to: file)
    func link(_ name: String, to path: String) throws -> URL {
        let url = root.appendingPathComponent(name)
        try fm.createSymbolicLink(atPath: url.path, withDestinationPath: path)
        return url
    }
    let toApps = try link("Applications", to: apps.path)
    #expect(toApps.isFolder && FileItem(toApps).isFolder)
    #expect(toApps.destination.resolvingSymlinksInPath().path == apps.resolvingSymlinksInPath().path)
    #expect(try !FileItem(link("file link", to: file.path)).isFolder)
    #expect(try !FileItem(link("broken", to: "/nowhere-\(UUID().uuidString)")).isFolder)
    #expect(try !FileItem(link("loop", to: root.appendingPathComponent("loop").path)).isFolder)
}

@Test func mountedImagesAreReadFromHdiutil() throws {
    let plist: [String: Any] = ["images": [
        ["image-path": "/d/App.dmg", "system-entities": [["dev-entry": "/dev/disk9"], ["mount-point": "/Volumes/App"]]],
        ["image-path": "/d/Unmounted.dmg", "system-entities": [["dev-entry": "/dev/disk8"]]],
    ]]
    let found = DiskImages.volumes(in: try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0))
    #expect(found.mapValues(\.path) == ["/d/App.dmg": "/Volumes/App"])
    #expect(DiskImages.isImage(URL(fileURLWithPath: "/d/App.dmg")) && !DiskImages.isImage(URL(fileURLWithPath: "/d/a.zip")))
}

/// Installing: the app dropped on a disk's "Applications" link lands in the folder it leads to.
@MainActor @Test func droppingOnALinkCopiesIntoItsFolder() async throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent("bindle-install-\(UUID().uuidString)")
    defer { try? fm.removeItem(at: root) }
    let disk = root.appendingPathComponent("Disk"), apps = root.appendingPathComponent("Apps"), app = disk.appendingPathComponent("Demo.app")
    try fm.createDirectory(at: app.appendingPathComponent("Contents"), withIntermediateDirectories: true)
    try fm.createDirectory(at: apps, withIntermediateDirectories: true)
    let link = disk.appendingPathComponent("Applications")
    try fm.createSymbolicLink(at: link, withDestinationURL: apps)

    Browser(url: disk).receive([app], into: link)
    let landed = apps.appendingPathComponent("Demo.app/Contents").path
    for _ in 0..<100 where !fm.fileExists(atPath: landed) { try await Task.sleep(for: .milliseconds(20)) }
    #expect(fm.fileExists(atPath: landed))
    #expect(try fm.destinationOfSymbolicLink(atPath: link.path) == apps.path)   // the link itself is untouched
}
