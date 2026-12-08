import AppKit
import ChargeProtectionCore
import SwiftUI

struct DiagnosticExportView: View {
    @Environment(\.displaySize) private var displaySize
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var start = Date().addingTimeInterval(-3_600)
    @State private var end = Date()
    @State private var validationMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18 * displaySize.scale) {
            Label(model.t("diagnosticExportTitle"), systemImage: "doc.text.magnifyingglass")
                .interfaceFont(.title2, weight: .semibold)
            HStack {
                quickButton("diagnosticLast15Minutes", interval: 900)
                quickButton("diagnosticLastHour", interval: 3_600)
                quickButton("diagnosticLast24Hours", interval: 86_400)
            }
            Grid(alignment: .leading, horizontalSpacing: 14 * displaySize.scale, verticalSpacing: 12 * displaySize.scale) {
                GridRow {
                    Text(model.t("diagnosticStartTime"))
                    DatePicker("", selection: $start, displayedComponents: [.date, .hourAndMinute])
                        .labelsHidden()
                        .datePickerStyle(.field)
                        .controlSize(.regular)
                        .frame(minHeight: 28, alignment: .center)
                }
                GridRow {
                    Text(model.t("diagnosticEndTime"))
                    DatePicker("", selection: $end, displayedComponents: [.date, .hourAndMinute])
                        .labelsHidden()
                        .datePickerStyle(.field)
                        .controlSize(.regular)
                        .frame(minHeight: 28, alignment: .center)
                }
            }
            Text(model.t("diagnosticPartialRange"))
                .interfaceFont(.footnote)
                .foregroundStyle(.secondary)
            if let validationMessage {
                Label(validationMessage, systemImage: "exclamationmark.triangle")
                    .interfaceFont(.footnote)
                    .foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button(model.t("cancel"), role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(model.t("diagnosticExport")) { chooseDestination() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .interfacePadding(24)
        .frame(width: 520)
    }

    private func quickButton(_ key: String, interval: TimeInterval) -> some View {
        Button(model.t(key)) {
            end = Date()
            start = end.addingTimeInterval(-interval)
            validationMessage = nil
        }
        .controlSize(.small)
    }

    private func chooseDestination() {
        let request = DiagnosticExportRequest(start: start, end: end)
        do {
            try request.validate()
        } catch DiagnosticExportValidationError.startAfterEnd {
            validationMessage = model.t("diagnosticInvalidRange")
            return
        } catch {
            validationMessage = model.t("diagnosticFutureEnd")
            return
        }
        validationMessage = nil
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        panel.nameFieldStringValue = "DriveBatteryHealthViewer_Diagnostic_\(formatter.string(from: Date())).log"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try model.exportDiagnostics(request: request, to: url)
                dismiss()
            } catch {
                validationMessage = model.t("diagnosticExportFailed")
            }
        }
    }
}

/// Related update commands have equal, full-sized targets, separate from app information.
struct SoftwareUpdateActions: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.displaySize) private var displaySize

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12 * displaySize.scale) {
                checkForUpdates
                changelog
            }
            VStack(spacing: 10 * displaySize.scale) {
                checkForUpdates
                changelog
            }
        }
        .buttonStyle(.bordered)
        .interfacePadding(.vertical, 4)
    }

    private var changelog: some View {
        Button { model.showsChangelog = true } label: {
            actionLabel(model.t("changelog"), symbol: "sparkles")
        }
        .accessibilityIdentifier("DBHV.Settings.Changelog")
    }

    private var checkForUpdates: some View {
        Button { model.checkForUpdates() } label: {
            actionLabel(model.t("checkForUpdates"), symbol: "arrow.clockwise")
        }
        .disabled(model.isCheckingForUpdates)
        .accessibilityIdentifier("DBHV.Settings.CheckUpdates")
    }

    private func actionLabel(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .fixedSize()
            .frame(maxWidth: .infinity)
            .interfacePadding(.vertical, 7)
    }
}

struct PreferencesView: View {
    @Environment(\.displaySize) private var displaySize
    @EnvironmentObject private var model: AppModel
    @State private var showsApplicationUninstallConfirmation = false
    @State private var deletesHistoryDuringUninstall = false

    var body: some View {
        Form {
            Section {
                Picker(model.t("language"), selection: $model.language) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(L10n.languageName(language, in: model.language)).tag(language)
                    }
                }
                Toggle(isOn: $model.hideSerials) {
                    VStack(alignment: .leading, spacing: 4 * displaySize.scale) {
                        Text(model.t("hideSerials"))
                        Text(model.t("privacyNotice"))
                            .interfaceFont(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityLabel(Text(model.t("hideSerials")))
                .accessibilityHint(Text(model.t("privacyNotice")))
                .accessibilityIdentifier("DBHV.Settings.HideSerials")
                Picker(model.t("displaySize"), selection: $model.displaySize) {
                    ForEach(DisplaySize.allCases) { size in Text(model.t(size.labelKey)).tag(size) }
                }
                .accessibilityIdentifier("DBHV.Settings.DisplaySize")
            } header: {
                Text(model.t("appearance"))
            }

            Section {
                Toggle(model.t("automaticallyCheckForUpdates"), isOn: Binding(
                    get: { model.automaticallyChecksForUpdates },
                    set: { model.setAutomaticallyChecksForUpdates($0) }
                ))
                .accessibilityIdentifier("DBHV.Settings.AutomaticUpdates")
                SoftwareUpdateActions()
            } header: {
                HStack(alignment: .firstTextBaseline) {
                    Text(model.t("softwareUpdates"))
                    Spacer()
                    Text(L10n.format("currentVersionLabel", model.language, applicationVersion))
                        .interfaceFont(.caption).foregroundStyle(.secondary)
                }
            }

            Section(model.t("storage")) {
                Picker(model.t("saveMode"), selection: $model.historySaveMode) {
                    Text(model.t("saveOnRefresh")).tag(HistorySaveMode.refresh)
                    Text(model.t("saveOnExport")).tag(HistorySaveMode.export)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16 * displaySize.scale) {
                        historyLocation
                        Spacer(minLength: 8)
                        historyFolderActions.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 10 * displaySize.scale) {
                        historyLocation
                        historyFolderActions
                    }
                }
            }


            if model.chargeProtection.availability.permitsSoftwareControls ||
                model.chargeProtection.hasInstalledComponents {
                Section(model.t("chargeProtection")) {
                    if model.chargeProtection.availability.permitsSoftwareControls {
                        Toggle(
                            model.t("showChargeStatusInMenuBar"),
                            isOn: Binding(
                                get: { model.chargeProtection.configuration.showMenuBarStatus },
                                set: { model.chargeProtection.setMenuBarStatusVisible($0) }
                            )
                        )
                    }
                    if model.chargeProtection.hasInstalledComponents {
                        ChargeHelperUninstallButton(manager: model.chargeProtection)
                    }
                }
            }

            Section {
                Button { model.showsAbout = true } label: {
                    HStack(spacing: 10 * displaySize.scale) {
                        Image(systemName: "info.circle").foregroundStyle(.blue)
                        Text(model.t("about"))
                        Spacer()
                        Image(systemName: "chevron.right")
                            .interfaceFont(.caption, weight: .semibold)
                            .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .interfacePadding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("DBHV.Settings.About")
            }

            Section {
                Button(model.t("uninstallApplication"), role: .destructive) {
                    showsApplicationUninstallConfirmation = true
                }
                .disabled(model.chargeProtection.isBusy)
            } footer: {
                Text(model.t("uninstallApplicationDetail"))
                    .frame(maxWidth: .infinity, alignment: .center)
                    .multilineTextAlignment(.center)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .interfacePadding(24)
        .frame(maxWidth: 820 * displaySize.scale)
        .frame(maxWidth: .infinity, alignment: .top)
        .sheet(isPresented: $showsApplicationUninstallConfirmation) {
            VStack(alignment: .leading, spacing: 18 * displaySize.scale) {
                HStack(spacing: 12 * displaySize.scale) {
                    Image(systemName: "trash")
                        .interfaceFont(.title2)
                        .foregroundStyle(.secondary)
                    Text(model.t("uninstallApplication"))
                        .interfaceFont(.title2, weight: .semibold)
                }
                Text(model.t("uninstallApplicationDetail"))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Toggle(model.t("deleteAllHistoryOnUninstall"), isOn: $deletesHistoryDuringUninstall)
                HStack {
                    Spacer()
                    Button(model.t("cancel"), role: .cancel) {
                        showsApplicationUninstallConfirmation = false
                    }
                    Button(model.t("uninstallApplication"), role: .destructive) {
                        model.uninstallApplication(deleteHistory: deletesHistoryDuringUninstall)
                        showsApplicationUninstallConfirmation = false
                    }
                }
            }
            .interfacePadding(24)
            .frame(width: 470)
        }
    }

    private var historyLocation: some View {
        VStack(alignment: .leading, spacing: 5 * displaySize.scale) {
            Text(model.t("historyLocation"))
            Text(model.historyDirectory.path)
                .interfaceFont(.caption).lineLimit(1).truncationMode(.middle)
                .foregroundStyle(.secondary)
        }
        .frame(minWidth: 160 * displaySize.scale, idealWidth: 240 * displaySize.scale,
               maxWidth: .infinity, alignment: .leading)
    }

    private var historyFolderActions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8 * displaySize.scale) { historyFolderButtons.fixedSize() }
            VStack(alignment: .leading, spacing: 8 * displaySize.scale) { historyFolderButtons }
        }
    }

    @ViewBuilder
    private var historyFolderButtons: some View {
        Button(model.t("openFolder")) { NSWorkspace.shared.open(model.historyDirectory) }
        Button(model.t("chooseFolder"), action: chooseHistoryFolder)
    }

    private func chooseHistoryFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = model.historyDirectory
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            model.historyDirectory = url
        }
    }
}

struct AboutView: View {
    var panelSize = CGSize(width: 640, height: 620)
    @Environment(\.displaySize) private var displaySize
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    private let project = URL(string: "https://github.com/xincheng1237/drive-battery-health-viewer")!

    var body: some View {
        VStack(spacing: 0) {
        ScrollView {
            VStack(spacing: 22 * displaySize.scale) {
                AppMark()
                VStack(spacing: 7 * displaySize.scale) {
                    Text(model.t("appName")).interfaceFont(.largeTitle, weight: .bold).multilineTextAlignment(.center)
                    Text(L10n.format("version", model.language, applicationVersion)).foregroundStyle(.secondary)
                }
                Text(model.t("aboutSummary"))
                    .interfaceFont(.title3).multilineTextAlignment(.center).foregroundStyle(.secondary)
                    .frame(maxWidth: 620 * displaySize.scale)

                VStack(alignment: .leading, spacing: 0 * displaySize.scale) {
                    AboutRow(symbol: "person.crop.circle", title: model.t("developer"), value: model.t("author"))
                    Divider().interfacePadding(.leading, 46)
                    AboutLink(symbol: "chevron.left.forwardslash.chevron.right", title: model.t("projectHome"), url: project)
                    Divider().interfacePadding(.leading, 46)
                    AboutLink(symbol: "ladybug", title: model.t("issueFeedback"), url: project.appendingPathComponent("issues"))
                    Divider().interfacePadding(.leading, 46)
                    AboutLink(symbol: "doc.badge.gearshape", title: model.t("license"), url: project.appendingPathComponent("blob/main/LICENSE"))
                    Divider().interfacePadding(.leading, 46)
                    AboutLink(symbol: "safari", title: model.t("coolapk"), url: URL(string: "https://www.coolapk.com/u/3594167")!)
                    Divider().interfacePadding(.leading, 46)
                    AboutRow(symbol: "person.3", title: model.t("qq"), value: "")
                    Divider().interfacePadding(.leading, 46)
                    AboutLink(symbol: "envelope", title: model.t("email"), url: URL(string: "mailto:2680149724@qq.com")!)
                }
                .interfacePadding(.horizontal, 16)
                .dbhvCardSurface(cornerRadius: 12)
                .frame(maxWidth: 620 * displaySize.scale)

                Text(model.t("copyright")).interfaceFont(.footnote).foregroundStyle(.tertiary)
            }
            .interfacePadding(36)
            .frame(maxWidth: .infinity)
        }
        Divider()
        HStack { Spacer(); Button(model.t("done")) { dismiss() }.keyboardShortcut(.cancelAction) }
            .interfacePadding(16)
        }
        .frame(width: panelSize.width, height: panelSize.height)
    }
}

struct AppMark: View {
    @Environment(\.displaySize) private var displaySize
    var body: some View {
        Image(nsImage: NSApplication.shared.applicationIconImage)
            .resizable()
            .interpolation(.high)
            .antialiased(true)
        .frame(width: 96, height: 96)
        .shadow(color: .blue.opacity(0.18), radius: 14, y: 6)
    }
}

struct AboutRow: View {
    @Environment(\.displaySize) private var displaySize
    let symbol: String
    let title: String
    let value: String
    var body: some View {
        HStack(spacing: 12 * displaySize.scale) {
            Image(systemName: symbol).foregroundStyle(.blue).frame(width: 22 * displaySize.scale)
            Text(title)
            Spacer()
            if !value.isEmpty { Text(value).foregroundStyle(.secondary) }
        }
        .interfacePadding(.vertical, 12)
    }
}

struct AboutLink: View {
    @Environment(\.displaySize) private var displaySize
    let symbol: String
    let title: String
    let url: URL
    var body: some View {
        Link(destination: url) {
            HStack(spacing: 12 * displaySize.scale) {
                Image(systemName: symbol).foregroundStyle(.blue).frame(width: 22 * displaySize.scale)
                Text(title).foregroundStyle(.primary)
                Spacer()
                Image(systemName: "arrow.up.right").interfaceFont(.caption).foregroundStyle(.tertiary)
            }
            .interfacePadding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct AboutButton: View {
    @Environment(\.displaySize) private var displaySize
    let symbol: String
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12 * displaySize.scale) {
                Image(systemName: symbol).foregroundStyle(.blue).frame(width: 22 * displaySize.scale)
                Text(title).foregroundStyle(.primary)
                Spacer()
                Image(systemName: "chevron.right").interfaceFont(.caption).foregroundStyle(.tertiary)
            }
            .interfacePadding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
