import AppKit
import SwiftUI

enum ControlCenterBatteryAssets {
    private static let bundle = Bundle(path: "/System/Library/CoreServices/ControlCenter.app")
    private static let images: [String: NSImage] = {
        let names = [
            "battery-outline", "battery-cap",
            "battery-plug", "battery-plug-mask",
            "battery-bolt", "battery-bolt-mask"
        ]
        return Dictionary(uniqueKeysWithValues: names.compactMap { name in
            bundle?.image(forResource: NSImage.Name(name)).map { (name, $0) }
        })
    }()

    static func image(named name: String) -> NSImage? {
        images[name]
    }

    static func hasAssets(for overlay: String?) -> Bool {
        guard images["battery-outline"] != nil, images["battery-cap"] != nil else { return false }
        guard let overlay else { return true }
        return images["battery-\(overlay)"] != nil && images["battery-\(overlay)-mask"] != nil
    }
}

struct BatteryStatusIcon: View {
    @Environment(\.displaySize) private var displaySize
    let percent: Int
    let isCharging: Bool
    let externalConnected: Bool

    private var fraction: Double {
        min(1, max(0, Double(percent) / 100))
    }

    private var overlayName: String? {
        if isCharging { return "bolt" }
        if externalConnected { return "plug" }
        return nil
    }

    var body: some View {
        Group {
            if ControlCenterBatteryAssets.hasAssets(for: overlayName) {
                controlCenterIcon
            } else {
                fallbackIcon
            }
        }
        .frame(width: 25, height: 14)
        .scaleEffect(displaySize.scale)
        .frame(width: 25 * displaySize.scale, height: 14 * displaySize.scale)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var controlCenterIcon: some View {
        ZStack(alignment: .topLeading) {
            if percent > 0 {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .frame(width: max(1.5, 19 * fraction), height: 8)
                    .offset(x: 2, y: 3)
            }
            controlCenterImage("battery-outline", width: 23, height: 12)
                .offset(y: 1)
            controlCenterImage("battery-cap", width: 2, height: 12)
                .offset(x: 23, y: 1)
            if let overlayName {
                controlCenterImage("battery-\(overlayName)-mask", width: 11, height: 14)
                    .offset(x: 6)
                    .blendMode(.destinationOut)
            }
        }
        .compositingGroup()
        .overlay(alignment: .topLeading) {
            if let overlayName {
                controlCenterImage("battery-\(overlayName)", width: 11, height: 14)
                    .offset(x: 6)
            }
        }
    }

    @ViewBuilder
    private var fallbackIcon: some View {
        if #available(macOS 14.0, *) {
            if isCharging {
                Image(systemName: "battery.100percent.bolt", variableValue: fraction)
            } else {
                Image(systemName: "battery.100percent", variableValue: fraction)
            }
        } else {
            Image(systemName: legacyBatterySymbol)
        }
    }

    private func controlCenterImage(_ name: String, width: CGFloat, height: CGFloat) -> some View {
        Image(nsImage: ControlCenterBatteryAssets.image(named: name)!)
            .renderingMode(.template)
            .resizable()
            .frame(width: width, height: height)
    }

    private var legacyBatterySymbol: String {
        switch percent {
        case 95...: return "battery.100"
        case 70...: return "battery.75"
        case 45...: return "battery.50"
        case 20...: return "battery.25"
        default: return "battery.0"
        }
    }
}

struct HealthGauge: View {
    @Environment(\.displaySize) private var displaySize
    let percent: Double?
    let state: HealthState
    let title: String

    private var fraction: Double { min(1, max(0, (percent ?? 0) / 100)) }

    var body: some View {
        VStack(spacing: 7 * displaySize.scale) {
            ZStack {
                Circle().stroke(Color.secondary.opacity(0.15), lineWidth: 9 * displaySize.scale)
                Circle()
                    .trim(from: 0, to: percent == nil ? 0.12 : fraction)
                    .stroke(state.color, style: StrokeStyle(lineWidth: 9 * displaySize.scale, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(percent.map { String(format: "%.0f%%", $0) } ?? "—")
                    .interfaceFont(.title3, weight: .semibold, digits: true)
            }
            .frame(width: 88 * displaySize.scale, height: 88 * displaySize.scale)
            Text(title).interfaceFont(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

struct HealthBadge: View {
    @Environment(\.displaySize) private var displaySize
    @EnvironmentObject private var model: AppModel
    let state: HealthState

    var body: some View {
        Label(model.t(state.localizationKey), systemImage: state.symbol)
            .interfaceFont(.caption, weight: .semibold)
            .foregroundStyle(state.color)
            .interfacePadding(.horizontal, 9).interfacePadding(.vertical, 5)
            .background(state.color.opacity(0.12), in: Capsule())
    }
}

struct DetailItem: Identifiable {
    var id: String { label }
    let label: String
    let value: String?
    let helpText: String?
    init(_ label: String, _ value: String?, helpText: String? = nil) {
        self.label = label
        self.value = value
        self.helpText = helpText
    }
}

struct DetailGrid: View {
    @Environment(\.displaySize) private var displaySize
    @EnvironmentObject private var model: AppModel
    @State private var presentedHelpID: String?
    let items: [DetailItem]

    var body: some View {
        DetailColumnsLayout(minimumColumnWidth: 155 * displaySize.scale,
                            horizontalSpacing: 30 * displaySize.scale,
                            verticalSpacing: 9 * displaySize.scale) {
            ForEach(items) { item in detail(item) }
        }
    }

    private func detail(_ item: DetailItem) -> some View {
        VStack(alignment: .leading, spacing: 2 * displaySize.scale) {
            HStack(spacing: 4 * displaySize.scale) {
                Text(item.label)
                if let helpText = item.helpText {
                    Button {
                        presentedHelpID = item.id
                    } label: {
                        Image(systemName: "info.circle")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help(item.label)
                    .accessibilityLabel(item.label)
                    .popover(isPresented: helpBinding(for: item.id), arrowEdge: .bottom) {
                        VStack(alignment: .leading, spacing: 10 * displaySize.scale) {
                            Label(item.label, systemImage: "clock")
                                .interfaceFont(.headline)
                            Text(helpText)
                                .interfaceFont(.callout)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .interfacePadding(16)
                        .frame(width: 380, alignment: .leading)
                    }
                }
            }
            .interfaceFont(.caption)
            .foregroundStyle(.secondary)
            Text(item.value ?? model.t("unavailable"))
                .interfaceFont(.callout)
                .foregroundStyle(item.value == nil ? Color.secondary : Color.primary)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func helpBinding(for id: String) -> Binding<Bool> {
        Binding(
            get: { presentedHelpID == id },
            set: { isPresented in
                if isPresented { presentedHelpID = id }
                else if presentedHelpID == id { presentedHelpID = nil }
            }
        )
    }
}

struct EmptyCard: View {
    @Environment(\.displaySize) private var displaySize
    let text: String
    let symbol: String
    var body: some View {
        Label(text, systemImage: symbol)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardStyle()
    }
}

struct DesktopMacEmptyCard: View {
    @Environment(\.displaySize) private var displaySize
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("desktopMacEmptyStateAnimationShown") private var hasShownAnimation = false
    @State private var highlightsPower = false

    var body: some View {
        HStack(alignment: .center, spacing: 16 * displaySize.scale) {
            ZStack(alignment: .bottomTrailing) {
                Image(systemName: "desktopcomputer")
                    .interfaceFont(size: 38, weight: .medium)
                    .foregroundStyle(.secondary)
                Image(systemName: "powerplug.fill")
                    .interfaceFont(size: 15, weight: .semibold)
                    .foregroundStyle(Color.accentColor)
                    .interfacePadding(5)
                    .background(.background, in: Circle())
                    .offset(x: 7, y: highlightsPower ? 3 : 7)
                    .scaleEffect(highlightsPower ? 1.08 : 1)
            }
            .frame(width: 62, height: 52)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6 * displaySize.scale) {
                Label(model.t("desktopMacMode"), systemImage: "bolt.fill")
                    .interfaceFont(.caption, weight: .semibold)
                    .foregroundStyle(Color.accentColor)
                    .interfacePadding(.horizontal, 8)
                    .interfacePadding(.vertical, 3)
                    .background(Color.accentColor.opacity(0.11), in: Capsule())
                Text(model.t("desktopMacPoweredTitle"))
                    .interfaceFont(.headline)
                Text(model.t("noBattery"))
                    .interfaceFont(.subheadline)
                    .foregroundStyle(.secondary)
                Text(model.t("desktopMacPoweredDetail"))
                    .interfaceFont(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(model.t("desktopMacMode")). \(model.t("desktopMacPoweredTitle")). " +
            "\(model.t("noBattery")) \(model.t("desktopMacPoweredDetail"))"
        )
        .onAppear(perform: playAnimationOnce)
    }

    private func playAnimationOnce() {
        guard !hasShownAnimation else { return }
        hasShownAnimation = true
        guard !reduceMotion else { return }
        withAnimation(.spring(response: 0.36, dampingFraction: 0.72)) {
            highlightsPower = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) {
            withAnimation(.easeOut(duration: 0.22)) {
                highlightsPower = false
            }
        }
    }
}

struct EmptyState: View {
    @Environment(\.displaySize) private var displaySize
    let title: String
    let detail: String
    let symbol: String
    var buttonTitle: String?
    var action: (() -> Void)?

    init(title: String, detail: String, symbol: String, buttonTitle: String? = nil, action: (() -> Void)? = nil) {
        self.title = title; self.detail = detail; self.symbol = symbol; self.buttonTitle = buttonTitle; self.action = action
    }

    var body: some View {
        VStack(spacing: 12 * displaySize.scale) {
            Image(systemName: symbol).interfaceFont(size: 42).foregroundStyle(.secondary)
            Text(title).interfaceFont(.title2, weight: .semibold)
            Text(detail).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 420 * displaySize.scale)
            if let buttonTitle, let action { Button(buttonTitle, action: action).buttonStyle(.borderedProminent).interfacePadding(.top, 4) }
        }
        .interfacePadding(32)
    }
}

extension View {
    func cardStyle() -> some View {
        interfacePadding(18)
            .dbhvCardSurface(cornerRadius: 13)
    }

    /// macOS 13–15 keeps the existing opaque card treatment. Builds made with
    /// the macOS 26 SDK use native Liquid Glass on newer systems; older SDKs
    /// retain a compatible system-material treatment without private APIs.
    @ViewBuilder
    func dbhvCardSurface(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
#if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            self
                .glassEffect(.regular, in: shape)
                .overlay(shape.stroke(.white.opacity(0.24), lineWidth: 0.65))
                .shadow(color: .black.opacity(0.08), radius: 14, y: 5)
        } else {
            self
                .background {
                    shape.fill(.background)
                        .shadow(color: .black.opacity(0.035), radius: 8, y: 3)
                }
                .overlay(shape.stroke(Color.secondary.opacity(0.16)))
        }
#else
        if #available(macOS 26.0, *) {
            self
                .background(.regularMaterial, in: shape)
                .overlay(shape.fill(.white.opacity(0.06)))
                .overlay(shape.stroke(.white.opacity(0.28), lineWidth: 0.75))
                .shadow(color: .black.opacity(0.08), radius: 14, y: 5)
        } else {
            self
                .background {
                    shape.fill(.background)
                        .shadow(color: .black.opacity(0.035), radius: 8, y: 3)
                }
                .overlay(shape.stroke(Color.secondary.opacity(0.16)))
        }
#endif
    }
}

extension HealthState {
    var color: Color {
        switch self {
        case .good: return .green
        case .warning: return .orange
        case .critical: return .red
        case .unknown: return .secondary
        }
    }
    var symbol: String {
        switch self {
        case .good: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .critical: return "xmark.octagon.fill"
        case .unknown: return "questionmark.circle.fill"
        }
    }
    var localizationKey: String { rawValue }
}
