import Foundation
import Testing
@testable import Bindle

/// Real files on disk: same content in three places, plus a same-size impostor that differs only at the very end.
@Test func findsTrueDuplicatesOnly() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("one-dup-\(UUID())")
    let sub = dir.appendingPathComponent("sub")
    try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let body = Data((0..<300_000).map { UInt8($0 % 251) })   // bigger than the 64 KB head, so the full hash runs
    var impostor = body
    impostor[impostor.count - 1] ^= 0xFF
    try body.write(to: dir.appendingPathComponent("report.pdf"))
    try body.write(to: dir.appendingPathComponent("report copy.pdf"))
    try body.write(to: sub.appendingPathComponent("report (1).pdf"))
    try impostor.write(to: dir.appendingPathComponent("other.pdf"))
    try Data(count: 10).write(to: dir.appendingPathComponent("tiny-a"))   // below the size floor
    try Data(count: 10).write(to: dir.appendingPathComponent("tiny-b"))

    let groups = Cleanup.duplicates(Cleanup.files(in: [dir]))
    #expect(groups.count == 1)
    #expect(Set(groups[0].map(\.url.lastPathComponent)) == ["report.pdf", "report copy.pdf", "report (1).pdf"])
    #expect(groups[0][0].url.lastPathComponent == "report.pdf")   // the original is the one kept
}
