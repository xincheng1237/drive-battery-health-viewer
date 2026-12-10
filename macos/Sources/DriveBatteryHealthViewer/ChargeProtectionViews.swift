import ChargeProtectionCore
import SwiftUI

struct ChargeLimitPicker: View {
    @Environment(\.displaySize) private var displaySize
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var manager: ChargeProtectionManager
    var onSelect: ((Int) -> Bool)?
    @State private var draggingValue: Double?
    @State private var presentedIndex: Double?

    private let percentages = [80, 85, 90, 95, 100]

    init(
        manager: ChargeProtectionManager,
        onSelect: ((Int) -> Bool)? = nil
    ) {
        self.manager = manager
        self.onSelect = onSelect
    }

    var body: some View {
        standardPicker
        .onAppear {
            if presentedIndex == nil { presentedIndex = Double(selectedIndex) }
        }
        .onChange(of: manager.displayedLimitPercentage) { _ in
            guard draggingValue == nil else { return }
            let target = Double(selectedIndex)
            guard presentedIndex != target else { return }
            if presentedIndex == nil {
                presentedIndex = target
            } else {
                withAnimation(selectionAnimation) { presentedIndex = target }
            }
        }
    }

    private var standardPicker: some View {
        VStack(spacing: 6 * displaySize.scale) {
            chargeLimitTrack

            HStack(spacing: 0 * displaySize.scale) {
                ForEach(Array(percentages.enumerated()), id: \.offset) { index, percentage in
                    Button { select(index: index) } label: {
                        optionLabel(percentage)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!manager.isLimitSelectable(percentage))
                    .help("\(percentage)%")
                    .accessibilityLabel("\(model.t("fixedChargeLimit")) \(percentage)%")
                    .opacity(manager.isLimitSelectable(percentage) ? 1 : 0.38)
                    .frame(maxWidth: .infinity, minHeight: 34)
                }
            }
            .frame(height: 38)
        }
    }

    private func optionLabel(_ percentage: Int) -> some View {
        VStack(spacing: 2 * displaySize.scale) {
            ChargeLimitBatteryIcon(percent: percentage)
            Text("\(percentage)%")
                .interfaceFont(.caption2, digits: true)
        }
        .foregroundStyle(isSelected(percentage) ? Color.accentColor : Color.secondary)
        .fontWeight(isSelected(percentage) ? .semibold : .regular)
        .frame(maxWidth: .infinity, minHeight: 34)
    }

    private var selectedIndex: Int {
        percentages.firstIndex(of: manager.displayedLimitPercentage) ?? percentages.count - 1
    }

    private var displayedValue: Double {
        draggingValue ?? presentedIndex ?? Double(selectedIndex)
    }

    private var displayedIndex: Int {
        min(percentages.count - 1, max(0, Int(displayedValue.rounded())))
    }

    private var chargeLimitTrack: some View {
        GeometryReader { geometry in
            let trackInset = trackInset(for: geometry.size.width)
            let trackWidth = max(0, geometry.size.width - (trackInset * 2))
            let thumbX = trackInset + trackWidth * CGFloat(displayedValue) /
                CGFloat(percentages.count - 1)

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color(nsColor: .separatorColor))
                    .frame(height: 4)
                    .padding(.horizontal, trackInset)

                Capsule(style: .continuous)
                    .fill(Color.accentColor.opacity(0.72))
                    .frame(width: max(0, thumbX - trackInset), height: 4)
                    .offset(x: trackInset)

                ForEach(percentages.indices, id: \.self) { index in
                    let isSelectable = manager.isLimitSelectable(percentages[index])
                    Circle()
                        .fill(
                            isSelectable && index <= displayedIndex
                                ? Color.accentColor
                                : Color(nsColor: .separatorColor)
                        )
                        .frame(width: 5, height: 5)
                        .opacity(isSelectable ? 1 : 0.38)
                        .position(x: labelPosition(for: index, width: geometry.size.width), y: 11)
                }

                Circle()
                    .fill(.background)
                    .frame(width: 16, height: 16)
                    .overlay(Circle().stroke(Color(nsColor: .separatorColor), lineWidth: 0.75))
                    .shadow(color: .black.opacity(0.14), radius: 1.5, y: 0.5)
                    .position(x: thumbX, y: 11)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { gesture in
                        let clampedX = min(
                            geometry.size.width - trackInset,
                            max(trackInset, gesture.location.x)
                        )
                        let continuousValue = Double(
                            (clampedX - trackInset) / max(1, trackWidth)
                        ) * Double(percentages.count - 1)
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) { draggingValue = continuousValue }
                    }
                    .onEnded { gesture in
                        let clampedX = min(
                            geometry.size.width - trackInset,
                            max(trackInset, gesture.location.x)
                        )
                        let value = Double(
                            (clampedX - trackInset) / max(1, trackWidth)
                        ) * Double(percentages.count - 1)
                        settle(on: Int(value.rounded()))
                    }
            )
        }
        .frame(height: 22)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.t("fixedChargeLimit"))
        .accessibilityValue("\(percentages[displayedIndex])%")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: settle(on: nextSelectableIndex(after: displayedIndex))
            case .decrement: settle(on: previousSelectableIndex(before: displayedIndex))
            @unknown default: break
            }
        }
    }

    private func select(index: Int) {
        settle(on: index)
    }

    private func settle(on index: Int) {
        guard percentages.indices.contains(index),
              manager.isLimitSelectable(percentages[index]) else {
            withAnimation(selectionAnimation) {
                draggingValue = nil
                presentedIndex = Double(selectedIndex)
            }
            return
        }
        let accepted = commit(index: index)
        withAnimation(selectionAnimation) {
            draggingValue = nil
            presentedIndex = accepted ? Double(index) : Double(selectedIndex)
        }
    }

    private func commit(index: Int) -> Bool {
        guard percentages.indices.contains(index) else { return false }
        let percentage = percentages[index]
        if let onSelect { return onSelect(percentage) }
        manager.selectDisplayedLimit(percentage)
        return true
    }

    private func nextSelectableIndex(after index: Int) -> Int {
        percentages.indices.first {
            $0 > index && manager.isLimitSelectable(percentages[$0])
        } ?? index
    }

    private func previousSelectableIndex(before index: Int) -> Int {
        percentages.indices.reversed().first {
            $0 < index && manager.isLimitSelectable(percentages[$0])
        } ?? index
    }

    private func isSelected(_ percentage: Int) -> Bool {
        percentages[displayedIndex] == percentage
    }

    private func labelPosition(for index: Int, width: CGFloat) -> CGFloat {
        guard !percentages.isEmpty else { return width / 2 }
        return width * (CGFloat(index) + 0.5) / CGFloat(percentages.count)
    }

    private func trackInset(for width: CGFloat) -> CGFloat {
        guard !percentages.isEmpty else { return 0 }
        return width / (CGFloat(percentages.count) * 2)
    }

    private var selectionAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.28, dampingFraction: 0.86)
    }
}

private struct ChargeLimitBatteryIcon: View {
    @Environment(\.displaySize) private var displaySize
    let percent: Int

    var body: some View {
        BatteryStatusIcon(percent: percent, isCharging: false, externalConnected: false)
    }
}

private enum PendingChargeAuthorizationAction {
    case enable
    case selectLimit(Int)
}

struct ChargeProtectionSection: View {
    @Environment(\.displaySize) private var displaySize
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var manager: ChargeProtectionManager
    @State private var pendingAuthorizationAction: PendingChargeAuthorizationAction?

    var body: some View {
        VStack(alignment: .leading, spacing: 12 * displaySize.scale) {
            Divider()
            Label(model.t("chargeProtection"), systemImage: "battery.100percent.bolt")
                .interfaceFont(.subheadline, weight: .semibold)
            if manager.isSectionExpanded {
                Group {
                    switch manager.availability {
                    case .unsupportedHardware:
                        intelManagedContent
                    case .systemPreferred:
                        systemPreferredContent
                    case .softwareAvailable, .softwareManaged:
                        eligibleControls
                    }
                }
                .transition(disclosureTransition)
            }

            Button {
                withAnimation(disclosureAnimation) {
                    manager.toggleSectionExpanded()
                }
            } label: {
                Image(systemName: manager.isSectionExpanded ? "chevron.up" : "chevron.down")
                    .interfaceFont(.caption, weight: .semibold)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 14)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(model.t(manager.isSectionExpanded ? "collapseChargeProtection" : "expandChargeProtection"))
            .accessibilityLabel(model.t(manager.isSectionExpanded ? "collapseChargeProtection" : "expandChargeProtection"))
        }
        .animation(disclosureAnimation, value: manager.isSectionExpanded)
        .alert(
            model.t("chargeMigrationTitle"),
            isPresented: Binding(
                get: { manager.showsUpgradeMigrationPrompt },
                set: { _ in }
            )
        ) {
            Button(model.t("switchToSystemCharging")) {
                manager.switchToSystemPreferred()
            }
            Button(model.t("continueSoftwareCharging")) {
                manager.continueSoftwareAfterUpgrade()
            }
        } message: {
            Text(model.t("chargeMigrationMessage"))
        }
        .alert(
            model.t("chargeHelperAuthorizationTitle"),
            isPresented: Binding(
                get: { pendingAuthorizationAction != nil },
                set: { if !$0 { pendingAuthorizationAction = nil } }
            )
        ) {
            Button(model.t("continueAuthorization")) {
                performPendingAuthorizationAction()
            }
            Button(model.t("cancel"), role: .cancel) {
                pendingAuthorizationAction = nil
            }
        } message: {
            Text(model.t("chargeHelperInstallAuthorizationMessage"))
        }
    }

    private var intelManagedContent: some View {
        VStack(alignment: .leading, spacing: 10 * displaySize.scale) {
            Label(model.t("intelChargingManagedTitle"), systemImage: "info.circle")
                .interfaceFont(.subheadline, weight: .medium)
            Text(model.t("intelChargingManagedDetail"))
                .interfaceFont(.footnote)
                .foregroundStyle(.secondary)
            Button(model.t("intelOpenBatterySettings")) { manager.openSystemBatterySettings() }
        }
    }

    @ViewBuilder
    private var systemPreferredContent: some View {
        if manager.isPreparingSoftwareMode {
            VStack(alignment: .leading, spacing: 11 * displaySize.scale) {
                Text(model.t("softwareChargingPreparationTitle"))
                    .interfaceFont(.subheadline, weight: .semibold)
                Text(model.t("softwareChargingPreparationIntro"))
                    .interfaceFont(.footnote)
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 5 * displaySize.scale) {
                    Text(model.t("softwareChargingPreparationStep1"))
                    Text(model.t("softwareChargingPreparationStep2"))
                }
                .interfaceFont(.footnote)
                Text(model.t("softwareChargingPreparationReason"))
                    .interfaceFont(.caption)
                    .foregroundStyle(.secondary)
                Button(model.t("openBatterySettings")) { manager.openSystemBatterySettings() }
                    .buttonStyle(.borderedProminent)
                Toggle(
                    model.t("softwareChargingPreparationConfirmed"),
                    isOn: $manager.hasConfirmedSystemPreparation
                )
                HStack {
                    Button(model.t("cancel"), role: .cancel) { manager.cancelSoftwareModePreparation() }
                    Button(model.t("continueSoftwareCharging")) { manager.completeSoftwareModePreparation() }
                        .disabled(!manager.hasConfirmedSystemPreparation)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 10 * displaySize.scale) {
                Text(model.t("nativeChargingAvailableTitle"))
                    .interfaceFont(.subheadline, weight: .semibold)
                Text(model.t("nativeChargingAvailableDetail"))
                    .interfaceFont(.footnote)
                    .foregroundStyle(.secondary)
                Button(model.t("openBatterySettings")) { manager.openSystemBatterySettings() }
                    .buttonStyle(.borderedProminent)
                Divider()
                Text(model.t("preferSoftwareChargingQuestion"))
                    .interfaceFont(.caption)
                    .foregroundStyle(.secondary)
                Button(model.t("useSoftwareCharging")) { manager.beginSoftwareModePreparation() }
                    .buttonStyle(.link)
            }
        }
    }

    @ViewBuilder
    private var eligibleControls: some View {
        VStack(alignment: .leading, spacing: 11 * displaySize.scale) {
            HStack(spacing: 12 * displaySize.scale) {
                Text(model.t("chargeProtectionEnabled"))
                    .interfaceFont(.body)
                Toggle("", isOn: Binding(
                    get: { manager.configuration.enabled },
                    set: { requestEnabledState($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(.green)
                .disabled(manager.isBusy)
                if manager.isBusy { ProgressView().controlSize(.small) }
                Spacer(minLength: 0)
            }

            VStack(alignment: .leading, spacing: 7 * displaySize.scale) {
                Text(model.t("fixedChargeLimit"))
                    .interfaceFont(.caption)
                    .foregroundStyle(.secondary)
                if manager.isPowerUIEightyOnly {
                    Label {
                        Text(model.t("macOS158ChargeLimitNotice"))
                            .lineLimit(nil)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "lock.shield.fill")
                    }
                    .interfaceFont(.footnote)
                    .foregroundStyle(.orange)
                    .layoutPriority(1)
                }
                ChargeLimitPicker(manager: manager, onSelect: requestLimitSelection)
                    .disabled(manager.isBusy)
            }

            if manager.configuration.enabled && manager.configuration.fixedLimit != .oneHundred {
                HStack {
                    if manager.configuration.temporaryFullCharge {
                        Button(model.t("cancelFullCharge"), role: .cancel) {
                            manager.cancelTemporaryFullCharge()
                        }
                        .disabled(manager.systemChargingPaused)
                    } else {
                        Button(model.t("chargeToFullOnce")) {
                            manager.beginTemporaryFullCharge()
                        }
                        .disabled(manager.systemChargingPaused || manager.unownedPowerUIObservation != nil)
                    }
                    Spacer()
                }
                if manager.systemChargingPaused {
                    SystemChargingPauseNotice(
                        calibration: manager.systemCalibrationState,
                        override: manager.systemChargeOverrideState,
                        limit: manager.configuration.fixedLimit.rawValue,
                        language: model.language
                    )
                } else if let observation = manager.unownedPowerUIObservation {
                    Label(model.t(observation == .pausedAtLimit ? manager.systemPowerUIPausedLocalizationKey : "systemPowerUIWaiting"),
                          systemImage: observation == .pausedAtLimit ? "checkmark.circle.fill" : "hourglass")
                        .interfaceFont(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if manager.isTemporaryFullChargeConfirmed {
                    Label(model.t("temporaryFullInProgress"), systemImage: "battery.100percent.bolt")
                        .interfaceFont(.footnote)
                        .foregroundStyle(.secondary)
                }
            } else if !manager.isInstalled {
                Text(model.t("chargeProtectionInstallNote"))
                    .interfaceFont(.footnote)
                    .foregroundStyle(.secondary)
            }
            if manager.isWaitingForBatteryBelowFull {
                Text(model.t("powerUIWaitingBelowFull"))
                    .interfaceFont(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if manager.showsHelperStatusUnconfirmed {
                Text(model.t("helperStatusUnconfirmed"))
                    .interfaceFont(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if manager.availability == .softwareManaged {
                Text(model.t("softwareManagedReminder"))
                    .interfaceFont(.caption)
                    .foregroundStyle(.secondary)
                Button(model.t("switchToSystemCharging")) {
                    manager.switchToSystemPreferred()
                }
                .buttonStyle(.link)
            }
            if manager.hasInstalledComponents && !manager.configuration.enabled {
                ChargeHelperUninstallButton(manager: manager)
            }
            if manager.status?.controlMethod == .unavailable {
                Label(model.t("chargeHelperUnavailable"), systemImage: "exclamationmark.triangle")
                    .interfaceFont(.footnote)
                    .foregroundStyle(.orange)
            }
            if let error = manager.errorMessage ?? manager.currentHelperError, !error.isEmpty {
                Label(model.t("chargeOperationFailed"), systemImage: "exclamationmark.triangle")
                    .interfaceFont(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }

    private var disclosureTransition: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top))
    }

    private var disclosureAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.34, dampingFraction: 0.88)
    }

    private func requestEnabledState(_ enabled: Bool) {
        guard enabled, manager.requiresAdministratorAuthorizationToEnable else {
            manager.setEnabled(enabled)
            return
        }
        pendingAuthorizationAction = .enable
    }

    private func requestLimitSelection(_ percentage: Int) -> Bool {
        guard manager.requiresAdministratorAuthorizationToSelectLimit(percentage) else {
            manager.selectDisplayedLimit(percentage)
            return true
        }
        pendingAuthorizationAction = .selectLimit(percentage)
        return false
    }

    private func performPendingAuthorizationAction() {
        let action = pendingAuthorizationAction
        pendingAuthorizationAction = nil
        switch action {
        case .enable:
            manager.enable()
        case .selectLimit(let percentage):
            manager.selectDisplayedLimit(percentage)
        case nil:
            break
        }
    }
}

struct ChargeHelperUninstallButton: View {
    @Environment(\.displaySize) private var displaySize
    @EnvironmentObject private var model: AppModel
    @ObservedObject var manager: ChargeProtectionManager
    @State private var showsConfirmation = false

    var body: some View {
        Button(model.t("uninstallChargeHelper"), role: .destructive) {
            showsConfirmation = true
        }
        .disabled(manager.isBusy || !manager.hasInstalledComponents)
        .help(model.t("uninstallChargeHelperDetail"))
        .accessibilityHint(model.t("uninstallChargeHelperDetail"))
        .confirmationDialog(
            model.t("uninstallChargeHelperConfirm"),
            isPresented: $showsConfirmation
        ) {
            Button(model.t("uninstallChargeHelper"), role: .destructive) {
                manager.uninstall()
            }
            Button(model.t("cancel"), role: .cancel) { }
        } message: {
            Text(
                model.t("uninstallChargeHelperDetail") + "\n\n" +
                model.t("chargeHelperUninstallAuthorizationMessage")
            )
        }
    }
}
