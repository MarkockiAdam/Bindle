import Foundation

/// A copy or move in progress, shown in the window until it ends.
struct Job: Equatable {
    var title: String
    var done: Int64 = 0
    var total: Int64
    var started = Date.now
    var fraction: Double { total > 0 ? min(1, Double(done) / Double(total)) : 0 }
    /// "1.2 GB of 4.5 GB · about 30 s left", once there's enough data for an honest estimate.
    var detail: String {
        let f = ByteCountFormatter()
        var s = "\(f.string(fromByteCount: done)) of \(f.string(fromByteCount: total))"
        let elapsed = Date.now.timeIntervalSince(started)
        if done > 0, elapsed > 2 {
            let left = elapsed * Double(total - done) / Double(done)
            let text = DateComponentsFormatter.localizedString(from: DateComponents(second: Int(left.rounded(.up))), unitsStyle: .abbreviated)
            if let text, left >= 1 { s += " · about \(text) left" }
        }
        return s
    }
}

/// Set from the Stop button, read by the copy thread.
final class StopFlag: @unchecked Sendable { var stop = false }   // ponytail: unsynchronized Bool, fine for a one-way flag

/// Bytes a copy will write: file sizes, folders added up.
func byteCount(_ url: URL) -> Int64 {
    let key: Set<URLResourceKey> = [.fileSizeKey]
    // Any directory adds up its contents, packages (.app) included.
    guard (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { return Int64((try? url.resourceValues(forKeys: key))?.fileSize ?? 0) }
    var total: Int64 = 0
    let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(key))
    while let file = walker?.nextObject() as? URL { total += Int64((try? file.resourceValues(forKeys: key))?.fileSize ?? 0) }
    return total
}

private final class CopyContext {
    let report: (Int64) -> Bool
    var finished: Int64 = 0, current: Int64 = 0
    var stopped = false
    var error: Int32 = 0
    init(_ report: @escaping (Int64) -> Bool) { self.report = report }
}

/// The system's copyfile(3): clones on APFS when it can, keeps metadata, and calls `report` with the bytes
/// copied so far. Returning false from `report` stops the copy and removes the partial result.
func copyItem(_ source: URL, to dest: URL, report: @escaping (Int64) -> Bool) throws {
    let ctx = CopyContext(report)
    let state = copyfile_state_alloc()
    defer { copyfile_state_free(state) }
    let callback: copyfile_callback_t = { what, stage, state, _, _, raw in
        let ctx = Unmanaged<CopyContext>.fromOpaque(raw!).takeUnretainedValue()
        // Any file that fails stops the whole copy. Skipping it would make a move delete an original that never arrived.
        if stage == COPYFILE_ERR { ctx.error = errno == 0 ? EIO : errno; return COPYFILE_QUIT }
        if what == COPYFILE_RECURSE_FILE, stage == COPYFILE_START { ctx.finished += ctx.current; ctx.current = 0 }
        if what == COPYFILE_COPY_DATA, stage == COPYFILE_PROGRESS {
            var copied: off_t = 0
            copyfile_state_get(state, UInt32(COPYFILE_STATE_COPIED), &copied)
            ctx.current = Int64(copied)
            if !ctx.report(ctx.finished + ctx.current) { ctx.stopped = true; return COPYFILE_QUIT }
        }
        return COPYFILE_CONTINUE
    }
    copyfile_state_set(state, UInt32(COPYFILE_STATE_STATUS_CB), unsafeBitCast(callback, to: UnsafeRawPointer.self))
    copyfile_state_set(state, UInt32(COPYFILE_STATE_STATUS_CTX), Unmanaged.passUnretained(ctx).toOpaque())
    let ok = withExtendedLifetime(ctx) {
        copyfile(source.path, dest.path, state, copyfile_flags_t(COPYFILE_ALL | COPYFILE_RECURSIVE | COPYFILE_CLONE | COPYFILE_NOFOLLOW)) == 0   // NOFOLLOW: a link copies as a link
    }
    // Stopped copies can come back as a success, so the context, not the return value, says whether it was cut short.
    if ok && !ctx.stopped && ctx.error == 0 { return }
    let code = ctx.error != 0 ? ctx.error : errno
    try? FileManager.default.removeItem(at: dest)
    if ctx.stopped || (ctx.error == 0 && code == ECANCELED) { throw CancellationError() }
    throw NSError(domain: NSPOSIXErrorDomain, code: Int(code), userInfo: [NSFilePathErrorKey: source.path])
}

/// Free space on the disk holding `url`. The "important usage" figure is 0 on many external drives, so fall back to the plain one.
func freeSpace(_ url: URL) -> Int64? {
    let v = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
    if let important = v?.volumeAvailableCapacityForImportantUsage, important > 0 { return important }
    return v?.volumeAvailableCapacity.map(Int64.init)
}

func sameVolume(_ a: URL, _ b: URL) -> Bool {
    let key: Set<URLResourceKey> = [.volumeIdentifierKey]
    guard let x = try? a.resourceValues(forKeys: key).volumeIdentifier,
          let y = try? b.resourceValues(forKeys: key).volumeIdentifier else { return false }
    return x.isEqual(y)
}
