import AppKit
import ChargeProtectionCore
import SwiftUI

struct RootView: View {
    @Environment(\.displaySize) private var displaySize
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack {
            destinationView
                .id(model.destination ?? .overview)
                .transition(.opacity)
        }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        .alert(model.t("appName"), isPresented: Binding(
            get: { model.alertMessage != nil },
            set: { if !$0 { model.alertMessage = nil } }
        )) {
            Button(model.t("done"), role: .cancel) { model.alertMessage = nil }
        } message: {
            Text(model.alertMessage ?? "")
        }
        .overlay(alignment: .bottom) {
            if let message = model.transientMessage {
                Text(message)
                    .interfaceFont(.callout, weight: .medium)
                    .interfacePadding(.horizontal, 14)
                    .interfacePadding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
                    .shadow(radius: 8, y: 3)
                    .interfacePadding(.bottom, 18)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.transientMessage)
        .background {
            // Only sheets depend on the window size as a view input. Pages
            // already receive width proposals from SwiftUI's layout pass.
            GeometryReader { geometry in
                Color.clear.sheet(item: $model.activeSheet) { sheet in
                    Group { switch sheet {
                    case .report:
                        if let snapshot = model.currentSnapshot { TextReportView(panelSize: panelSize(for: geometry.size, preferred: CGSize(width: 720, height: 560)), snapshot: snapshot).environmentObject(model) }
                    case .diagnosticExport: DiagnosticExportView().environmentObject(model)
                    case .changelog: ChangelogView(panelSize: panelSize(for: geometry.size, preferred: CGSize(width: 650, height: 560))).environmentObject(model)
                    case .about: AboutView(panelSize: panelSize(for: geometry.size, preferred: CGSize(width: 640, height: 620))).environmentObject(model)
                    } }
                    .background(SheetTerminationPolicy(preventsTermination: sheet == .diagnosticExport))
                }
            }
        }
        .interfaceFont(.body)
        .environment(\.displaySize, model.displaySize)
    }

    private func panelSize(for available: CGSize, preferred: CGSize) -> CGSize {
        CGSize(width: min(preferred.width, max(380, available.width - 32)),
               height: min(preferred.height, max(360, available.height - 44)))
    }

    @ViewBuilder
    private var destinationView: some View {
        switch model.destination ?? .overview {
        case .overview: OverviewView()
        case .history: HistoryView()
        case .settings: PreferencesView()
        case .about: AboutView()
        }
    }


}

/// AppKit owns the split layout; this view only renders sidebar rows.
struct SidebarView: View {
    @Environment(\.displaySize) private var displaySize
    @EnvironmentObject private var model: AppModel

    var body: some View {
        List(SidebarDestination.allCases, selection: $model.destination) { destination in
            Label(model.t(destination.rawValue), systemImage: destination.symbol)
                .tag(destination)
        }
        .listStyle(.sidebar)
    }
}

/// A compact, nonmodal in-app tip. It follows Apple's guidance to keep
/// optional onboarding contextual and dismissible, and never steals focus or
/// blocks the user's current work like a launch alert or sheet would.
private struct VersionUpdateTip: View {
    @Environment(\.displaySize) private var displaySize
    @EnvironmentObject private var model: AppModel
    var update: AvailableAppUpdate? = nil

    private var details: some View {
        VStack(alignment: .leading, spacing: 2 * displaySize.scale) {
            Text(L10n.format(update == nil ? "versionUpdatePromptTitle" : "availableUpdateTitle",
                             model.language, update?.version ?? model.displayedAppVersion))
                .interfaceFont(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(model.t(update == nil ? "versionUpdatePromptMessage" : "availableUpdateMessage"))
                .interfaceFont(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var action: some View {
        Button(model.t(update == nil ? "viewChangelog" : "viewAvailableUpdate")) {
            if update == nil { model.presentChangelogFromVersionUpdatePrompt() }
            else { model.checkForUpdates() }
        }
        .buttonStyle(.bordered)
        .disabled(update != nil && model.isCheckingForUpdates)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12 * displaySize.scale) {
            Image(systemName: "sparkles")
                .interfaceFont(.title3)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                HStack {
                    details.fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 12)
                    action.fixedSize()
                }
                VStack(alignment: .leading, spacing: 8 * displaySize.scale) {
                    details.fixedSize(horizontal: false, vertical: true)
                    action
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button {
                if update == nil { model.dismissVersionUpdatePrompt() }
                else { model.dismissAvailableAppUpdate() }
            } label: {
                Image(systemName: "xmark")
                    .frame(minWidth: 24, minHeight: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(model.t("dismissVersionUpdatePrompt"))
            .accessibilityLabel(model.t("dismissVersionUpdatePrompt"))
        }
        .interfacePadding(.horizontal, 14)
        .interfacePadding(.vertical, 11)
        .dbhvCardSurface(cornerRadius: 11)
    }
}

struct OverviewView: View {
    @Environment(\.displaySize) private var displaySize
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if model.isScanning && model.currentSnapshot == nil {
                VStack(spacing: 14 * displaySize.scale) {
                    ProgressView().controlSize(.large)
                    Text(model.t("refreshing")).foregroundStyle(.secondary)
                }
                .transition(.opacity)
            } else if let snapshot = model.currentSnapshot {
                ScrollView {
                    // Measure the few overview sections together so crossing
                    // the visible edge cannot change the estimated scroll height.
                    VStack(alignment: .leading, spacing: 22 * displaySize.scale) {
                        if model.showsVersionUpdatePrompt {
                            VersionUpdateTip()
                                .environmentObject(model)
                                .transition(updatePromptTransition)
                        } else if let update = model.overviewAvailableAppUpdate {
                            VersionUpdateTip(update: update)
                        }

                        overviewHeader(snapshot)
                        hardwareSection(title: model.t("drives"), count: snapshot.drives.count, symbol: "internaldrive") {
                            if snapshot.drives.isEmpty {
                                EmptyCard(text: model.t("noDrives"), symbol: "externaldrive.badge.questionmark")
                            } else {
                                ForEach(snapshot.drives) { DriveCard(drive: $0) }
                            }
                        }
                        hardwareSection(title: model.t("batteries"), count: snapshot.batteries.count, symbol: "battery.75percent") {
                            if snapshot.batteries.isEmpty {
                                if snapshot.warnings.contains(where: { $0.hasPrefix("Battery information:") }) {
                                    EmptyCard(text: model.t("noBattery"), symbol: "battery.0percent")
                                } else {
                                    DesktopMacEmptyCard()
                                }
                            } else {
                                ForEach(snapshot.batteries) { BatteryCard(battery: $0) }
                            }
                        }
                        if !snapshot.warnings.isEmpty {
                            VStack(alignment: .leading, spacing: 8 * displaySize.scale) {
                                Label(model.t("systemNotes"), systemImage: "exclamationmark.triangle")
                                    .interfaceFont(.headline)
                                ForEach(snapshot.warnings, id: \.self) { Text($0).foregroundStyle(.secondary) }
                            }
                            .cardStyle()
                        }
                    }
                    .interfacePadding(28)
                    .frame(maxWidth: 1040 * displaySize.scale)
                    .frame(maxWidth: .infinity)
                    .animation(.easeOut(duration: 0.2), value: model.showsVersionUpdatePrompt)
                }
            } else {
                EmptyState(
                    title: model.t("noScan"),
                    detail: model.t("noScanDetail"),
                    symbol: "gauge.with.dots.needle.33percent",
                    buttonTitle: model.t("refresh"),
                    action: model.refresh
                )
                .transition(.opacity)
            }
        }
        .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.16), value: model.currentSnapshot != nil)
    }

    private var updatePromptTransition: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top))
    }

    private func overviewHeader(_ snapshot: HealthSnapshot) -> some View {
        HStack(alignment: .center, spacing: 16 * displaySize.scale) {
            Image(systemName: "checkmark.shield.fill")
                .interfaceFont(size: 32)
                .foregroundStyle(.green)
                .symbolRenderingMode(.hierarchical)
            VStack(alignment: .leading, spacing: 3 * displaySize.scale) {
                Text(snapshot.computerName).interfaceFont(.title2, weight: .semibold)
                Text(L10n.format("lastUpdated", model.language, snapshot.generatedAt.formattedReportDate()))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    @ViewBuilder
    private func hardwareSection<Content: View>(title: String, count: Int, symbol: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12 * displaySize.scale) {
            HStack {
                Label(title, systemImage: symbol).interfaceFont(.title3, weight: .semibold)
                Text("\(count)")
                    .interfaceFont(.caption, weight: .semibold)
                    .foregroundStyle(.secondary)
                    .interfacePadding(.horizontal, 7).interfacePadding(.vertical, 3)
                    .background(.quaternary, in: Capsule())
            }
            content()
        }
    }
}

struct DriveCard: View {
    @Environment(\.displaySize) private var displaySize
    @EnvironmentObject private var model: AppModel
    let drive: DriveInfo

    var body: some View {
        OverviewCardLayout(scale: displaySize.scale) {
            gauge
            header
            VStack(alignment: .leading, spacing: 14 * displaySize.scale) {
                Divider()
                DetailGrid(items: driveDetails)
            }
        }
        .cardStyle()
    }

    private var gauge: some View {
        HealthGauge(percent: drive.lifeRemainingPercent, state: drive.healthState, title: model.t("health"))
    }
    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            identity.layoutPriority(1)
            Spacer(minLength: 0)
            HealthBadge(state: drive.healthState).fixedSize()
        }
    }

    private var identity: some View {
        VStack(alignment: .leading, spacing: 3 * displaySize.scale) {
            Text(drive.model).interfaceFont(.headline).fixedSize(horizontal: false, vertical: true)
            Text(drive.deviceIdentifier).interfaceFont(.caption, design: .monospaced).foregroundStyle(.secondary)
        }
    }

    private var driveDetails: [DetailItem] {
        [
            DetailItem(model.t("capacity"), drive.capacityBytes > 0 ? drive.capacityBytes.formattedStorage : nil),
            DetailItem(model.t("protocol"), drive.protocolName),
            DetailItem(model.t("serialNumber"), serial(drive.serialNumber)),
            DetailItem(model.t("temperature"), drive.temperatureCelsius.map { String(format: "%.1f °C", $0) }),
            DetailItem(model.t("firmware"), drive.firmware),
            DetailItem(model.t("smartStatus"), drive.smartStatus),
            DetailItem(
                model.t("powerOnHours"),
                drive.powerOnHours.map { L10n.format("hours", model.language, $0) },
                helpText: drive.isInternal == true && drive.isSolidState == true ? model.t("driveWorkingTimeDetail") : nil
            ),
            DetailItem(model.t("powerCycles"), drive.powerCycles.map(String.init)),
            DetailItem(model.t("totalRead"), drive.bytesRead.map { $0.formattedStorage }),
            DetailItem(model.t("totalWritten"), drive.bytesWritten.map { $0.formattedStorage }),
            DetailItem(model.t("unsafeShutdowns"), drive.unsafeShutdowns.map(String.init)),
            DetailItem(model.t("errorLogEntries"), drive.errorLogEntries.map(String.init))
        ]
    }

    private func serial(_ value: String?) -> String? {
        guard let value else { return nil }
        return model.hideSerials ? "••••••••" : value
    }
}

struct BatteryPowerNotice: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var manager: ChargeProtectionManager
    let battery: BatteryInfo

    var body: some View {
        if manager.unownedPowerUIObservation == .pausedAtLimit {
            if !manager.isSectionExpanded {
                Text(model.t(manager.systemPowerUIPausedLocalizationKey)).interfaceFont(.footnote).foregroundStyle(.secondary)
            }
        } else if let reason = BatteryPowerNoticeReason.resolve(
            externalConnected: battery.externalConnected, isCharging: battery.isCharging,
            batteryPercentage: battery.currentCapacityPercent,
            configuration: manager.configuration, status: manager.status
        ) {
            Text(reason == .aboveLimit
                 ? L10n.format(reason.localizationKey, model.language, manager.configuration.fixedLimit.rawValue)
                 : model.t(reason.localizationKey))
                .interfaceFont(.footnote).foregroundStyle(.secondary)
        }
    }
}

private struct BatteryAdapterObservation: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var manager: ChargeProtectionManager
    let systemConnection: Bool?

    var body: some View {
        if systemConnection != true && manager.hasHelperAdapterObservation {
            Text(model.t("helperAdapterObservation"))
                .interfaceFont(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct BatteryCard: View {
    @Environment(\.displaySize) private var displaySize
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let battery: BatteryInfo

    private var showsPowerNotice: Bool {
        battery.externalConnected == true && battery.isCharging == false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12 * displaySize.scale) {
            OverviewCardLayout(scale: displaySize.scale) {
                gauge
                header
                VStack(alignment: .leading, spacing: 14 * displaySize.scale) {
                    Divider()
                    details
                }
            }
            if showsPowerNotice {
                VStack(alignment: .leading, spacing: 12 * displaySize.scale) {
                    Divider()
                    BatteryPowerNotice(manager: model.chargeProtection, battery: battery)
                }
                .transition(powerNoticeTransition)
            }
        }
        .cardStyle()
        .animation(powerNoticeAnimation, value: showsPowerNotice)
    }

    private var gauge: some View {
        HealthGauge(percent: battery.healthPercent, state: battery.healthState, title: model.t("health"))
    }
    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            identity.layoutPriority(1)
            Spacer(minLength: 0)
            HealthBadge(state: battery.healthState).fixedSize()
        }
    }

    private var identity: some View {
        VStack(alignment: .leading, spacing: 3 * displaySize.scale) {
            Text(battery.name).interfaceFont(.headline).fixedSize(horizontal: false, vertical: true)
            if let current = battery.currentCapacityPercent {
                HStack(spacing: 5 * displaySize.scale) {
                    BatteryStatusIcon(percent: current, isCharging: battery.isCharging == true,
                                      externalConnected: battery.externalConnected == true)
                    Text(L10n.format("percent", model.language, Double(current))).interfaceFont(.caption)
                }
                .foregroundStyle(.secondary)
            }
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 14 * displaySize.scale) {
            DetailGrid(items: batteryDetails)
            BatteryAdapterObservation(manager: model.chargeProtection, systemConnection: battery.externalConnected)
            ChargeProtectionSection(manager: model.chargeProtection)
        }
    }

    private var batteryDetails: [DetailItem] {
        [
            DetailItem(model.t("manufacturer"), battery.manufacturer),
            DetailItem(model.t("chemistry"), localizedBatteryType),
            DetailItem(model.t("serialNumber"), model.hideSerials && battery.serialNumber != nil ? "••••••••" : battery.serialNumber),
            DetailItem(model.t("temperature"), battery.temperatureCelsius.map { String(format: "%.1f °C", $0) }),
            DetailItem(model.t("designCapacity"), battery.designCapacityMAh.map { formattedBatteryCapacity($0, voltageMillivolts: battery.designVoltageMillivolts ?? battery.voltageMillivolts, language: model.language) }),
            DetailItem(model.t("fullChargeCapacity"), battery.fullChargeCapacityMAh.map { formattedBatteryCapacity($0, voltageMillivolts: battery.designVoltageMillivolts ?? battery.voltageMillivolts, language: model.language) }),
            DetailItem(model.t("cycleCount"), battery.cycleCount.map(String.init)),
            DetailItem(model.t("batteryVoltage"), battery.voltageMillivolts.map { formattedBatteryVoltage($0, language: model.language) }),
            DetailItem(model.t("charging"), battery.isCharging.map { model.t($0 ? "yes" : "no") }),
            DetailItem(model.t("connected"), battery.externalConnected.map { model.t($0 ? "yes" : "no") })
        ]
    }

    private var localizedBatteryType: String? {
        guard let type = battery.chemistry else { return nil }
        return type == "InternalBattery" ? model.t("internalBattery") : type
    }

    private var powerNoticeTransition: AnyTransition {
        reduceMotion
            ? .opacity
            : .opacity.combined(with: .move(edge: .top))
    }

    private var powerNoticeAnimation: Animation {
        reduceMotion
            ? .easeOut(duration: 0.15)
            : .spring(response: 0.34, dampingFraction: 0.88)
    }

}
