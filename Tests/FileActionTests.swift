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
