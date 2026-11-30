import AppKit
import PBIXKit
import SwiftUI

/// Chuyển đổi màu `Color` ↔ chuỗi hex `#RRGGBB` dùng chung cho Design popovers và Customize Theme.
enum ThemeHexColor {
    static func hex(from color: Color) -> String {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? NSColor(srgbRed: 0.07, green: 0.55, blue: 1.0, alpha: 1.0)
        let r = Int((ns.redComponent * 255).rounded())
        let g = Int((ns.greenComponent * 255).rounded())
        let b = Int((ns.blueComponent * 255).rounded())
        return String(format: "#%02X%02X%02X", max(0, min(255, r)), max(0, min(255, g)), max(0, min(255, b)))
    }

    static func color(from hex: String?, fallback: Color = .white) -> Color {
        guard let hex else { return fallback }
        return Color(hex: hex) ?? fallback
    }
}

/// Dữ liệu nháp của hộp thoại `Tuỳ chỉnh chủ đề` (Customize current theme — Phase L Đợt 2).
struct CustomThemeDraft: Equatable {
    var name: String
    var dataColors: [String]
    var background: String
    var foreground: String
    var tableAccent: String
    var good: String
    var neutral: String
    var bad: String
    var fontFamily: String
    var labelFontSize: Int
    var titleFontSize: Int
    var visualBorderRadius: Int
    var pageBackground: String

    static func from(theme: ReportTheme, currentName: String?) -> CustomThemeDraft {
        let defaults = ThemeCatalog.presets[0]
        var colors = theme.dataColors
        while colors.count < 8 {
            colors.append(defaults.swatches[colors.count % defaults.swatches.count])
        }
        let stem = (currentName ?? "CustomTheme").replacingOccurrences(of: ".json", with: "")
        return CustomThemeDraft(
            name: stem.isEmpty ? "CustomTheme" : stem,
            dataColors: Array(colors.prefix(8)),
            background: theme.background ?? defaults.background,
            foreground: theme.foreground ?? defaults.foreground,
            tableAccent: theme.dataColors.first ?? defaults.tableAccent,
            good: theme.good ?? defaults.good,
            neutral: theme.neutral ?? defaults.neutral,
            bad: theme.bad ?? defaults.bad,
            fontFamily: "Segoe UI",
            labelFontSize: 10,
            titleFontSize: 12,
            visualBorderRadius: 8,
            pageBackground: theme.background ?? "#FFFFFF"
        )
    }

    /// Xuất JSON chuẩn Power BI Theme (`name`, `dataColors`, `background`, `foreground`, `tableAccent`, `good`, `neutral`, `bad`, `textClasses`, `visualStyles`).
    func toThemeJSONData() -> Data {
        let obj: [String: Any] = [
            "name": name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "CustomTheme" : name,
            "dataColors": dataColors,
            "background": background,
            "foreground": foreground,
            "tableAccent": tableAccent,
            "good": good,
            "neutral": neutral,
            "bad": bad,
            "textClasses": [
                "label": ["fontFace": fontFamily, "fontSize": labelFontSize, "color": foreground],
                "title": ["fontFace": fontFamily, "fontSize": titleFontSize, "color": foreground],
            ],
            "visualStyles": [
                "*": [
                    "*": [
                        "border": [["radius": visualBorderRadius]],
                    ],
                ],
                "page": [
                    "*": [
                        "background": [["color": ["solid": ["color": pageBackground]]]],
                    ],
                ],
            ],
        ]
        return (try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys])) ?? Data()
    }
}

/// Hộp thoại `Tuỳ chỉnh chủ đề hiện tại` (Design ▸ Customize theme — Phase L Đợt 2).
struct CustomizeThemeSheet: View {
    @Bindable var state: DocumentState
    let onDismiss: () -> Void

    enum Section: String, CaseIterable, Identifiable {
        case colors, text, visuals, page
        var id: String { rawValue }
        @MainActor var title: String {
            switch self {
            case .colors: bi("Màu sắc", "Colors")
            case .text: bi("Văn bản", "Text")
            case .visuals: bi("Visual", "Visuals")
            case .page: bi("Trang", "Page")
            }
        }
        var symbol: String {
            switch self {
            case .colors: "paintpalette"
            case .text: "textformat"
            case .visuals: "chart.bar.xaxis"
            case .page: "doc.richtext"
            }
        }
    }

    @State private var section: Section = .colors
    @State private var draft: CustomThemeDraft
    @State private var saveNotice: String?

    init(state: DocumentState, onDismiss: @escaping () -> Void) {
        self.state = state
        self.onDismiss = onDismiss
        self._draft = State(initialValue: CustomThemeDraft.from(theme: state.workspace.theme, currentName: state.currentThemeName))
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text(bi("Tuỳ chỉnh chủ đề", "Customize theme"))
                    .font(DS.Typeface.headlineMedium)
                    .foregroundStyle(DS.Palette.label)
                Spacer()
                Button { onDismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DS.Palette.secondaryLabel)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain).biHover()
                .accessibilityLabel(bi("Đóng", "Close"))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .hairline(.bottom)

            HStack(spacing: 0) {
                // Sidebar
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Section.allCases) { item in
                        let selected = section == item
                        Button { section = item } label: {
                            HStack(spacing: 8) {
                                Image(systemName: item.symbol)
                                    .font(.system(size: 12))
                                    .frame(width: 16)
                                Text(item.title)
                                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                                Spacer()
                            }
                            .foregroundStyle(selected ? DS.Palette.accentBrand : DS.Palette.label)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 5).fill(selected ? DS.Palette.accentBrand.opacity(0.12) : .clear))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).biHover()
                    }
                    Spacer()
                }
                .padding(10)
                .frame(width: 155)
                .background(DS.Palette.chrome)
                .hairline(.trailing)

                // Detail
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 8) {
                            Text(bi("Tên chủ đề", "Theme name"))
                                .font(.system(size: 12, weight: .medium))
                                .frame(width: 100, alignment: .leading)
                            TextField(bi("Tên chủ đề", "Theme name"), text: $draft.name)
                                .textFieldStyle(.roundedBorder)
                        }
                        Divider()
                        switch section {
                        case .colors: colorsSection
                        case .text: textSection
                        case .visuals: visualsSection
                        case .page: pageSection
                        }
                    }
                    .padding(16)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            Divider()

            // Footer
            HStack(spacing: 10) {
                Button(bi("Lưu vào Chủ đề của tôi", "Save to My Themes")) {
                    let data = draft.toThemeJSONData()
                    if let saved = try? LocalThemeStore.save(name: draft.name, data: data) {
                        saveNotice = bi("Đã lưu '\(saved.displayName)'", "Saved '\(saved.displayName)'")
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)

                if let saveNotice {
                    Text(saveNotice)
                        .font(DS.Typeface.bodySmall)
                        .foregroundStyle(DS.Palette.secondaryLabel)
                }

                Spacer()

                Button(bi("Huỷ", "Cancel")) { onDismiss() }
                    .keyboardShortcut(.cancelAction)

                Button(bi("Áp dụng", "Apply")) {
                    let cleanName = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    let fileName = (cleanName.isEmpty ? "CustomTheme" : cleanName) + ".json"
                    state.applyTheme(name: fileName, data: draft.toThemeJSONData())
                    onDismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(DS.Palette.chrome)
        }
        .frame(width: 600, height: 460)
        .background(DS.Palette.canvas)
    }

    private var colorsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(bi("Màu dữ liệu (8 màu chủ đạo)", "Data colors (8 theme colors)"))
                .font(.system(size: 12, weight: .semibold))
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(0..<8, id: \.self) { index in
                    colorRow(
                        label: bi("Màu \(index + 1)", "Color \(index + 1)"),
                        hex: Binding(
                            get: { draft.dataColors[index] },
                            set: { draft.dataColors[index] = $0 }
                        )
                    )
                }
            }
            Divider()
            Text(bi("Màu nền, chữ & trạng thái", "Canvas, text & semantic colors"))
                .font(.system(size: 12, weight: .semibold))
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                colorRow(label: bi("Nền", "Background"), hex: $draft.background)
                colorRow(label: bi("Chữ chính", "Foreground"), hex: $draft.foreground)
                colorRow(label: bi("Điểm nhấn bảng", "Table accent"), hex: $draft.tableAccent)
                colorRow(label: bi("Tốt (Tích cực)", "Good"), hex: $draft.good)
                colorRow(label: bi("Trung tính", "Neutral"), hex: $draft.neutral)
                colorRow(label: bi("Cảnh báo / Xấu", "Bad"), hex: $draft.bad)
            }
        }
    }

    private var textSection: some View {
        let fonts = ["Segoe UI", "SF Pro", "Helvetica Neue", "Arial", "Georgia", "Menlo"]
        return VStack(alignment: .leading, spacing: 12) {
            Picker(bi("Phông chữ", "Font family"), selection: $draft.fontFamily) {
                ForEach(fonts, id: \.self) { Text($0).tag($0) }
            }
            Stepper(value: $draft.labelFontSize, in: 8...24) {
                Text(bi("Cỡ chữ nhãn: \(draft.labelFontSize) pt", "Label font size: \(draft.labelFontSize) pt"))
            }
            Stepper(value: $draft.titleFontSize, in: 10...32) {
                Text(bi("Cỡ chữ tiêu đề: \(draft.titleFontSize) pt", "Title font size: \(draft.titleFontSize) pt"))
            }
        }
    }

    private var visualsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Stepper(value: $draft.visualBorderRadius, in: 0...24) {
                Text(bi("Bo góc viền visual mặc định: \(draft.visualBorderRadius) px", "Default visual corner radius: \(draft.visualBorderRadius) px"))
            }
        }
    }

    private var pageSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            colorRow(label: bi("Màu nền trang mặc định", "Default page background"), hex: $draft.pageBackground)
        }
    }

    private func colorRow(label: String, hex: Binding<String>) -> some View {
        HStack(spacing: 8) {
            ColorPicker("", selection: Binding(
                get: { ThemeHexColor.color(from: hex.wrappedValue) },
                set: { hex.wrappedValue = ThemeHexColor.hex(from: $0) }
            ), supportsOpacity: false)
            .labelsHidden()
            .frame(width: 28)
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(DS.Palette.label)
            Spacer()
            Text(hex.wrappedValue)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(DS.Palette.secondaryLabel)
        }
    }
}
