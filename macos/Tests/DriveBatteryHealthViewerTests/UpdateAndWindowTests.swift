import AppKit
import CryptoKit
import Foundation
import Sparkle
import SwiftUI
import Testing
@testable import DriveBatteryHealthViewer

@Suite("Native window and signed updates")
struct UpdateAndWindowTests {
    private var package: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    @Test func updatePolicyRequiresSignedFeedAndArchiveAndExplicitUserAction() throws {
        let data = try Data(contentsOf: package.appendingPathComponent("Info.plist"))
        let info = try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        #expect(info["CFBundleShortVersionString"] as? String == applicationVersion)
        #expect(info["CFBundleVersion"] as? String == "77")
        #expect(info["SURequireSignedFeed"] as? Bool == true)
        #expect(info["SUVerifyUpdateBeforeExtraction"] as? Bool == true)
        #expect(info["SUSignedFeedFailureExpirationInterval"] as? Int == 0)
        #expect(info["SUEnableAutomaticChecks"] as? Bool == true)
        #expect(info["SUScheduledCheckInterval"] as? Int == 604800)
        #expect(info["SUAllowsAutomaticUpdates"] as? Bool == false)
        #expect(info["SUAutomaticallyUpdate"] as? Bool == false)
        #expect(info["SUEnableSystemProfiling"] as? Bool == false)
        let key = try #require(info["SUPublicEDKey"] as? String)
        #expect(Data(base64Encoded: key)?.count == 32)
        let url = try #require(URL(string: info["SUFeedURL"] as? String ?? ""))
        #expect(url.scheme == "https" && url.host == "raw.githubusercontent.com")
    }

    @Test func publishedFeedAuthenticatesItsExactBytesAndLocalizedNotes() throws {
        let data = try Data(contentsOf: package.appendingPathComponent("updates/appcast.xml"))
        let text = try #require(String(data: data, encoding: .utf8))
        let regex = try NSRegularExpression(pattern: "edSignature: ([A-Za-z0-9+/=]+)\\nlength: ([0-9]+)")
        let match = try #require(regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)))
        let sigRange = try #require(Range(match.range(at: 1), in: text))
        let lenRange = try #require(Range(match.range(at: 2), in: text))
        let signature = try #require(Data(base64Encoded: String(text[sigRange])))
        let length = try #require(Int(text[lenRange]))
        let info = try #require(PropertyListSerialization.propertyList(from: Data(contentsOf: package.appendingPathComponent("Info.plist")), format: nil) as? [String: Any])
        let keyString = try #require(info["SUPublicEDKey"] as? String)
        let key = try Curve25519.Signing.PublicKey(rawRepresentation: #require(Data(base64Encoded: keyString)))
        try #require(length > 0 && length < data.count)
        let signed = Data(data.prefix(length))
        let trailer = """
            <!-- sparkle-signatures:
            edSignature: \(signature.base64EncodedString())
            length: \(length)
            -->

            """
        #expect(data.suffix(from: length) == Data(trailer.utf8))
        try #require(key.isValidSignature(signature, for: signed))
        var tampered = signed
        tampered[0] ^= 1
        #expect(!key.isValidSignature(signature, for: tampered))

        // The published feed and the local Info.plist have independent version assertions.
        let releases = [
            (version: "1.3.1", build: "77", filename: "DriveBatteryHealthViewer_v1.3.1_macOS_Universal.zip",
             length: "6732381", signature: "foPxNFulxu0N9PO4/oAYcSPzazcunosbH3sb1P7+GDH6RpzCjM/WVpjQ2WcvTcl3fkqZa/SJcNxuudISBBA+Dw=="),
            (version: "1.3", build: "53", filename: "DriveBatteryHealthViewer_v1.3-build53_macOS_Universal.zip",
             length: "6578002", signature: "fLAyw8JsLVMZp3tA9eJa30ytN0zWg+1jwWyzKKj3lJgjIzfcmQqi8SEkshWPu+zpjOkNMCHv6kDC0WLGWJFXCw=="),
            (version: "1.2", build: "35", filename: "DriveBatteryHealthViewer_v1.2_build35_macOS_Universal.zip",
             length: "6281935", signature: "s59yoc1xqriUkT63vykjdreMZF1DFx3k3I9qSnNwY0ChBhtfMCSLxC5zQ0mkuCQ7PiCdboEXCQM3OCFsl8eyDA==")
        ]
        let expectedLanguages: Set<String> = ["en", "zh-Hans", "ru", "fr", "de", "ko", "ja"]
        let document = try XMLDocument(data: signed)
        let items = try document.nodes(forXPath: "/rss/channel/item")
        try #require(items.count == releases.count)

        for (item, release) in zip(items, releases) {
            let descriptions = try item.nodes(forXPath: "./description")
            let languages = descriptions.compactMap { ($0 as? XMLElement)?.attribute(forName: "xml:lang")?.stringValue }
            #expect(descriptions.count == expectedLanguages.count)
            #expect(languages.count == descriptions.count)
            #expect(Set(languages) == expectedLanguages)

            let builds = try item.nodes(forXPath: "./sparkle:version").compactMap(\.stringValue)
            let versions = try item.nodes(forXPath: "./sparkle:shortVersionString").compactMap(\.stringValue)
            #expect(builds == [release.build])
            #expect(versions == [release.version])

            let enclosures = try item.nodes(forXPath: "./enclosure")
            try #require(enclosures.count == 1)
            let enclosure = try #require(enclosures.first as? XMLElement)
            let releaseURL = "https://github.com/xincheng1237/drive-battery-health-viewer/releases/download/v\(release.version)"
            #expect(enclosure.attribute(forName: "url")?.stringValue == "\(releaseURL)/\(release.filename)")
            #expect(enclosure.attribute(forName: "length")?.stringValue == release.length)
            #expect(enclosure.attribute(forName: "sparkle:edSignature")?.stringValue == release.signature)
        }
    }

    @Test @MainActor func samePublicVersionUsesIncreasingBuildNumbers() {
        let comparator = SUStandardVersionComparator.default
        #expect(comparator.compareVersion("17", toVersion: "16") == .orderedDescending)
        #expect(comparator.compareVersion("17", toVersion: "17") == .orderedSame)
        #expect(comparator.compareVersion("17", toVersion: "18") == .orderedAscending)
    }

    @Test @MainActor
    func scheduledNoticeDoesNotNavigateAndDismissalSurvivesRestart() throws {
        let suite = "DBHV-updater-notice-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer { try? FileManager.default.removeItem(at: folder) }
        defaults.set(folder.appendingPathComponent("history").path, forKey: "historyDirectory")
        let logger = UpdateTestLogger()
        func model(_ version: String, _ build: String, _ updater: UpdateTestUpdater) -> AppModel {
            let manager = ChargeProtectionManager(defaults: defaults, logger: logger,
                                                  configurationDirectory: folder.appendingPathComponent("charge"),
                                                  statusURL: folder.appendingPathComponent("helper.json"))
            return AppModel(defaults: defaults, updater: updater, currentAppVersion: version,
                            currentAppBuild: build, diagnosticLogger: logger, chargeProtection: manager)
        }
        let old = model("1.2", "35", UpdateTestUpdater())
        old.stopChargeProtectionMonitoring()
        let mock = UpdateTestUpdater()
        let first = model("1.3", "39", mock)
        defer { first.stopChargeProtectionMonitoring() }
        first.destination = .history
        first.startAutomaticUpdateChecks()
        #expect(mock.starts == 1)
        #expect(first.showsVersionUpdatePrompt)
        let next = AvailableAppUpdate(version: "1.3.1", build: "40")
        mock.scheduledResult?(next)
        #expect(first.availableAppUpdate == next)
        #expect(first.overviewAvailableAppUpdate == nil)
        #expect(first.destination == .history && first.activeSheet == nil && first.alertMessage == nil)
        first.dismissVersionUpdatePrompt()
        #expect(first.overviewAvailableAppUpdate == next)
        first.dismissAvailableAppUpdate()
        mock.scheduledResult?(next)
        #expect(first.availableAppUpdate == nil)

        let afterRestart = UpdateTestUpdater()
        let second = model("1.3", "39", afterRestart)
        defer { second.stopChargeProtectionMonitoring() }
        second.startAutomaticUpdateChecks()
        afterRestart.scheduledResult?(next)
        #expect(second.overviewAvailableAppUpdate == nil)
        afterRestart.scheduledResult?(AvailableAppUpdate(version: "1.3", build: "39"))
        #expect(second.overviewAvailableAppUpdate == nil)
        let later = AvailableAppUpdate(version: "1.3.1", build: "41")
        afterRestart.scheduledResult?(later)
        #expect(second.overviewAvailableAppUpdate == later)
        second.checkForUpdates()
        #expect(afterRestart.manualChecks == 1)
        second.setAutomaticallyChecksForUpdates(false)
        #expect(!afterRestart.automaticallyChecks && second.availableAppUpdate == nil)
        afterRestart.scheduledResult?(later)
        #expect(second.availableAppUpdate == nil)
        second.checkForUpdates()
        #expect(afterRestart.manualChecks == 2)
    }

    @Test(arguments: [AppLanguage.english, .simplifiedChinese, .russian, .french, .german, .korean, .japanese])
    func automaticUpdateReminderKeysAreTranslated(_ language: AppLanguage) {
        let keys = ["automaticallyCheckForUpdates", "availableUpdateTitle", "availableUpdateMessage", "viewAvailableUpdate"]
        for key in keys {
            #expect(L10n.interface12Tables[language]?[key]?.isEmpty == false)
        }
        #expect(L10n.format("availableUpdateTitle", language, "1.2.1").contains("1.2.1"))
    }

    @Test(arguments: [AppLanguage.english, .simplifiedChinese, .russian, .french, .german, .korean, .japanese])
    func version12NotesUseApprovedSections(_ language: AppLanguage) throws {
        let release = try #require(ChangelogRelease.localized(for: language).first { $0.version == "1.2" })
        #expect(release.sections.map(\.kind) == [.feature, .improvement, .fix])
        #expect(release.sections.flatMap(\.items).count == 9)
        #expect(release.sections.first?.items.prefix(3) == [
            L10n.text("release12Design", language), L10n.text("release12Display", language), L10n.text("release112Calibration", language)
        ][...])
        #expect(L10n.text("release112Updater", language) != "release112Updater")
        #expect(release.sections.last?.items == [L10n.text("release112PauseFix", language), L10n.text("release12QuitFix", language)])

    }

    @Test(arguments: [AppLanguage.english, .simplifiedChinese, .russian, .french, .german, .korean, .japanese])
    func version13NotesGroupImprovementsPerformanceAndFixes(_ language: AppLanguage) throws {
        let releases = ChangelogRelease.localized(for: language)
        let version13 = try #require(releases.first { $0.version == "1.3" })
        #expect(!releases.contains { $0.version == "1.2.1" })
        #expect(version13.sections.map(\.kind) == [.performance, .improvement, .fix])
        #expect(version13.sections.map { $0.items.count } == [3, 3, 5])
        #expect(ChangelogItemKind.performance.title(for: language) != "changelogPerformance")
        #expect(NSImage(systemSymbolName: ChangelogItemKind.performance.symbol, accessibilityDescription: nil) != nil)
    }

    @Test(arguments: [AppLanguage.english, .simplifiedChinese, .russian, .french, .german, .korean, .japanese])
    func version131NotesGroupImprovementsAndFixes(_ language: AppLanguage) throws {
        let releases = ChangelogRelease.localized(for: language)
        let latest = try #require(releases.first)
        #expect(latest.version == "1.3.1")
        #expect(latest.sections.map(\.kind) == [.improvement, .fix])
        #expect(latest.sections.map { $0.items.count } == [3, 4])
        for section in latest.sections {
            #expect(!section.kind.title(for: language).isEmpty)
            for item in section.items {
                #expect(!item.isEmpty && !item.hasPrefix("release131"))
            }
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["DBHV_EXPORT_CHANGELOG"] != nil))
    func exportActualReleaseNotesForSignedAppcast() throws {
        let languages: [AppLanguage] = [.english, .simplifiedChinese, .russian, .french, .german, .korean, .japanese]
        let versions = ProcessInfo.processInfo.environment["DBHV_EXPORT_CHANGELOG_VERSIONS"]?
            .split(separator: ",").map(String.init) ?? [applicationVersion]
        let result = try versions.flatMap { version in
            try languages.map { language -> [String: Any] in
                let release = try #require(ChangelogRelease.localized(for: language).first { $0.version == version })
                return ["language": language.rawValue, "version": release.version,
                        "sections": release.sections.map { ["title": $0.kind.title(for: language), "items": $0.items] }]
            }
        }
        let output = try #require(ProcessInfo.processInfo.environment["DBHV_EXPORT_CHANGELOG"])
        try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: output))
    }
}

@MainActor
private final class UpdateTestUpdater: AutomaticallyCheckingForUpdates {
    var canCheckForUpdates = true
    var availabilityChanged: ((Bool) -> Void)?
    var scheduledResult: ((AvailableAppUpdate?) -> Void)?
    var automaticallyChecks = true
    var starts = 0
    var manualChecks = 0
    func start() throws { starts += 1 }
    func checkForUpdates() throws { manualChecks += 1 }
}

private struct UpdateTestLogger: DiagnosticLogging {
    func log(_ severity: DiagnosticSeverity, category: String, event: String, message: String) {}
}
