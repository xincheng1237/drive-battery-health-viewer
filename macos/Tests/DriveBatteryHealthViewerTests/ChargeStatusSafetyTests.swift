import AppKit
import ChargeProtectionCore
import Combine
import Foundation
import Testing
@testable import DriveBatteryHealthViewer
@testable import DriveBatteryChargeLimitAgent

@Suite("Charge status evidence")
@MainActor
struct ChargeStatusSafetyTests {
    enum ConnectedState: CaseIterable {
        case systemFull, systemFullPending, calibrating, calibrationPending, failure
        case systemPause, limitReached, aboveLimit, waitingBelowFull
    }

    @Test(arguments: ConnectedState.allCases)
    func menuItemFollowsPowerWhileOverviewKeepsSystemPolicy(_ scenario: ConnectedState) throws {
        let fixture = try ChargeStatusFixture()
        defer { fixture.cleanUp() }
        let manager = fixture.manager()
        let agent = ChargeLimitAgentModel(configurationDirectory: fixture.directory, statusURL: fixture.statusURL,
                                          operatingSystemVersion: .init(majorVersion: 15, minorVersion: 7, patchVersion: 0))
        let now = Date()
        var report = sampleChargeStatus(at: now)
        report.configurationUpdatedAt = manager.configuration.updatedAt
        report.configurationRevision = manager.configuration.revision
        report.controlMethod = .powerUIOptimized80
        report.systemChargeOverride = .inactive
        report.systemCalibration = .inactive
        report.powerUIPolicyConfirmed = true
        let expected: ChargeLimitAgentPresentationState
        switch scenario {
        case .systemFull:
            report.systemChargeOverride = .chargingToFull
            expected = .systemTemporaryFullCharge
        case .systemFullPending:
            report.systemChargeOverride = .awaitingConfirmation
            expected = .systemFullChargeAwaitingConfirmation
        case .calibrating:
            report.systemCalibration = .calibrating
            expected = .systemCalibration
        case .calibrationPending:
            report.systemCalibration = .awaitingConfirmation
            expected = .systemCalibrationAwaitingConfirmation
        case .failure:
            report.lastError = "Synthetic charger fault"
            expected = .attentionRequired
        case .systemPause:
            report.powerUIPolicyConfirmed = false
            report.holding = false
            report.unownedPowerUIObservation = .pausedAtLimit
            report.batteryPercentage = 80
            expected = .systemPausedAtLimit
        case .limitReached:
            report.batteryPercentage = 80
            expected = .limitReached
        case .aboveLimit:
            expected = .aboveLimit
        case .waitingBelowFull:
            report.batteryPercentage = 100
            report.holding = false
            report.powerUIPolicyConfirmed = false
            expected = .waitingForBatteryBelowFull
        }

        for connected: Bool? in [true, false, nil, true] {
            report.adapterConnected = connected
            try fixture.write(report)
            agent.reload(now: now)
            manager.reloadStatus(now: now)
            #expect(agent.shouldShowStatusItem == (connected == true && scenario != .waitingBelowFull))
            #expect(manager.isWaitingForBatteryBelowFull == (scenario == .waitingBelowFull))
            if connected == true {
                #expect(agent.presentationState == expected)
            }
            #expect(manager.systemChargeOverrideState == report.systemChargeOverride)
            #expect(manager.systemCalibrationState == report.systemCalibration)
            #expect(manager.systemChargingPaused == (
                report.systemChargeOverride?.defersChargeControl == true ||
                report.systemCalibration?.defersChargeControl == true
            ))
            #expect(manager.currentHelperError == report.lastError)
        }
    }

    @Test func everyAgentStateHasTheExpectedTemplateGlyph() throws {
        typealias State = ChargeLimitAgentPresentationState
        let visible: [State] = [
            .systemTemporaryFullCharge, .systemFullChargeAwaitingConfirmation,
            .systemCalibration, .systemCalibrationAwaitingConfirmation,
            .systemPausedAtLimit, .attentionRequired, .protectionActive, .limitReached, .aboveLimit
        ]
        for state in visible {
            let image = try #require(ChargeLimitAgentStatusItemController.statusItemImage(for: state))
            #expect(image.isTemplate)
        }
        let hidden: [State] = [
            .protectionUnconfirmed, .waitingForBatteryBelowFull, .temporaryFullChargeRequested, .temporaryFullCharge
        ]
        for state in hidden {
            #expect(ChargeLimitAgentStatusItemController.statusItemImage(for: state) == nil)
        }
        let pausedGlyph = try #require(ChargeLimitAgentStatusItemController.statusItemImage(for: .systemPausedAtLimit))
        let limitGlyph = try #require(ChargeLimitAgentStatusItemController.reachedLimitImage())
        let pausedPixels = try #require(pausedGlyph.tiffRepresentation)
        #expect(pausedPixels == limitGlyph.tiffRepresentation)
        let fullChargeGlyph = ChargeLimitAgentStatusItemController.systemFullChargeImage()
        #expect(fullChargeGlyph.isTemplate)
        #expect(fullChargeGlyph.size == NSSize(width: 24, height: 16))
        let bitmap = try #require(fullChargeGlyph.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
        let visiblePixelCount = (0..<bitmap.pixelsHigh).reduce(0) { count, y in
            count + (0..<bitmap.pixelsWide).filter { x in
                (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.05
            }.count
        }
        #expect(visiblePixelCount > 100)
        #expect((0..<bitmap.pixelsHigh).allSatisfy { (bitmap.colorAt(x: 0, y: $0)?.alphaComponent ?? 0) <= 0.05 })
        #expect((0..<bitmap.pixelsHigh).allSatisfy { (bitmap.colorAt(x: bitmap.pixelsWide - 1, y: $0)?.alphaComponent ?? 0) <= 0.05 })

        let fullChargeData = try #require(fullChargeGlyph.tiffRepresentation)
        let reachedData = try #require(ChargeLimitAgentStatusItemController.reachedLimitImage()?.tiffRepresentation)
        let calibratingData = try #require(ChargeLimitAgentStatusItemController.calibratingImage().tiffRepresentation)
        #expect(fullChargeData != reachedData)
        #expect(fullChargeData != calibratingData)

        for state: State in [.systemTemporaryFullCharge, .systemFullChargeAwaitingConfirmation] {
            let stateImage = try #require(ChargeLimitAgentStatusItemController.statusItemImage(for: state))
            #expect(stateImage.size == NSSize(width: 24, height: 16))
            #expect(stateImage.tiffRepresentation == fullChargeData)
        }
    }

    @Test(arguments: [false, true])
    func appFullChargeFinishesBeforeSystemControlIsDeferred(_ calibration: Bool) throws {
        var configuration = ChargeProtectionConfiguration(enabled: true, fixedLimit: .eighty, temporaryFullCharge: true)
        let initialRevision = configuration.revision
        var session = TemporaryFullChargeSession()
        let battery = ChargeBatteryReading(percentage: calibration ? 99 : 100,
                                           fullyCharged: calibration, adapterConnected: true)
        let ending = session.endReason(configuration: configuration, battery: battery,
                                       systemAdapterConnected: true, usingBatteryPower: false,
                                       completesBeforeSystemDeferral: true)
        #expect(ending == .completed)
        configuration.endTemporaryFullCharge()
        #expect(!configuration.temporaryFullCharge)
        #expect(configuration.enabled && configuration.fixedLimit == .eighty)
        #expect(configuration.revision != initialRevision)

        var overrideTracker = SystemChargeOverrideTracker()
        var calibrationTracker = SystemCalibrationTracker()
        let systemOverride = overrideTracker.observe(temporarilyDisabled: !calibration)
        let systemCalibration = calibrationTracker.observe(limitSuspended: calibration)
        #expect(systemOverride?.defersChargeControl == true || systemCalibration?.defersChargeControl == true)

        let macOS = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let helper = try String(contentsOf: macOS.appendingPathComponent("Sources/DriveBatteryChargeHelper/main.swift"),
                                encoding: .utf8)
        let plan = try #require(helper.range(of: "let endedTemporaryCharge = temporaryFullChargeSession.endReason"))
        let save = try #require(helper.range(of: "guard writeConfiguration(configuration", range: plan.upperBound..<helper.endIndex))
        let deferControl = try #require(helper.range(of: "if deferToSystemIfNeeded(configuration:", range: plan.upperBound..<helper.endIndex))
        #expect(save.upperBound < deferControl.lowerBound)
        #expect(helper[plan.upperBound..<deferControl.lowerBound].contains("configuration.endTemporaryFullCharge()"))
        #expect(!helper[plan.upperBound..<deferControl.lowerBound].contains("actuator.allowCharging"))
    }

    @Test(arguments: [false, nil] as [Bool?])
    func refreshHistoryAndExportKeepSystemPowerReading(_ connected: Bool?) async throws {
        let fixture = try ChargeStatusFixture()
        defer { fixture.cleanUp() }
        let scanner = SyntheticHardware(connected: connected)
        let model = fixture.model(scanner: scanner)
        defer { model.stopLiveHardwareMonitoring(); model.stopChargeProtectionMonitoring() }

        #expect(model.chargeProtection.status?.adapterConnected == true)
        model.refresh()
        try await waitUntil { !model.isScanning && model.currentSnapshot != nil }
        #expect(model.currentSnapshot?.batteries.first?.externalConnected == connected)
        let history = HistoryStore(directory: model.historyDirectory)
        let record = try #require(try history.load().first)
        #expect(record.source == .refresh)
        #expect(record.snapshot.batteries.first?.externalConnected == connected)

        model.historySaveMode = .export
        let reportURL = fixture.directory.appendingPathComponent("report.txt")
        model.exportCurrentReport(to: reportURL)
        let report = try String(contentsOf: reportURL, encoding: .utf8)
        let label = L10n.text("connected", .english)
        let value = L10n.text(connected == nil ? "unavailable" : "no", .english)
        #expect(report.split(separator: "\n").contains("\(label): \(value)"))
        let exported = try #require(try history.load().first { $0.source == .export })
        #expect(exported.snapshot.batteries.first?.externalConnected == connected)
    }

    @Test
    func livePollingDoesNotReplaceSystemPowerReading() async throws {
        let fixture = try ChargeStatusFixture()
        defer { fixture.cleanUp() }
        let model = fixture.model(scanner: SyntheticHardware(connected: true))
        defer { model.stopLiveHardwareMonitoring(); model.stopChargeProtectionMonitoring() }
        model.refresh()
        try await waitUntil { !model.isScanning && model.currentSnapshot != nil }
        model.startLiveHardwareMonitoring()
        try await waitUntil { model.currentSnapshot?.batteries.first?.currentCapacityPercent == 82 }
        #expect(model.currentSnapshot?.batteries.first?.externalConnected == false)
        #expect(model.history.count == 1)
        #expect(model.history.first?.snapshot.batteries.first?.externalConnected == true)
    }

    @Test(arguments: [0.001, 0, -43, -59, -59.999, -60, -61, -3600] as [TimeInterval])
    func statusAgeBoundaries(_ offset: TimeInterval) {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let config = ChargeProtectionConfiguration(enabled: true, fixedLimit: .eighty, updatedAt: now)
        var status = sampleChargeStatus(at: now.addingTimeInterval(offset))
        status.configurationUpdatedAt = now
        let expected = offset <= 0 && offset > -60
        #expect(shouldPresentChargeLimitStatusItem(configuration: config, status: status, now: now) == expected)
        #expect(helperReportsConnectedAdapter(configuration: config, status: status, now: now) == expected)
        status.controlMethod = .powerUIOptimized80
        status.configurationUpdatedAt = now
        status.systemChargeOverride = .chargingToFull
        status.systemCalibration = .calibrating
        #expect((resolvedSystemChargeOverride(configuration: config, status: status, now: now) != nil) == expected)
        #expect((resolvedSystemCalibration(configuration: config, status: status, now: now) != nil) == expected)
    }

    @Test
    func oldOrFutureStatusCannotKeepAnErrorOrReplayFullCharge() throws {
        let fixture = try ChargeStatusFixture()
        defer { fixture.cleanUp() }
        let manager = fixture.manager()
        let now = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970))
        var stale = sampleChargeStatus(at: now.addingTimeInterval(-60))
        stale.configurationUpdatedAt = now.addingTimeInterval(-30)
        stale.temporaryFullCharge = true
        stale.lastError = "Synthetic stale error"
        try fixture.write(stale)
        manager.reloadStatus(now: now)
        #expect(manager.status == nil)
        #expect(!manager.configuration.temporaryFullCharge)

        try fixture.write(sampleChargeStatus(at: now.addingTimeInterval(1)))
        manager.reloadStatus(now: now)
        #expect(manager.status == nil)

        #expect(manager.showsHelperStatusUnconfirmed)
        #expect(!manager.shouldShowLimitReachedStatusItem)
        #expect(!manager.hasHelperAdapterObservation)

        var current = sampleChargeStatus(at: now)
        current.configurationUpdatedAt = now
        current.configurationRevision = manager.configuration.revision
        try fixture.write(current)
        manager.reloadStatus(now: now)
        #expect(manager.status?.timestamp == now)
        #expect(!manager.showsHelperStatusUnconfirmed)
        // The same on-disk report must stop counting when the window expires.
        manager.reloadStatus(now: now.addingTimeInterval(60))
        #expect(manager.showsHelperStatusUnconfirmed)

        try Data("broken".utf8).write(to: fixture.statusURL)
        manager.reloadStatus(now: now)
        #expect(manager.status == nil)
        #expect(manager.showsHelperStatusUnconfirmed)
        try FileManager.default.removeItem(at: fixture.statusURL)
        manager.reloadStatus(now: now)
        #expect(manager.showsHelperStatusUnconfirmed)

        // This changes only the isolated configuration file.
        manager.disable()
        #expect(!manager.configuration.enabled)
        #expect(!manager.showsHelperStatusUnconfirmed)
    }

    @Test
    func fullChargeRequestAndFullBatteryRemainQuietUntilPolicyReturns() throws {
        let fixture = try ChargeStatusFixture()
        defer { fixture.cleanUp() }
        let manager = fixture.manager()
        let agent = ChargeLimitAgentModel(configurationDirectory: fixture.directory, statusURL: fixture.statusURL,
                                          operatingSystemVersion: .init(majorVersion: 15, minorVersion: 8, patchVersion: 1))
        let now = Date()
        var report = sampleChargeStatus(at: now)
        report.configurationUpdatedAt = agent.configuration.updatedAt
        report.configurationRevision = agent.configuration.revision
        report.controlMethod = .powerUIOptimized80
        report.batteryPercentage = 80
        report.systemCalibration = .inactive
        report.systemChargeOverride = .inactive
        report.powerUIPolicyConfirmed = true
        try fixture.write(report)
        agent.reload()
        #expect(agent.shouldShowStatusItem)
        #expect(agent.presentationState == .limitReached)
        agent.toggleTemporaryFullCharge()
        #expect(agent.presentationState == .temporaryFullChargeRequested)
        #expect(agent.shouldDismissPopoverForTemporaryFullCharge)
        #expect(!agent.shouldShowStatusItem)
        #expect(ChargeLimitAgentStatusItemController.statusItemImage(for: agent.presentationState) == nil)
        #expect(ChargeLimitAgentStatusItemController.temporaryFullChargeFadeDelay +
                ChargeLimitAgentStatusItemController.fadeDuration < 2)
        manager.reloadStatus()
        #expect(!manager.showsHelperStatusUnconfirmed)

        report.configurationUpdatedAt = agent.configuration.updatedAt
        report.configurationRevision = agent.configuration.revision
        report.temporaryFullCharge = true
        report.holding = false
        try fixture.write(report)
        agent.reload()
        #expect(agent.presentationState == .temporaryFullCharge)
        #expect(!agent.shouldShowStatusItem)

        agent.toggleTemporaryFullCharge() // Simulate the helper saving completion.
        report.configurationUpdatedAt = agent.configuration.updatedAt
        report.configurationRevision = agent.configuration.revision
        report.temporaryFullCharge = false
        report.batteryPercentage = 100
        report.powerUIPolicyConfirmed = false
        try fixture.write(report)
        agent.reload()
        manager.reloadStatus()
        #expect(manager.isWaitingForBatteryBelowFull)
        #expect(!manager.showsHelperStatusUnconfirmed)
        #expect(!agent.shouldShowStatusItem)

        report.batteryPercentage = 99
        try fixture.write(report)
        agent.reload()
        manager.reloadStatus()
        #expect(!manager.isWaitingForBatteryBelowFull)
        #expect(!manager.showsHelperStatusUnconfirmed)
        #expect(!agent.shouldShowStatusItem)

        report.lastError = "Synthetic policy failure"
        try fixture.write(report)
        agent.reload()
        manager.reloadStatus()
        #expect(agent.shouldShowStatusItem)
        #expect(agent.presentationState == .attentionRequired)
        #expect(manager.currentHelperError == report.lastError)
    }

    @Test
    func identicalHelperPollsPublishOnlyChangedValues() throws {
        let fixture = try ChargeStatusFixture()
        defer { fixture.cleanUp() }
        let manager = fixture.manager()
        let now = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970))
        var report = sampleChargeStatus(at: now)
        report.configurationRevision = manager.configuration.revision
        try fixture.write(report)
        manager.reloadStatus(now: now)
        var emissions = 0
        let subscription = manager.objectWillChange.sink { emissions += 1 }
        defer { subscription.cancel() }
        for _ in 0..<1000 { manager.reloadStatus(now: now) }
        print("IDENTICAL_HELPER_POLLS=1000 MANAGER_PUBLICATIONS=\(emissions)")
        #expect(emissions == 0)
        #expect(manager.status?.timestamp == now)
        let beforeChange = emissions
        report.holding = false
        try fixture.write(report)
        manager.reloadStatus(now: now)
        #expect(emissions > beforeChange)
        #expect(manager.status?.holding == false)
        report.timestamp = now.addingTimeInterval(1)
        try fixture.write(report)
        manager.reloadStatus(now: now.addingTimeInterval(1))
        #expect(manager.status?.timestamp == report.timestamp)
        manager.reloadStatus(now: now.addingTimeInterval(60))
        #expect(manager.status != nil)
        manager.reloadStatus(now: now.addingTimeInterval(61))
        #expect(manager.status == nil)
    }

    @Test
    func agentExpiresAnUnchangedStatusFileAndRecovers() throws {
        let fixture = try ChargeStatusFixture()
        defer { fixture.cleanUp() }
        let now = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970))
        var current = sampleChargeStatus(at: now)
        current.configurationUpdatedAt = fixture.configurationDate
        try fixture.write(current)
        let agent = ChargeLimitAgentModel(configurationDirectory: fixture.directory, statusURL: fixture.statusURL,
                                          operatingSystemVersion: .init(majorVersion: 15, minorVersion: 7, patchVersion: 0))
        agent.reload(now: now)
        #expect(agent.shouldShowStatusItem)
        #expect(agent.status?.timestamp == now)

        for age: TimeInterval in [43, 59] {
            agent.reload(now: now.addingTimeInterval(age))
            #expect(agent.shouldShowStatusItem)
            #expect(agent.status?.timestamp == now)
        }
        agent.reload(now: now.addingTimeInterval(61))
        #expect(agent.status == nil)
        #expect(!agent.shouldShowStatusItem)
        #expect(agent.presentationState == .protectionUnconfirmed)
        #expect(agent.statusItemLabel == AgentL10n.text("unconfirmed", language: agent.language))
        #expect(ChargeLimitAgentPresentationState.resolve(
            configuration: agent.configuration, status: sampleChargeStatus(at: now),
            now: now.addingTimeInterval(60)
        ) == .protectionUnconfirmed)

        current.timestamp = now.addingTimeInterval(61)
        try fixture.write(current)
        agent.reload(now: now.addingTimeInterval(61))
        #expect(agent.status?.timestamp == now.addingTimeInterval(61))
        #expect(shouldPresentChargeLimitStatusItem(
            configuration: agent.configuration, status: agent.status, now: now.addingTimeInterval(61)
        ))
        #expect(ChargeLimitAgentPresentationState.resolve(
            configuration: agent.configuration, status: agent.status,
            now: now.addingTimeInterval(61)
        ) == .aboveLimit)
    }

    @Test
    func unknownPowerFieldsDoNotInheritAnOlderReading() async {
        let previous = await SyntheticHardware(connected: true).scan()
        var next = await SyntheticHardware(connected: nil).scan()
        next.batteries[0].isCharging = nil
        let merged = next.preservingUnavailableValues(from: previous)
        #expect(merged.batteries.first?.externalConnected == nil)
        #expect(merged.batteries.first?.isCharging == nil)

        next.warnings = ["Battery information: fixture read failure"]
        next.batteries = []
        let failed = next.preservingUnavailableValues(from: previous)
        #expect(failed.batteries.first?.name == previous.batteries.first?.name)
        #expect(failed.batteries.first?.externalConnected == nil)
        #expect(failed.batteries.first?.isCharging == nil)
    }

    @Test(arguments: AppLanguage.allCases.filter { $0 != .system })
    func chargeObservationAndUnconfirmedNoticeAreLocalized(_ language: AppLanguage) {
        for key in ["helperAdapterObservation", "helperStatusUnconfirmed"] {
            #expect(L10n.interface12Tables[language]?[key]?.isEmpty == false)
        }
    }

    @Test
    func removedOverviewNotesStayRemoved() throws {
        let macOS = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let views = try String(contentsOf: macOS.appendingPathComponent("Sources/DriveBatteryHealthViewer/OverviewViews.swift"), encoding: .utf8)
        // The report renderer and drive working-time help retain their explanations.
        let start = try #require(views.range(of: "struct OverviewView"))
        let end = try #require(views.range(of: "\nstruct ", range: start.upperBound..<views.endIndex))
        let overview = views[start.lowerBound..<end.lowerBound]
        for key in ["overviewLimitations", "driveWorkingTimeExplanation", "batteryHealthExplanation"] {
            #expect(!overview.contains("\"\(key)\""))
        }
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(4)
        while !condition(), clock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition())
    }
}

private struct SyntheticHardware: HardwareScanning {
    let connected: Bool?

    func scan() async -> HealthSnapshot {
        let battery = BatteryInfo(name: "Fixture battery", currentCapacityPercent: 81,
                                  isCharging: false, externalConnected: connected,
                                  healthState: .good, notes: [])
        return HealthSnapshot(computerName: "Fixture Mac", drives: [], batteries: [battery])
    }

    func readLiveBatteryState() async -> BatteryLiveState? {
        BatteryLiveState(chargePercent: 82, isCharging: false, externalConnected: false, temperatureCelsius: nil)
    }

    func readLiveDriveTemperatures(driveIdentifiers: [String]) async -> [String: Double] { [:] }
}

private func sampleChargeStatus(at date: Date) -> ChargeProtectionStatus {
    ChargeProtectionStatus(helperVersion: "fixture", timestamp: date, installed: true, enabled: true,
                           fixedLimit: .eighty, temporaryFullCharge: false, configurationUpdatedAt: date, holding: true,
                           adapterConnected: true, batteryPercentage: 82, controlMethod: .chieFallback)
}

@MainActor
private struct ChargeStatusFixture {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DBHV-charge-tests-\(UUID())")
    let suite = "DBHV-charge-tests-\(UUID())"
    let defaults: UserDefaults
    let configurationDate = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970))
    var statusURL: URL { directory.appendingPathComponent("status.json") }

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suite))
        defaults.set("en", forKey: "language")
        defaults.set(directory.appendingPathComponent("history").path, forKey: "historyDirectory")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let config = ChargeProtectionConfiguration(enabled: true, fixedLimit: .eighty, updatedAt: configurationDate)
        try encoder.encode(config).write(to: directory.appendingPathComponent("configuration.json"))
        try write(sampleChargeStatus(at: Date()))
    }

    func manager() -> ChargeProtectionManager {
        ChargeProtectionManager(defaults: defaults, logger: QuietChargeTestLogger(), isAppleSilicon: true,
                                operatingSystemVersion: OperatingSystemVersion(majorVersion: 15, minorVersion: 7, patchVersion: 0),
                                configurationDirectory: directory, statusURL: statusURL)
    }

    func model(scanner: any HardwareScanning) -> AppModel {
        AppModel(defaults: defaults, scanner: scanner, diagnosticLogger: QuietChargeTestLogger(), chargeProtection: manager())
    }

    func write(_ status: ChargeProtectionStatus) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(status).write(to: statusURL, options: .atomic)
    }

    func cleanUp() {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: directory)
    }
}

private struct QuietChargeTestLogger: DiagnosticLogging {
    func log(_ severity: DiagnosticSeverity, category: String, event: String, message: String) {}
}
