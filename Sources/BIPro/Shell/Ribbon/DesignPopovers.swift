import AppKit
import PBIXKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Page Size Preset & Popover (L2-01)

struct PageSizePreset: Identifiable, Hashable, Sendable {
    let id: String
    let title: Bilingual
    let width: Int
    let height: Int

    static let presets: [PageSizePreset] = [
        PageSizePreset(id: "16:9", title: Bilingual(vi: "16:9 (1280 × 720)", en: "16:9 (1280 × 720)"), width: 1280, height: 720),
        PageSizePreset(id: "hd16:9", title: Bilingual(vi: "Full HD 16:9 (1920 × 1080)", en: "Full HD 16:9 (1920 × 1080)"), width: 1920, height: 1080),
        PageSizePreset(id: "4:3", title: Bilingual(vi: "4:3 (960 × 720)", en: "4:3 (960 × 720)"), width: 960, height: 720),
        PageSizePreset(id: "letter", title: Bilingual(vi: "Letter (816 × 1056)", en: "Letter (816 × 1056)"), width: 816, height: 1056),
        PageSizePreset(id: "tooltip", title: Bilingual(vi: "Chú giải (320 × 240)", en: "Tooltip (320 × 240)"), width: 320, height: 240),
    ]
}

struct PageSizePopoverView: View {
    @Bindable var state: DocumentState
    let dismiss: () -> Void

    @State private var widthText: String
    @State private var heightText: String

    init(state: DocumentState, dismiss: @escaping () -> Void) {
        self.state = state
        self.dismiss = dismiss
        let w = Int((state.page?.width ?? 1280).rounded())
        let h = Int((state.page?.height ?? 720).rounded())
        self._widthText = State(initialValue: "\(w)")
        self._heightText = State(initialValue: "\(h)")
    }

    var body: some View {
        let curW = Int((state.page?.width ?? 1280).rounded())
        let curH = Int((state.page?.height ?? 720).rounded())
        VStack(alignment: .leading, spacing: 10) {
            Text(bi("Cỡ trang", "Page size"))
                .font(DS.Typeface.headlineSmall)
                .foregroundStyle(DS.Palette.label)

            VStack(alignment: .leading, spacing: 3) {
                ForEach(PageSizePreset.presets) { preset in
                    let active = curW == preset.width && curH == preset.height
                    Button {
                        apply(width: preset.width, height: preset.height)
                        dismiss()
                    } label: {
                        HStack {
                            Text(preset.title.localized)
                                .font(.system(size: 12))
                                .foregroundStyle(DS.Palette.label)
                            Spacer()
                            if active {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(DS.Palette.accentBrand)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 4).fill(active ? DS.Palette.accentBrand.opacity(0.12) : .clear))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).biHover()
                }
            }

            Divider()

            Text(bi("Tuỳ chỉnh (px)", "Custom (px)"))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(DS.Palette.secondaryLabel)

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(bi("Rộng", "Width")).font(.system(size: 10.5)).foregroundStyle(DS.Palette.secondaryLabel)
                    TextField("1280", text: $widthText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 82)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(bi("Cao", "Height")).font(.system(size: 10.5)).foregroundStyle(DS.Palette.secondaryLabel)
                    TextField("720", text: $heightText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 82)
                }
                Spacer()
                Button(bi("Áp dụng", "Apply")) {
                    if let w = Int(widthText.trimmingCharacters(in: .whitespaces)),
                       let h = Int(heightText.trimmingCharacters(in: .whitespaces)),
                       w >= 100, h >= 100 {
                        apply(width: w, height: h)
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .padding(.top, 14)
            }
        }
        .padding(12)
        .frame(width: 270)
        .onExitCommand { dismiss() }
    }

    private func apply(width: Int, height: Int) {
        guard let pageID = state.pageID else { return }
        state.layout.setPageSize(width: width, height: height, on: pageID)
    }
}

// MARK: - Page Background & Wallpaper Popover (L2-02)

struct PageBackgroundPopoverView: View {
    enum Target { case background, wallpaper }

    @Bindable var state: DocumentState
    let target: Target
    let dismiss: () -> Void

    @State private var selectedHex: String
    @State private var transparency: Double
    @State private var imageName: String?
    @State private var imageScaling: String

    private var objectKey: String { target == .background ? "background" : "outspace" }

    private static let quickSwatches = [
        "#FFFFFF", "#F8FAFC", "#F3F2F1", "#E5E7EB",
        "#1E222A", "#118DFF", "#E8F4FD", "#FAF9F5",
    ]

    init(state: DocumentState, target: Target, dismiss: @escaping () -> Void) {
        self.state = state
        self.target = target
        self.dismiss = dismiss
        let key = target == .background ? "background" : "outspace"
        let objects = state.page?.objects
        let defaultHex = target == .background ? "#FFFFFF" : "#F3F2F1"
        let currentColor: String = {
            if let col = objects?.color(key, "color"), case .string(let h) = col { return h }
            return defaultHex
        }()
        let currentTransparency = objects?.number(key, "transparency") ?? 0
        let currentImage = objects?.raw(key, "image")?["image"]?["url"]?["expr"]?["ResourcePackageItem"]?["ItemName"]?.string
        let currentScaling = objects?.raw(key, "image")?["image"]?["scaling"]?["expr"]?["Literal"]?["Value"]?.string
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "'")) } ?? "Fit"
        self._selectedHex = State(initialValue: currentColor)
        self._transparency = State(initialValue: currentTransparency)
        self._imageName = State(initialValue: currentImage)
        self._imageScaling = State(initialValue: currentScaling)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(target == .background ? bi("Nền trang", "Page background") : bi("Hình nền (Wallpaper)", "Wallpaper"))
                .font(DS.Typeface.headlineSmall)
                .foregroundStyle(DS.Palette.label)

            // Quick color swatches
            HStack(spacing: 6) {
                ForEach(Self.quickSwatches, id: \.self) { hex in
                    Button {
                        selectedHex = hex
                        commit(imageData: nil)
                    } label: {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color(hex: hex) ?? .white)
                            .frame(width: 22, height: 22)
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .strokeBorder(selectedHex.caseInsensitiveCompare(hex) == .orderedSame ? DS.Palette.accentBrand : DS.Palette.separator, lineWidth: selectedHex.caseInsensitiveCompare(hex) == .orderedSame ? 2 : 0.8)
                            )
                    }
                    .buttonStyle(.plain).biHover()
                    .accessibilityLabel(hex)
                }
            }

            HStack {
                Text(bi("Màu tuỳ chọn", "Custom color"))
                    .font(.system(size: 11.5))
                Spacer()
                ColorPicker("", selection: Binding(
                    get: { ThemeHexColor.color(from: selectedHex) },
                    set: {
                        selectedHex = ThemeHexColor.hex(from: $0)
                        commit(imageData: nil)
                    }
                ), supportsOpacity: false)
                .labelsHidden()
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(bi("Độ trong suốt", "Transparency"))
                        .font(.system(size: 11.5))
                    Spacer()
                    Text("\(Int(transparency.rounded()))%")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(DS.Palette.secondaryLabel)
                }
                Slider(value: $transparency, in: 0...100, step: 1) { editing in
                    if !editing { commit(imageData: nil) }
                }
            }

            Divider()

            HStack {
                Text(bi("Ảnh nền", "Image"))
                    .font(.system(size: 11.5))
                Spacer()
                Button(bi("Chọn ảnh…", "Browse…")) {
                    pickImage()
                }
                .controlSize(.small)
                if imageName != nil {
                    Button(bi("Gỡ ảnh", "Remove")) {
                        imageName = nil
                        commit(imageData: nil)
                    }
                    .controlSize(.small)
                }
            }

            if imageName != nil {
                Picker(bi("Vừa khung", "Image fit"), selection: $imageScaling) {
                    Text(bi("Vừa (Fit)", "Fit")).tag("Fit")
                    Text(bi("Phủ kín (Fill)", "Fill")).tag("Fill")
                    Text(bi("Gốc (Normal)", "Normal")).tag("Normal")
                }
                .pickerStyle(.segmented)
                .controlSize(.small)
                .onChange(of: imageScaling) { _, _ in commit(imageData: nil) }
            }

            Divider()

            HStack {
                Button(bi("Đặt lại mặc định", "Reset to default")) {
                    guard let pageID = state.pageID else { return }
                    let empty = PageBackgroundEdit(colorHex: nil, transparency: nil, imageResourceName: nil, imageScaling: nil)
                    if target == .background {
                        state.layout.setPageBackground(empty, on: pageID)
                    } else {
                        state.layout.setPageWallpaper(empty, on: pageID)
                    }
                    dismiss()
                }
                .controlSize(.small)
                Spacer()
                Button(bi("Xong", "Done")) { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(12)
        .frame(width: 268)
        .onExitCommand { dismiss() }
    }

    private func commit(imageData: Data?) {
        guard let pageID = state.pageID else { return }
        let edit = PageBackgroundEdit(
            colorHex: selectedHex,
            transparency: Int(transparency.rounded()),
            imageResourceName: imageName,
            imageScaling: imageName != nil ? imageScaling : nil
        )
        if target == .background {
            state.layout.setPageBackground(edit, imageData: imageData, on: pageID)
        } else {
            state.layout.setPageWallpaper(edit, imageData: imageData, on: pageID)
        }
    }

    private func pickImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .webP, .tiff, .gif]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) else { return }
        let ext = url.pathExtension.isEmpty ? "png" : url.pathExtension.lowercased()
        let stem = url.deletingPathExtension().lastPathComponent.replacingOccurrences(of: " ", with: "_")
        let resourceName = "\(stem)_\(UUID().uuidString.prefix(6)).\(ext)"
        state.workspace.registerSessionImage(data, named: resourceName)
        imageName = resourceName
        commit(imageData: data)
    }
}

// MARK: - Theme Gallery Sheet (L2-04: 16 Built-in + My Themes)

struct ThemeGallerySheet: View {
    @Bindable var state: DocumentState
    let onDismiss: () -> Void

    @State private var localThemes: [LocalSavedTheme] = LocalThemeStore.list()
    @State private var errorMessage: String?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(bi("Thư viện chủ đề", "Theme gallery"))
                    .font(DS.Typeface.headlineMedium)
                    .foregroundStyle(DS.Palette.label)
                Spacer()
                Button(bi("Nhập (.json)…", "Import (.json)…")) {
                    if let err = ThemePickerPopover.importCustomTheme(state: state) {
                        errorMessage = err
                    } else {
                        onDismiss()
                    }
                }
                .controlSize(.small)
                Button(bi("Lưu chủ đề hiện tại", "Save current theme")) {
                    let draft = CustomThemeDraft.from(theme: state.workspace.theme, currentName: state.currentThemeName)
                    if (try? LocalThemeStore.save(name: draft.name, data: draft.toThemeJSONData())) != nil {
                        localThemes = LocalThemeStore.list()
                    }
                }
                .controlSize(.small)
                Button { onDismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DS.Palette.secondaryLabel)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain).biHover()
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel(bi("Đóng", "Close"))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .hairline(.bottom)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(bi("Chủ đề dựng sẵn (\(ThemeCatalog.presets.count))", "Built-in themes (\(ThemeCatalog.presets.count))"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(DS.Palette.label)

                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(ThemeCatalog.presets) { preset in
                            let active = state.currentThemeName == preset.fileName || state.currentThemeName == preset.id
                            let tile = RibbonMenus.ThemeTileSpec(
                                id: preset.id,
                                title: Bilingual(vi: preset.titleVI, en: preset.titleEN),
                                isDefaultClear: false,
                                backgroundHex: preset.background,
                                foregroundHex: preset.foreground,
                                swatches: preset.swatches,
                                presetIndex: nil
                            )
                            Button {
                                state.applyTheme(name: preset.fileName, data: preset.jsonData)
                                onDismiss()
                            } label: {
                                VStack(spacing: 4) {
                                    ThemeSwatchCard(tile: tile, active: active, width: 112, height: 54)
                                    Text(preset.localizedTitle)
                                        .font(.system(size: 11, weight: active ? .semibold : .regular))
                                        .foregroundStyle(DS.Palette.label)
                                        .lineLimit(1)
                                }
                            }
                            .buttonStyle(.plain).biHover()
                        }
                    }

                    Divider()

                    HStack {
                        Text(bi("Chủ đề của tôi (\(localThemes.count))", "My themes (\(localThemes.count))"))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(DS.Palette.label)
                        Spacer()
                    }

                    if localThemes.isEmpty {
                        Text(bi("Chưa có chủ đề cục bộ nào. Bấm \"Lưu chủ đề hiện tại\" hoặc \"Tuỳ chỉnh chủ đề\" để tạo.", "No saved local themes yet. Click \"Save current theme\" or \"Customize theme\" to create one."))
                            .font(DS.Typeface.bodySmall)
                            .foregroundStyle(DS.Palette.secondaryLabel)
                    } else {
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(localThemes) { saved in
                                let active = state.currentThemeName == saved.fileName
                                let tile = RibbonMenus.ThemeTileSpec(
                                    id: saved.id,
                                    title: Bilingual(vi: saved.displayName, en: saved.displayName),
                                    isDefaultClear: false,
                                    backgroundHex: saved.background,
                                    foregroundHex: saved.foreground,
                                    swatches: saved.swatches,
                                    presetIndex: nil
                                )
                                VStack(spacing: 4) {
                                    Button {
                                        state.applyTheme(name: saved.fileName, data: saved.data)
                                        onDismiss()
                                    } label: {
                                        ThemeSwatchCard(tile: tile, active: active, width: 112, height: 54)
                                    }
                                    .buttonStyle(.plain).biHover()
                                    HStack(spacing: 4) {
                                        Text(saved.displayName)
                                            .font(.system(size: 11))
                                            .foregroundStyle(DS.Palette.label)
                                            .lineLimit(1)
                                        Spacer(minLength: 2)
                                        Button {
                                            try? LocalThemeStore.delete(fileName: saved.fileName)
                                            localThemes = LocalThemeStore.list()
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.system(size: 10))
                                                .foregroundStyle(DS.Palette.secondaryLabel)
                                        }
                                        .buttonStyle(.plain).biHover()
                                        .help(bi("Xoá chủ đề", "Delete theme"))
                                    }
                                    .frame(width: 112)
                                }
                            }
                        }
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(DS.Typeface.bodySmall)
                            .foregroundStyle(DS.Palette.danger)
                    }
                }
                .padding(16)
            }
        }
        .frame(width: 560, height: 520)
        .background(DS.Palette.canvas)
    }
}
