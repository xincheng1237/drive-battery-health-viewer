import Darwin
import Foundation

public enum PowerUIOwnershipLeaseState: String, Codable, Equatable, Sendable {
    case preEngaging
    case activeEighty
    case restoredTopOff
    case deferredToSystem
}

public struct PowerUIOwnershipMarker: Codable, Equatable, Sendable {
    public static let schemaVersion = 1
    public static let identifier = "com.chengxin.drivebatteryhealthviewer.chargehelper"

    public let schema: Int
    public let helperIdentifier: String
    public let targetPercentage: Int
    public let lastKnownBatteryPercentage: Int?
    public let leaseState: PowerUIOwnershipLeaseState

    public init(leaseState: PowerUIOwnershipLeaseState = .activeEighty, lastKnownBatteryPercentage: Int?) {
        self.schema = Self.schemaVersion
        self.helperIdentifier = Self.identifier
        self.targetPercentage = 80
        self.lastKnownBatteryPercentage = lastKnownBatteryPercentage
        self.leaseState = leaseState
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schema = try container.decode(Int.self, forKey: .schema)
        helperIdentifier = try container.decode(String.self, forKey: .helperIdentifier)
        targetPercentage = try container.decode(Int.self, forKey: .targetPercentage)
        lastKnownBatteryPercentage = try container.decodeIfPresent(Int.self, forKey: .lastKnownBatteryPercentage)
        leaseState = try container.decodeIfPresent(PowerUIOwnershipLeaseState.self, forKey: .leaseState) ?? .activeEighty
    }

    public var isValid: Bool {
        schema == Self.schemaVersion && helperIdentifier == Self.identifier &&
            targetPercentage == 80 && lastKnownBatteryPercentage.map { (0...100).contains($0) } != false
    }
}

public enum PowerUIOwnershipInspection: Equatable, Sendable {
    case unowned
    case owned(PowerUIOwnershipMarker)
    case corrupted(String)
}

public func inspectPowerUIOwnershipFile(at url: URL, requireRoot: Bool = true) -> PowerUIOwnershipInspection {
    let descriptor = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
    guard descriptor >= 0 else {
        return errno == ENOENT ? .unowned : .corrupted("Unable to open the ownership marker")
    }
    let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    var information = stat()
    guard fstat(descriptor, &information) == 0,
          information.st_mode & S_IFMT == S_IFREG, information.st_nlink == 1,
          !requireRoot || (information.st_uid == 0 && information.st_gid == 0),
          information.st_mode & 0o7777 == 0o600,
          (1...4096).contains(information.st_size) else {
        return .corrupted("Unsafe ownership marker metadata")
    }
    guard let data = try? file.read(upToCount: 4097), data.count <= 4096,
          let marker = try? JSONDecoder().decode(PowerUIOwnershipMarker.self, from: data),
          marker.isValid else {
        return .corrupted("Invalid ownership marker contents")
    }
    return .owned(marker)
}

public enum PowerUIOwnershipStore {
    public static func write(_ marker: PowerUIOwnershipMarker, to url: URL) throws {
        let owner: (uid: uid_t, gid: gid_t)? = geteuid() == 0 ? (0, 0) : nil
        try SecureAtomicFile.write(JSONEncoder().encode(marker), to: url, mode: 0o600, owner: owner)
        try syncDirectory(url.deletingLastPathComponent())
    }

    public static func remove(at url: URL) throws {
        guard unlink(url.path) == 0 || errno == ENOENT else { throw posixError() }
        try syncDirectory(url.deletingLastPathComponent())
    }

    private static func syncDirectory(_ url: URL) throws {
        let descriptor = open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else { throw posixError() }
        defer { close(descriptor) }
        guard fsync(descriptor) == 0 else { throw posixError() }
    }

    private static func posixError() -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
}

public enum PowerUIOwnershipBaseline: Equatable, Sendable {
    case clean, restoredTopOff, system, unknown, other
}

/// A provisional marker is never accepted as authority, even after a restart.
public func acquirePowerUIOwnership(
    inspection: PowerUIOwnershipInspection,
    baseline: PowerUIOwnershipBaseline,
    percentage: Int,
    persist: (PowerUIOwnershipMarker) throws -> Void,
    retire: () throws -> Void,
    engage: (Bool) -> Bool,
    restore: () -> Bool
) throws -> Bool {
    guard (1..<100).contains(percentage), baseline != .system, baseline != .unknown else { return false }
    let ownsPolicy: Bool
    switch inspection {
    case .owned(let marker) where marker.leaseState == .activeEighty:
        ownsPolicy = baseline != .clean
    case .owned(let marker) where marker.leaseState == .restoredTopOff && baseline == .restoredTopOff:
        ownsPolicy = true
    case .unowned, .owned:
        guard baseline == .clean else { return false }
        ownsPolicy = false
    case .corrupted:
        return false
    }

    if !ownsPolicy {
        try persist(PowerUIOwnershipMarker(leaseState: .preEngaging, lastKnownBatteryPercentage: percentage))
    }
    guard engage(ownsPolicy) else {
        // The failed request gives no authority over the visible policy.
        if !ownsPolicy { try retire() }
        return false
    }
    do {
        try persist(PowerUIOwnershipMarker(lastKnownBatteryPercentage: percentage))
        return true
    } catch {
        if !ownsPolicy {
            // Only the newly acknowledged, in-process request authorizes this
            // restoration. Retire provisional evidence even if it fails.
            let restored = restore()
            try retire()
            if !restored { throw CocoaError(.fileWriteUnknown) }
        }
        throw error
    }
}

/// The caller verifies both parent directories before invoking this operation.
public func migratePowerUIOwnership(
    marker: URL, backup: URL, preparing: Bool, requireRoot: Bool = true,
    baseline: () -> PowerUIOwnershipBaseline
) throws {
    if preparing {
        switch inspectPowerUIOwnershipFile(at: marker, requireRoot: requireRoot) {
        case .unowned: return
        case .owned(let previous):
            // Stopping a legacy Helper can itself run restoration. Before
            // stopping it, require a readable state without a system pause.
            switch baseline() {
            case .system:
                throw CocoaError(.fileWriteUnknown, userInfo: [
                    NSLocalizedDescriptionKey: "The system has paused the charge limit. Retry the Helper upgrade after the pause ends."
                ])
            case .unknown:
                throw CocoaError(.fileReadUnknown, userInfo: [
                    NSLocalizedDescriptionKey: "The system charging state could not be verified. Retry the Helper upgrade when the status is available."
                ])
            case .clean, .restoredTopOff, .other:
                break
            }
            try PowerUIOwnershipStore.write(previous, to: backup)
        case .corrupted: throw CocoaError(.fileReadCorruptFile)
        }
        return
    }

    let inspection = inspectPowerUIOwnershipFile(at: backup, requireRoot: requireRoot)
    if case .corrupted = inspection { throw CocoaError(.fileReadCorruptFile) }
    let current = inspectPowerUIOwnershipFile(at: marker, requireRoot: requireRoot)
    if case .corrupted = current { throw CocoaError(.fileReadCorruptFile) }
    if case .unowned = inspection, case .unowned = current { return }
    switch baseline() {
    case .clean:
        try PowerUIOwnershipStore.remove(at: marker)
    case .system:
        // A pause can start while the old process is stopping. Keep the
        // prior record for diagnosis without authorizing writes on resume.
        guard case .owned(let previous) = inspection,
              previous.leaseState != .preEngaging else {
            try PowerUIOwnershipStore.remove(at: marker)
            return
        }
        try PowerUIOwnershipStore.write(PowerUIOwnershipMarker(
            leaseState: .deferredToSystem, lastKnownBatteryPercentage: previous.lastKnownBatteryPercentage
        ), to: marker)
    case .restoredTopOff:
        guard case .owned(let previous) = inspection,
              previous.leaseState == .activeEighty || previous.leaseState == .restoredTopOff else {
            try PowerUIOwnershipStore.remove(at: marker)
            return
        }
        try PowerUIOwnershipStore.write(PowerUIOwnershipMarker(
            leaseState: .restoredTopOff, lastKnownBatteryPercentage: previous.lastKnownBatteryPercentage
        ), to: marker)
    case .unknown, .other:
        throw CocoaError(.fileReadUnknown)
    }
}

public let verifiedPowerUIMacOSBuilds: Set<String> = ["24H212"]
public func isVerifiedPowerUIMacOSBuild(_ buildVersion: String) -> Bool {
    verifiedPowerUIMacOSBuilds.contains(buildVersion)
}

public struct UnverifiedPowerUIBuildWarning {
    private var lastUnverifiedBuildReported: String?

    public init() {}

    public mutating func observe(_ build: String?) -> String? {
        if let build, isVerifiedPowerUIMacOSBuild(build) {
            lastUnverifiedBuildReported = nil
            return nil
        }
        let reportedBuild = build ?? "unknown"
        guard lastUnverifiedBuildReported != reportedBuild else { return nil }
        lastUnverifiedBuildReported = reportedBuild
        return reportedBuild
    }
}

public func currentOSBuildVersion() -> String? {
    var size: Int = 0
    sysctlbyname("kern.osversion", nil, &size, nil, 0)
    guard size > 0 else { return nil }
    var buffer = [CChar](repeating: 0, count: size)
    guard sysctlbyname("kern.osversion", &buffer, &size, nil, 0) == 0 else { return nil }
    return String(cString: buffer)
}
