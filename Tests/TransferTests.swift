import AppKit
import Foundation
import Testing
@testable import Bindle

/// A folder with nested files copies completely, and the byte count it reports matches what landed.
@Test func copiesFolderTree() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("one-copy-\(UUID())")
    let src = dir.appendingPathComponent("src"), deep = src.appendingPathComponent("a/b")
    try FileManager.default.createDirectory(at: deep, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    try Data(repeating: 7, count: 300_000).write(to: src.appendingPathComponent("one.bin"))
    try Data(repeating: 9, count: 123_456).write(to: deep.appendingPathComponent("two.bin"))

    let dest = dir.appendingPathComponent("dest")
    try copyItem(src, to: dest) { _ in true }
    #expect(byteCount(dest) == 423_456)
    #expect(try Data(contentsOf: dest.appendingPathComponent("a/b/two.bin")) == Data(repeating: 9, count: 123_456))
}

/// One unreadable file fails the whole copy and leaves nothing behind, so a move can never delete an original that didn't arrive.
@Test func failedFileFailsTheCopy() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("one-fail-\(UUID())")
    let src = dir.appendingPathComponent("src")
    try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
    defer {
        try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: src.appendingPathComponent("locked.bin").path)
        try? FileManager.default.removeItem(at: dir)
    }
    try Data(repeating: 1, count: 200_000).write(to: src.appendingPathComponent("fine.bin"))
    try Data(repeating: 2, count: 200_000).write(to: src.appendingPathComponent("locked.bin"))
    try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: src.appendingPathComponent("locked.bin").path)

    let dest = dir.appendingPathComponent("dest")
    #expect(throws: (any Error).self) { try copyItem(src, to: dest) { _ in true } }
    #expect(!FileManager.default.fileExists(atPath: dest.path))
}

/// ⌘C puts real file references on the pasteboard, the kind Finder writes and ⌘V reads back.
@MainActor @Test func copiesFilesToPasteboard() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("one-paste-\(UUID())")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let a = dir.appendingPathComponent("a.txt"), b = dir.appendingPathComponent("b folder")
    try Data("a".utf8).write(to: a)
    try FileManager.default.createDirectory(at: b, withIntermediateDirectories: false)

    let board = NSPasteboard(name: .init("one-test-\(UUID())"))
    defer { board.releaseGlobally() }
    Browser(url: dir).copyFiles([a, b], to: board)
    #expect(Browser.files(on: board).map(\.standardizedFileURL.path) == [a, b].map(\.standardizedFileURL.path))
    #expect(board.types?.contains(.fileURL) == true)
}
