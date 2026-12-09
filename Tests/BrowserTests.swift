import Foundation
import Testing
@testable import Bindle

/// A folder that's gone (deleted, renamed, its disk ejected, or restored after a relaunch) lands on the
/// nearest folder that still exists, never an error page.
@MainActor @Test func missingFolderFallsBackToParent() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("one-gone-\(UUID())")
    let deep = dir.appendingPathComponent("a/b")
    try FileManager.default.createDirectory(at: deep, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let browser = Browser(url: deep)
    #expect(browser.url.path == deep.path)
    try FileManager.default.removeItem(at: dir.appendingPathComponent("a"))
    browser.load()
    #expect(browser.url.standardizedFileURL.path == dir.standardizedFileURL.path)
    #expect(browser.error == nil)
}

/// Kind is looked up lazily, but still reads the real value.
@Test func kindIsReadOnDemand() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("one-kind-\(UUID()).txt")
    try Data("hi".utf8).write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }
    #expect(!FileItem(file).kind.isEmpty)
}
