import AppKit
import SwiftUI

struct HistoryView: View {
    @Environment(\.displaySize) private var displaySize
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isSelecting = false
    @State private var showsDeleteConfirmation = false
    @State private var selectionAnchorID: UUID?

    var body: some View {
        Group {
            if model.history.isEmpty {
                EmptyState(title: model.t("historyEmpty"), detail: model.t("historyEmptyDetail"), symbol: "clock.arrow.circlepath")
            } else {
                GeometryReader { geometry in
                    if geometry.size.width >= 545 * displaySize.scale {
                        HSplitView {
                            historySidebar
                                .frame(minWidth: 220 * displaySize.scale, idealWidth: 300 * displaySize.scale,
                                       maxWidth: 420 * displaySize.scale)
                            if let record = model.selectedHistory {
                                reportPane(record).frame(minWidth: 280 * displaySize.scale)
                            }
                        }
                    } else {
                        VSplitView {
                            historySidebar
                                .frame(minHeight: 120, idealHeight: min(220, geometry.size.height * 0.34),
                                       maxHeight: model.selectedHistory == nil ? .infinity : max(150, geometry.size.height * 0.46))
                            if let record = model.selectedHistory {
                                reportPane(record).frame(minHeight: 200)
                            }
                        }
                    }
                }
            }
        }
        .confirmationDialog(
            isSelecting ? model.t("deleteSelectedConfirm") : model.t("deleteConfirm"),
            isPresented: $showsDeleteConfirmation
        ) {
            if isSelecting {
                Button(model.t("deleteSelected"), role: .destructive) {
                    let ids = model.selectedHistoryIDs
                    model.deleteSelectedHistory(ids: ids)
                    isSelecting = false
                    model.clearHistorySelection()
                }
            } else {
                Button(model.t("delete"), role: .destructive) { model.deleteSelectedHistory() }
            }
            Button(model.t("cancel"), role: .cancel) { }
        } message: {
            Text(isSelecting ? model.t("deleteSelectedDetail") : model.t("deleteDetail"))
        }
    }

    private var historySidebar: some View {
        VStack(spacing: 0) {
            historySelectionBar
            Divider()
            historyList
        }
    }

    private func reportPane(_ record: HistoryRecord) -> some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    reportTitle(record).fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 8)
                    reportActions.fixedSize()
                }
                VStack(alignment: .leading, spacing: 8 * displaySize.scale) {
                    reportTitle(record)
                    reportActions
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .interfacePadding(16)
            Divider()
            ZStack {
                ScrollView([.vertical, .horizontal]) {
                    Text(ReportRenderer.render(snapshot: record.snapshot, language: model.language, hideSerials: model.hideSerials))
                        .font(.system(size: model.reportTextSize, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .interfacePadding(18)
                }
                .id(record.id)
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 10)), removal: .opacity))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
    }

    private func reportTitle(_ record: HistoryRecord) -> some View {
        VStack(alignment: .leading, spacing: 2 * displaySize.scale) {
            Text(model.t("report")).interfaceFont(.headline)
            Text(record.snapshot.generatedAt.formattedReportDate()).interfaceFont(.caption).foregroundStyle(.secondary)
        }
    }

    private var reportActions: some View {
        HStack {
            ReportFontControls()
            if !isSelecting {
                Button(role: .destructive) { showsDeleteConfirmation = true } label: {
                    Image(systemName: "trash")
                }
                .help(model.t("delete"))
                .accessibilityLabel(model.t("delete"))
            }
        }
    }

    @ViewBuilder
    private var historyList: some View {
        if isSelecting {
            List(model.history) { record in
                Button {
                    selectHistoryRecord(record.id)
                } label: {
                    historyRow(record, showsSelection: true)
                }
                .buttonStyle(.plain)
                .listRowBackground(
                    model.selectedHistoryIDs.contains(record.id)
                        ? Color.accentColor.opacity(0.12)
                        : Color.clear
                )
            }
            .listStyle(.plain)
        } else {
            List(model.history, selection: reportSelection) { record in
                historyRow(record, showsSelection: false)
                    .tag(record.id)
            }
        }
    }

    private var reportSelection: Binding<UUID?> {
        Binding(get: { model.selectedHistoryID }, set: { id in
            model.selectHistoryReport(id, animated: !reduceMotion && NSApp.currentEvent?.type != .keyDown)
        })
    }

    private func historyRow(_ record: HistoryRecord, showsSelection: Bool) -> some View {
        HStack(spacing: 10 * displaySize.scale) {
            if showsSelection {
                Image(systemName: model.selectedHistoryIDs.contains(record.id) ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(model.selectedHistoryIDs.contains(record.id) ? Color.accentColor : Color.secondary)
                    .imageScale(.medium)
            }
            VStack(alignment: .leading, spacing: 5 * displaySize.scale) {
                Text(record.snapshot.generatedAt.formattedReportDate()).interfaceFont(.headline)
                Text(record.snapshot.computerName).lineLimit(1)
                Text(model.t(record.source == .refresh ? "sourceRefresh" : "sourceExport"))
                    .interfaceFont(.caption).foregroundStyle(.secondary)
            }
        }
        .interfacePadding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var historySelectionBar: some View {
        ViewThatFits(in: .horizontal) {
            historySelectionControls(compact: false)
            historySelectionControls(compact: true)
        }
        .controlSize(.regular)
        .interfacePadding(.horizontal, 12)
        .frame(height: 48 * displaySize.scale)
    }

    private func historySelectionControls(compact: Bool) -> some View {
        HStack(spacing: compact ? 6 : 8) {
            if isSelecting {
                let allSelected = model.selectedHistoryIDs.count == model.history.count
                Button {
                    if allSelected { model.clearHistorySelection() } else { model.selectAllHistory() }
                } label: {
                    if compact {
                        Image(systemName: allSelected ? "checkmark.circle.fill" : "checkmark.circle")
                    } else {
                        Text(allSelected ? model.t("deselectAll") : model.t("selectAll"))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .help(allSelected ? model.t("deselectAll") : model.t("selectAll"))

                Spacer(minLength: compact ? 2 : 4)

                Button(action: exportSelected) {
                    Image(systemName: "square.and.arrow.down")
                }
                .help(model.t("exportSelected"))
                .disabled(model.selectedHistoryIDs.isEmpty)

                Button(role: .destructive) {
                    showsDeleteConfirmation = true
                } label: {
                    Image(systemName: "trash")
                }
                .help(model.t("deleteSelected"))
                .disabled(model.selectedHistoryIDs.isEmpty)

                Button {
                    isSelecting = false
                    selectionAnchorID = nil
                    model.clearHistorySelection()
                } label: {
                    if compact {
                        Image(systemName: "xmark")
                    } else {
                        Text(model.t("cancel"))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .help(model.t("cancel"))
                .keyboardShortcut(.cancelAction)
            } else {
                Spacer()
                Button {
                    isSelecting = true
                    selectionAnchorID = nil
                } label: {
                    if compact {
                        Image(systemName: "checkmark.circle")
                    } else {
                        Label(model.t("select"), systemImage: "checkmark.circle")
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .help(model.t("select"))
            }
        }
    }

    private func selectHistoryRecord(_ id: UUID) {
        let isExtendingRange = NSApp.currentEvent?.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .contains(.shift) == true
        if isExtendingRange, let anchor = selectionAnchorID {
            model.selectHistoryRange(from: anchor, through: id)
        } else {
            model.toggleHistorySelection(id)
            selectionAnchorID = id
        }
    }

    private func exportSelected() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = model.t("exportSelected")
        panel.prompt = model.t("chooseFolder")
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            model.exportSelectedHistory(to: url)
            isSelecting = false
            model.clearHistorySelection()
        }
    }
}

struct TextReportView: View {
    var panelSize = CGSize(width: 720, height: 560)
    @Environment(\.displaySize) private var displaySize
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let snapshot: HealthSnapshot

    var body: some View {
        VStack(spacing: 0 * displaySize.scale) {
            HStack {
                Text(model.t("report")).interfaceFont(.headline)
                Spacer()
                ReportFontControls()
                Button(model.t("copyReport"), action: model.copyCurrentReport)
                Button(model.t("done")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .interfacePadding(14)
            Divider()
            ScrollView([.vertical, .horizontal]) {
                Text(ReportRenderer.render(snapshot: snapshot, language: model.language, hideSerials: model.hideSerials))
                    .font(.system(size: model.reportTextSize, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .interfacePadding(20)
            }
        }
        .frame(width: panelSize.width, height: panelSize.height)
    }
}
