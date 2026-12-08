// The AppleSMC access pattern and the CHTE/CHIE control strategy in this file
// are adapted from ChargeWatch by TY-teo (MIT License).
// See Resources/ThirdParty/ChargeWatch/LICENSE and NOTICE.
// The legacy CH0B/CH0C compatibility path is an independent implementation
// based on the public SMC key semantics used by pre-Tahoe Apple Silicon Macs.

import Darwin
import Foundation
import IOKit

enum HelperExit: Int32 {
    case success = 0
    case invalidArguments = 2
    case smcUnavailable = 3
    case unsafeConfiguration = 4
}

enum JSONLineLogger {
    private static let lock = NSLock()
    private static let maximumFileBytes: Int64 = 1 * 1_024 * 1_024
    private static let maximumTotalBytes: Int64 = 4 * 1_024 * 1_024
    private static let retentionInterval: TimeInterval = 14 * 86_400
    static var fileURL: URL?

    private static func safeMessage(_ message: String) -> String {
        var result = message
        if let userPath = try? NSRegularExpression(pattern: #"/Users/[^/\s]+"#) {
            result = userPath.stringByReplacingMatches(
                in: result,
                range: NSRange(result.startIndex..., in: result),
                withTemplate: "~"
            )
        }
        if let serialAssignment = try? NSRegularExpression(
            pattern: #"(?i)\b(serial(?:Number)?|batterySerial|diskSerial)\s*[:=]\s*[^\s,;}]+"#
        ) {
            result = serialAssignment.stringByReplacingMatches(
                in: result,
                range: NSRange(result.startIndex..., in: result),
                withTemplate: "$1=[REDACTED]"
            )
        }
        return result
    }

    static func write(
        _ severity: String,
        category: String,
        event: String,
        message: String,
        metrics: [String: Int64]? = nil
    ) {
        guard let fileURL else { return }
        var record: [String: Any] = [
            "timestamp": ISO8601DateFormatter().string(from: Date()),
            "severity": severity,
            "subsystem": "com.chengxin.drive-battery-health-viewer",
            "category": category,
            "event": event,
            "message": safeMessage(message),
            "source": "CHARGE-HELPER"
        ]
        if let metrics { record["metrics"] = metrics }
        guard let data = try? JSONSerialization.data(withJSONObject: record),
              var line = String(data: data, encoding: .utf8)?.data(using: .utf8) else { return }
        line.append(0x0A)
        lock.lock()
        defer { lock.unlock() }
        do {
            let directory = fileURL.deletingLastPathComponent()
            if !FileManager.default.fileExists(atPath: directory.path) {
                try FileManager.default.createDirectory(
                    at: directory, withIntermediateDirectories: false,
                    attributes: [.posixPermissions: 0o755, .ownerAccountID: 0, .groupOwnerAccountID: 0]
                )
            }
            var directoryInfo = stat()
            guard lstat(directory.path, &directoryInfo) == 0,
                  (directoryInfo.st_mode & S_IFMT) == S_IFDIR,
                  directoryInfo.st_uid == 0,
                  directoryInfo.st_mode & 0o022 == 0 else {
                throw CocoaError(.fileWriteNoPermission)
            }
            try rotateAndCleanIfNeeded(fileURL)
            if !FileManager.default.fileExists(atPath: fileURL.path) {
                FileManager.default.createFile(atPath: fileURL.path, contents: nil)
                try FileManager.default.setAttributes(
                    [.posixPermissions: 0o644, .ownerAccountID: 0, .groupOwnerAccountID: 0],
                    ofItemAtPath: fileURL.path
                )
            }
            let handle = try FileHandle(forWritingTo: fileURL)
            try handle.seekToEnd()
            try handle.write(contentsOf: line)
            try handle.close()
        } catch {
            FileHandle.standardError.write(Data("charge helper log failure\n".utf8))
        }
    }

    private static func rotateAndCleanIfNeeded(_ current: URL) throws {
        let manager = FileManager.default
        if let attributes = try? manager.attributesOfItem(atPath: current.path),
           let size = attributes[.size] as? NSNumber,
           size.int64Value >= maximumFileBytes {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
            let archive = current.deletingLastPathComponent()
                .appendingPathComponent("charge-helper-\(formatter.string(from: Date())).jsonl")
            try manager.moveItem(at: current, to: archive)
        }
        let directory = current.deletingLastPathComponent()
        guard let files = try? manager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return }
        let cutoff = Date().addingTimeInterval(-retentionInterval)
        var retained: [(URL, Date, Int64)] = []
        for url in files where url.lastPathComponent.hasPrefix("charge-helper") && url.pathExtension == "jsonl" {
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey])
            guard values?.isRegularFile == true else { continue }
            let modified = values?.contentModificationDate ?? .distantPast
            if url != current && modified < cutoff {
                try? manager.removeItem(at: url)
            } else {
                retained.append((url, modified, Int64(values?.fileSize ?? 0)))
            }
        }
        var total = retained.reduce(Int64(0)) { $0 + $1.2 }
        for file in retained.sorted(by: { $0.1 < $1.1 }) where total > maximumTotalBytes {
            guard file.0 != current else { continue }
            if (try? manager.removeItem(at: file.0)) != nil { total -= file.2 }
        }
    }
}

enum SMC {
    private static let kOpen: UInt32 = 0
    private static let kYPC: UInt32 = 2
    private static let kRead: UInt8 = 5
    private static let kWrite: UInt8 = 6
    private static let kInfo: UInt8 = 9
    private static let kOK: UInt8 = 0
    private static let size = 80
    private static let keyOffset = 0
    private static let dataSizeOffset = 28
    private static let resultOffset = 40
    private static let selectorOffset = 42
    private static let bytesOffset = 48
    private static var connection: io_connect_t = 0
    private static let lock = NSLock()

    static func start() -> Bool {
        lock.lock()
        defer { lock.unlock() }

        // Use the AppleSMC client used by the historical working helper. The
        // charge-control keys are queried through this service connection;
        // AppleSMCKeysEndpoint does not speak this 80-byte transaction format.
        let service = IOServiceGetMatchingService(
            kIOMainPortDefault,
            IOServiceMatching("AppleSMC")
        )
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 1, &connection) == KERN_SUCCESS else { return false }
        _ = IOConnectCallMethod(connection, kOpen, nil, 0, nil, 0, nil, nil, nil, nil)
        return true
    }

    static func stop() {
        lock.lock()
        defer { lock.unlock() }
        if connection != 0 {
            IOServiceClose(connection)
            connection = 0
        }
    }

    static func keyInfoSize(_ key: String) -> UInt32? {
        lock.lock()
        defer { lock.unlock() }
        var input = [UInt8](repeating: 0, count: size)
        putUInt32(&input, keyOffset, fourCC(key))
        input[selectorOffset] = kInfo
        guard let output = call(input), output[resultOffset] == kOK else { return nil }
        return getUInt32(output, dataSizeOffset)
    }

    static func read(_ key: String, size requestedSize: UInt32) -> [UInt8]? {
        lock.lock()
        defer { lock.unlock() }
        return readUnlocked(key, size: requestedSize)
    }

    @discardableResult
    static func write(_ key: String, value: [UInt8]) -> Bool {
        guard !value.isEmpty, value.count <= 32 else { return false }
        lock.lock()
        defer { lock.unlock() }
        var input = [UInt8](repeating: 0, count: size)
        putUInt32(&input, keyOffset, fourCC(key))
        putUInt32(&input, dataSizeOffset, UInt32(value.count))
        input[selectorOffset] = kWrite
        for (index, byte) in value.enumerated() { input[bytesOffset + index] = byte }
        // The SMC command result is the reliable acknowledgement for charge
        // control. Some firmware does not mirror a successful control command
        // byte-for-byte when it is read back, so read-back must not decide
        // whether a supported method is usable.
        guard let output = call(input), output[resultOffset] == kOK else { return false }
        return true
    }

    /// CH0B/CH0C accept writes on firmware that does not always expose a
    /// dependable immediate read-back. For these legacy keys the successful
    /// AppleSMC command result is the acknowledgement.
    @discardableResult
    static func writeLegacyCommand(_ key: String, value: [UInt8]) -> Bool {
        write(key, value: value)
    }

    private static func readUnlocked(_ key: String, size requestedSize: UInt32) -> [UInt8]? {
        guard requestedSize > 0, requestedSize <= 32 else { return nil }
        var input = [UInt8](repeating: 0, count: size)
        putUInt32(&input, keyOffset, fourCC(key))
        putUInt32(&input, dataSizeOffset, requestedSize)
        input[selectorOffset] = kRead
        guard let output = call(input), output[resultOffset] == kOK else { return nil }
        return Array(output[bytesOffset..<(bytesOffset + Int(requestedSize))])
    }

    private static func call(_ input: [UInt8]) -> [UInt8]? {
        guard connection != 0 else { return nil }
        var output = [UInt8](repeating: 0, count: size)
        var outputSize = size
        let result = input.withUnsafeBytes { inputBytes in
            output.withUnsafeMutableBytes { outputBytes in
                IOConnectCallStructMethod(
                    connection,
                    kYPC,
                    inputBytes.baseAddress,
                    size,
                    outputBytes.baseAddress,
                    &outputSize
                )
            }
        }
        return result == KERN_SUCCESS ? output : nil
    }

    private static func fourCC(_ value: String) -> UInt32 {
        value.utf8.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }

    private static func putUInt32(_ bytes: inout [UInt8], _ offset: Int, _ value: UInt32) {
        bytes[offset] = UInt8(value & 0xff)
        bytes[offset + 1] = UInt8((value >> 8) & 0xff)
        bytes[offset + 2] = UInt8((value >> 16) & 0xff)
        bytes[offset + 3] = UInt8((value >> 24) & 0xff)
    }

    private static func getUInt32(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
        UInt32(bytes[offset]) |
            (UInt32(bytes[offset + 1]) << 8) |
            (UInt32(bytes[offset + 2]) << 16) |
            (UInt32(bytes[offset + 3]) << 24)
    }
}

extension JSONDecoder {
    static var chargeProtection: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

extension JSONEncoder {
    static var chargeProtection: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
}
