import Darwin
import Foundation

public enum SecureAtomicFile {
    /// Set the final ownership and mode before publishing the inode.
    public static func write(
        _ data: Data,
        to url: URL,
        mode: mode_t,
        owner: (uid: uid_t, gid: gid_t)? = nil
    ) throws {
        var template = url.deletingLastPathComponent()
            .appendingPathComponent(".dbhv-write.XXXXXX").path.utf8CString
        let descriptor = template.withUnsafeMutableBufferPointer { mkstemp($0.baseAddress!) }
        guard descriptor >= 0 else { throw posixError() }

        let temporaryPath = template.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        var published = false
        defer { if !published { _ = unlink(temporaryPath) } }

        if let owner, fchown(descriptor, owner.uid, owner.gid) != 0 { throw posixError() }
        try file.write(contentsOf: data)
        guard fchmod(descriptor, mode) == 0 else { throw posixError() }
        try file.synchronize()
        try file.close()
        guard rename(temporaryPath, url.path) == 0 else { throw posixError() }
        published = true
    }

    private static func posixError() -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
}
