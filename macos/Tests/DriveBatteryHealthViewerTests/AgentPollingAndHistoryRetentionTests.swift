import ChargeProtectionCore
import Foundation
import Testing
@testable import DriveBatteryChargeLimitAgent
@testable import DriveBatteryHealthViewer

@Suite("Agent polling cache and history retention")
struct AgentPollingAndHistoryRetentionTests {
    @MainActor
    @Test
    func agentSkipsRedundantJSONDecodingWhileEnforcingSixtySecondFreshness() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("dbhv-agent-cache-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let configURL = root.appendingPathComponent("configuration.json")
        let statusURL = root.appendingPathComponent("status.json")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]

        let t0 = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970))
        var configuration = ChargeProtectionConfiguration(
            enabled: true,
            fixedLimit: .eighty,
            temporaryFullCharge: false,
            managementMode: .softwareAvailable,
            showMenuBarStatus: true,
            updatedAt: t0,
            revision: UUID()
        )
        try encoder.encode(configuration).write(to: configURL, options: .atomic)

        var report = ChargeProtectionStatus(
            helperVersion: "1.1.2.18",
            timestamp: t0,
            installed: true,
            enabled: true,
            fixedLimit: .eighty,
            temporaryFullCharge: false,
            configurationUpdatedAt: configuration.updatedAt,
            configurationRevision: configuration.revision,
            holding: true,
            adapterConnected: true,
            batteryPercentage: 80,
            controlMethod: .chte
        )
        try encoder.encode(report).write(to: statusURL, options: .atomic)

        let agent = ChargeLimitAgentModel(
            configurationDirectory: root,
            statusURL: statusURL,
            operatingSystemVersion: OperatingSystemVersion(majorVersion: 15, minorVersion: 7, patchVersion: 0)
        )
        #expect(agent.configurationDecodeCount == 1)
        #expect(agent.statusDecodeCount == 1)

        // Repeated polls while files are untouched must skip disk reads & JSON decoding.
        for age: TimeInterval in [0, 1, 15, 45, 59] {
            agent.reload(now: t0.addingTimeInterval(age))
            #expect(agent.configurationDecodeCount == 1)
            #expect(agent.statusDecodeCount == 1)
            #expect(agent.status?.timestamp == t0)
            #expect(ChargeLimitAgentPresentationState.resolve(
                configuration: agent.configuration, status: agent.status, now: t0.addingTimeInterval(age)
            ) == .limitReached)
        }

        // At the 60-second boundary, status must expire even though the file was never rewritten.
        agent.reload(now: t0.addingTimeInterval(60))
        #expect(agent.configurationDecodeCount == 1)
        #expect(agent.statusDecodeCount == 1)
        #expect(agent.status == nil)
        #expect(!agent.shouldShowStatusItem)
        #expect(agent.presentationState == .protectionUnconfirmed)

        // Rewriting status.json invalidates the metadata cache and restores live status.
        report.timestamp = t0.addingTimeInterval(60)
        report.batteryPercentage = 85
        try encoder.encode(report).write(to: statusURL, options: .atomic)
        agent.reload(now: t0.addingTimeInterval(60))
        #expect(agent.configurationDecodeCount == 1)
        #expect(agent.statusDecodeCount == 2)
        #expect(agent.status?.timestamp == t0.addingTimeInterval(60))
        #expect(agent.status?.batteryPercentage == 85)
        #expect(ChargeLimitAgentPresentationState.resolve(
            configuration: agent.configuration, status: agent.status, now: t0.addingTimeInterval(60)
        ) == .aboveLimit)

        // Removing status.json clears cached status without crashing; recreating reloads it.
        try FileManager.default.removeItem(at: statusURL)
        agent.reload(now: t0.addingTimeInterval(61))
        #expect(agent.status == nil)
        #expect(agent.statusDecodeCount == 2)

        report.timestamp = t0.addingTimeInterval(61)
        try encoder.encode(report).write(to: statusURL, options: .atomic)
        agent.reload(now: t0.addingTimeInterval(61))
        #expect(agent.statusDecodeCount == 3)
        #expect(agent.status?.timestamp == t0.addingTimeInterval(61))

        // Updating configuration.json triggers exactly one configuration decode.
        configuration.fixedLimit = .ninety
        configuration.renewRevision(now: t0.addingTimeInterval(62))
        try encoder.encode(configuration).write(to: configURL, options: .atomic)
        agent.reload(now: t0.addingTimeInterval(62))
        #expect(agent.configurationDecodeCount == 2)
        #expect(agent.statusDecodeCount == 3)
        #expect(agent.configuration.fixedLimit == .ninety)
    }

    @Test
    func historyStoreCapsRetentionAndDeletesOnlyOldestRecords() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("dbhv-history-cap-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        #expect(HistoryStore.defaultMaxRecords == 200)
        #expect(HistoryStore(directory: root).maxRecords == 200)

        let unrelatedFile = root.appendingPathComponent("notes.txt")
        try Data("keep".utf8).write(to: unrelatedFile)

        let store = HistoryStore(directory: root, maxRecords: 5)
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        var savedIDs: [UUID] = []
        for index in 1...8 {
            let snapshot = HealthSnapshot(
                generatedAt: base.addingTimeInterval(Double(index) * 10),
                computerName: "Mac-\(index)",
                drives: [],
                batteries: []
            )
            let record = try store.save(snapshot: snapshot, source: .refresh, hideSerials: true)
            savedIDs.append(record.id)
        }

        let loaded = try store.load()
        #expect(loaded.count == 5)
        #expect(loaded.map(\.snapshot.computerName) == ["Mac-8", "Mac-7", "Mac-6", "Mac-5", "Mac-4"])
        #expect(Set(loaded.map(\.id)) == Set(savedIDs.suffix(5)))

        let filesOnDisk = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        let historyFiles = filesOnDisk.filter { $0.lastPathComponent.hasSuffix(".hhv.json") }
        #expect(historyFiles.count == 5)
        #expect(FileManager.default.fileExists(atPath: unrelatedFile.path))
    }

    @Test
    func historyStorePreservesCompatibilityWithLegacyFilenamesWhenPruning() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("dbhv-history-legacy-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let legacyRecord = HistoryRecord(
            source: .export,
            snapshot: HealthSnapshot(generatedAt: base.addingTimeInterval(-3600), computerName: "Legacy-Mac", drives: [], batteries: [])
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let legacyURL = root.appendingPathComponent("custom-legacy-name.hhv.json")
        try encoder.encode(legacyRecord).write(to: legacyURL, options: .atomic)
        try FileManager.default.setAttributes(
            [.modificationDate: base.addingTimeInterval(-3600)],
            ofItemAtPath: legacyURL.path
        )

        let store = HistoryStore(directory: root, maxRecords: 3)
        #expect(try store.load().map(\.snapshot.computerName) == ["Legacy-Mac"])

        for index in 1...3 {
            let snapshot = HealthSnapshot(
                generatedAt: base.addingTimeInterval(Double(index) * 60),
                computerName: "Modern-\(index)",
                drives: [],
                batteries: []
            )
            try store.save(snapshot: snapshot, source: .refresh, hideSerials: true)
        }

        let loaded = try store.load()
        #expect(loaded.count == 3)
        #expect(loaded.map(\.snapshot.computerName) == ["Modern-3", "Modern-2", "Modern-1"])
        #expect(!FileManager.default.fileExists(atPath: legacyURL.path))
    }
}
