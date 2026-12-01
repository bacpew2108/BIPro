import MEngine
import SwiftUI

/// Danh mục mục cài đặt hộp Options theo `docs/PHASE_H_UI_PARITY.md` mục 3.10 và `dd_options_dialog.png`.
/// Phase O (O2-01): Mở khoá 13/22 mục cục bộ khả thi theo REA `Microsoft.PowerBI.Client.Windows.dll`.
struct OptionsSection: Identifiable, Equatable {
    enum Scope: Equatable { case global, currentFile }

    let id: String
    let scope: Scope
    let title: Bilingual
    let available: Bool

    static let global: [OptionsSection] = [
        OptionsSection(id: "global.dataLoad", scope: .global, title: Bilingual(vi: "Nạp dữ liệu", en: "Data Load"), available: true),
        OptionsSection(id: "global.pqEditor", scope: .global, title: Bilingual(vi: "Trình sửa Power Query", en: "Power Query Editor"), available: true),
        OptionsSection(id: "global.directQuery", scope: .global, title: Bilingual(vi: "DirectQuery", en: "DirectQuery"), available: true),
        OptionsSection(id: "global.rScripting", scope: .global, title: Bilingual(vi: "Kịch bản R", en: "R scripting"), available: true),
        OptionsSection(id: "global.pythonScripting", scope: .global, title: Bilingual(vi: "Kịch bản Python", en: "Python scripting"), available: true),
        OptionsSection(id: "global.security", scope: .global, title: Bilingual(vi: "Bảo mật", en: "Security"), available: true),
        OptionsSection(id: "global.privacy", scope: .global, title: Bilingual(vi: "Quyền riêng tư", en: "Privacy"), available: false),
        OptionsSection(id: "global.regional", scope: .global, title: Bilingual(vi: "Cài đặt vùng", en: "Regional Settings"), available: true),
        OptionsSection(id: "global.updates", scope: .global, title: Bilingual(vi: "Cập nhật", en: "Updates"), available: false),
        OptionsSection(id: "global.usageData", scope: .global, title: Bilingual(vi: "Dữ liệu sử dụng", en: "Usage Data"), available: false),
        OptionsSection(id: "global.diagnostics", scope: .global, title: Bilingual(vi: "Chẩn đoán", en: "Diagnostics"), available: false),
        OptionsSection(id: "global.previewFeatures", scope: .global, title: Bilingual(vi: "Tính năng xem trước", en: "Preview features"), available: false),
        OptionsSection(id: "global.saveRecover", scope: .global, title: Bilingual(vi: "Lưu và khôi phục", en: "Save and Recover"), available: true),
        OptionsSection(id: "global.reportSettings", scope: .global, title: Bilingual(vi: "Cài đặt báo cáo", en: "Report settings"), available: true),
        OptionsSection(id: "global.copilot", scope: .global, title: Bilingual(vi: "Copilot (xem trước)", en: "Copilot (preview)"), available: false),
    ]

    static let currentFile: [OptionsSection] = [
        OptionsSection(id: "file.dataLoad", scope: .currentFile, title: Bilingual(vi: "Nạp dữ liệu", en: "Data Load"), available: true),
        OptionsSection(id: "file.regional", scope: .currentFile, title: Bilingual(vi: "Cài đặt vùng", en: "Regional Settings"), available: true),
        OptionsSection(id: "file.privacy", scope: .currentFile, title: Bilingual(vi: "Quyền riêng tư", en: "Privacy"), available: false),
        OptionsSection(id: "file.autoRecovery", scope: .currentFile, title: Bilingual(vi: "Tự khôi phục", en: "Auto recovery"), available: true),
        OptionsSection(id: "file.publishedModel", scope: .currentFile, title: Bilingual(vi: "Mô hình đã xuất bản", en: "Published semantic model settings"), available: false),
        OptionsSection(id: "file.queryReduction", scope: .currentFile, title: Bilingual(vi: "Giảm truy vấn", en: "Query reduction"), available: true),
        OptionsSection(id: "file.reportSettings", scope: .currentFile, title: Bilingual(vi: "Cài đặt báo cáo", en: "Report settings"), available: true),
    ]
}

/// Hộp thoại Options (≈ 770×600) khớp Power BI Desktop (`dd_options_dialog.png`), nối với `FileOptions` và `AppPreferences`.
struct OptionsDialog: View {
    @State var options: FileOptions
    var autoDateTimeBlocker: String?
    var onCommit: (FileOptions) -> String?
    var onCancel: () -> Void

    @Environment(\.isSnapshotRender) private var isSnapshotRender
    @State private var selectedSectionID: String = "file.dataLoad"
    @State private var message: String?
    @State private var pythonProbeResult: String?
    @State private var rProbeResult: String?
    private let preferences = AppPreferences.shared

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text(bi("Tuỳ chọn", "Options"))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(DS.Palette.label)
                Spacer()
                Button(action: onCancel) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(DS.Palette.secondaryLabel)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain).biHover(.row)
                .accessibilityLabel(tr(.cancel))
                .axID(AXID.dialog("options", "close"))
            }
            .padding(.horizontal, 18)
            .frame(height: 44)
            .hairline(.bottom)

            // Body: Left sidebar + Right content
            HStack(spacing: 0) {
                sidebar
                detailPane
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Footer: OK (accentBrand) + Cancel
            HStack(spacing: 10) {
                if let message {
                    Text(message)
                        .font(DS.Typeface.bodySmall)
                        .foregroundStyle(DS.Palette.danger)
                        .lineLimit(2)
                }
                Spacer()
                Button(tr(.ok)) {
                    if let refusal = onCommit(options) {
                        message = refusal
                    } else {
                        onCancel()
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .axID(AXID.dialog("options", "default"))

                Button(tr(.cancel), role: .cancel, action: onCancel)
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                    .axID(AXID.dialog("options", "cancel"))
            }
            .padding(.horizontal, 18)
            .frame(height: 48)
            .hairline(.top)
        }
        .frame(width: 770, height: 600)
        .background(DS.Palette.canvas)
    }

    private var sidebar: some View {
        Group {
            if isSnapshotRender {
                sidebarList
                    .frame(maxHeight: .infinity, alignment: .top)
                    .clipped()
            } else {
                ScrollView {
                    sidebarList
                }
            }
        }
        .frame(width: 252)
        .background(DS.Palette.chrome)
        .hairline(.trailing)
    }

    private var sidebarList: some View {
        VStack(alignment: .leading, spacing: 1) {
            sectionHeader(bi("TOÀN CỤC", "GLOBAL"))
            ForEach(OptionsSection.global) { section in
                sidebarRow(section)
            }
            sectionHeader(bi("TỆP HIỆN TẠI", "CURRENT FILE"))
                .padding(.top, 6)
            ForEach(OptionsSection.currentFile) { section in
                sidebarRow(section)
            }
        }
        .padding(.vertical, 8)
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(DS.Palette.secondaryLabel)
            .padding(.horizontal, 14)
            .padding(.vertical, 2)
    }

    private func sidebarRow(_ section: OptionsSection) -> some View {
        let selected = selectedSectionID == section.id
        return Button {
            if section.available { selectedSectionID = section.id }
        } label: {
            Text(section.title.localized)
                .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                .foregroundStyle(section.available ? DS.Palette.label : DS.Palette.tertiaryLabel)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .frame(height: 20)
                .background(selected ? DS.Palette.selectionSoft : .clear)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).biHover(.row)
        .disabled(!section.available)
        .opacity(section.available ? 1 : 0.55)
        .help(section.available ? section.title.localized : bi("Mục này chưa hỗ trợ trên BI Pro.", "Not supported in BI Pro yet."))
        .accessibilityLabel(section.title.localized)
        .axID(AXID.optionsSection(section.id))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var detailPane: some View {
        Group {
            if isSnapshotRender {
                detailContent
                    .frame(maxHeight: .infinity, alignment: .top)
                    .clipped()
            } else {
                ScrollView {
                    detailContent
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private var detailContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            switch selectedSectionID {
            case "global.pqEditor":
                pqEditorSettingsContent
            case "global.directQuery":
                directQuerySettingsContent
            case "global.pythonScripting":
                scriptSettingsContent(language: .python)
            case "global.rScripting":
                scriptSettingsContent(language: .r)
            case "global.security":
                securitySettingsContent
            case "global.saveRecover", "file.autoRecovery":
                autoRecoverySettingsContent
            case "global.regional":
                regionalSettingsContent
            case "file.regional":
                fileRegionalSettingsContent
            case "file.queryReduction":
                queryReductionSettingsContent
            case "global.reportSettings", "file.reportSettings":
                reportSettingsContent
            default:
                dataLoadContent
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var directQuerySettingsContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            optionGroup("DirectQuery") {
                HStack(spacing: 10) {
                    Text(bi("Số dòng tối đa mỗi truy vấn:", "Max rows per query:"))
                        .font(.system(size: 12))
                    Picker("", selection: Binding(get: { preferences.directQueryMaxRows }, set: { preferences.directQueryMaxRows = $0 })) {
                        Text("10,000").tag(10_000)
                        Text("100,000").tag(100_000)
                        Text("500,000").tag(500_000)
                        Text("1,000,000").tag(1_000_000)
                    }
                    .labelsHidden()
                    .frame(width: 120)
                }
                HStack(spacing: 10) {
                    Text(bi("Thời gian chờ tối đa (giây):", "Query timeout (seconds):"))
                        .font(.system(size: 12))
                    Stepper(value: Binding(get: { preferences.directQueryTimeoutSeconds }, set: { preferences.directQueryTimeoutSeconds = $0 }), in: 5...600, step: 5) {
                        Text("\(preferences.directQueryTimeoutSeconds) s").monospacedDigit()
                    }
                }
                HStack(spacing: 10) {
                    Text(bi("Số kết nối song song tối đa:", "Max parallel connections:"))
                        .font(.system(size: 12))
                    Stepper(value: Binding(get: { preferences.directQueryMaxConnections }, set: { preferences.directQueryMaxConnections = $0 }), in: 1...20) {
                        Text("\(preferences.directQueryMaxConnections)").monospacedDigit()
                    }
                }
            }
        }
    }

    private var pqEditorSettingsContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            optionGroup(bi("Trình soạn thảo Power Query", "Power Query Editor")) {
                HStack(spacing: 10) {
                    Text(bi("Cỡ chữ công thức:", "Formula font size:"))
                        .font(.system(size: 12))
                    Picker("", selection: Binding(get: { Int(preferences.pqEditorFontSize) }, set: { preferences.pqEditorFontSize = Double($0) })) {
                        ForEach([11, 12, 13, 14, 15, 16, 18], id: \.self) { sz in
                            Text("\(sz) pt").tag(sz)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 90)
                }
                checkboxRow(title: bi("Hiển thị khoảng trắng trong lưới xem trước", "Show whitespace in preview grid"),
                            isOn: Binding(get: { preferences.pqEditorShowWhitespace }, set: { preferences.pqEditorShowWhitespace = $0 }),
                            disabled: false)
                HStack(spacing: 10) {
                    Text(bi("Số dòng xem trước mặc định:", "Default preview row limit:"))
                        .font(.system(size: 12))
                    Picker("", selection: Binding(get: { preferences.pqPreviewRowLimit }, set: { preferences.pqPreviewRowLimit = $0 })) {
                        Text("200").tag(200)
                        Text("500").tag(500)
                        Text("1000").tag(1000)
                    }
                    .labelsHidden()
                    .frame(width: 100)
                }
            }
        }
    }

    private func scriptSettingsContent(language: MScriptLanguage) -> some View {
        let isPython = language == .python
        let binding = Binding<String>(
            get: { isPython ? preferences.pythonInterpreterPath : preferences.rInterpreterPath },
            set: { if isPython { preferences.pythonInterpreterPath = $0 } else { preferences.rInterpreterPath = $0 } }
        )
        let probe = isPython ? pythonProbeResult : rProbeResult
        return VStack(alignment: .leading, spacing: 16) {
            optionGroup(isPython ? bi("Trình thông dịch Python", "Python interpreter") : bi("Trình thông dịch R", "R interpreter")) {
                Text(bi(
                    "Để trống để BI Pro tự tìm trình thông dịch hệ thống (`/usr/bin/env \(isPython ? "python3" : "Rscript")`), hoặc nhập đường dẫn tuyệt đối (Homebrew / Conda / venv).",
                    "Leave blank to auto-detect via `/usr/bin/env \(isPython ? "python3" : "Rscript")`, or specify an absolute path (Homebrew / Conda / venv)."
                ))
                .font(DS.Typeface.bodySmall)
                .foregroundStyle(DS.Palette.secondaryLabel)

                HStack(spacing: 8) {
                    TextField(isPython ? "/opt/homebrew/bin/python3" : "/usr/local/bin/Rscript", text: binding)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                    Button(bi("Kiểm tra", "Test")) {
                        let res = ScriptMExecutor.probeInterpreter(language: language, customPath: binding.wrappedValue)
                        let text: String
                        switch res {
                        case .success(let ver): text = "✓ \(ver)"
                        case .failure(let err): text = "✗ \(err.localizedDescription)"
                        }
                        if isPython { pythonProbeResult = text } else { rProbeResult = text }
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
                if let probe {
                    Text(probe)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(probe.hasPrefix("✓") ? DS.Palette.success : DS.Palette.danger)
                }
            }
        }
    }

    private var securitySettingsContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            optionGroup(bi("Thực thi kịch bản Python / R", "Python / R script execution")) {
                Button { preferences.scriptTrustPolicy = .promptPerSession } label: {
                    radioRow(bi("Hỏi xác nhận tin cậy cho mỗi phiên (khuyên dùng)", "Prompt to trust scripts per session (recommended)"),
                             selected: preferences.scriptTrustPolicy == .promptPerSession)
                }
                .buttonStyle(.plain).biHover()
                Button { preferences.scriptTrustPolicy = .alwaysBlock } label: {
                    radioRow(bi("Luôn chặn thực thi kịch bản cục bộ", "Always block local script execution"),
                             selected: preferences.scriptTrustPolicy == .alwaysBlock)
                }
                .buttonStyle(.plain).biHover()
            }
            optionGroup(bi("Kết nối cơ sở dữ liệu nội bộ", "Local database connections")) {
                checkboxRow(title: bi("Cho phép chứng chỉ TLS tự ký cho máy chủ PostgreSQL / MySQL / SQL Server nội bộ",
                                      "Allow self-signed TLS certificates for local PostgreSQL / MySQL / SQL Server hosts"),
                            isOn: Binding(get: { preferences.allowSelfSignedDatabaseTLS }, set: { preferences.allowSelfSignedDatabaseTLS = $0 }),
                            disabled: false)
            }
        }
    }

    private var autoRecoverySettingsContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            optionGroup(bi("Tự động lưu bản khôi phục", "Auto recovery")) {
                checkboxRow(title: bi("Tự động sao lưu định kỳ khi tài liệu có thay đổi chưa lưu",
                                      "Automatically save recovery snapshots when document has unsaved changes"),
                            isOn: Binding(get: { preferences.autoRecoveryEnabled }, set: { preferences.autoRecoveryEnabled = $0 }),
                            disabled: false)
                HStack(spacing: 10) {
                    Text(bi("Chu kỳ lưu:", "Save interval:"))
                        .font(.system(size: 12))
                    Picker("", selection: Binding(get: { preferences.autoRecoveryIntervalMinutes }, set: { preferences.autoRecoveryIntervalMinutes = $0 })) {
                        Text(bi("1 phút", "1 minute")).tag(1)
                        Text(bi("5 phút", "5 minutes")).tag(5)
                        Text(bi("10 phút", "10 minutes")).tag(10)
                    }
                    .labelsHidden()
                    .frame(width: 120)
                    .disabled(!preferences.autoRecoveryEnabled)
                }
                Text(bi("Thư mục lưu: ~/Library/Application Support/BIPro/AutoRecovery (không chứa mật khẩu).",
                        "Location: ~/Library/Application Support/BIPro/AutoRecovery (no credentials stored)."))
                    .font(DS.Typeface.bodySmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
            }
        }
    }

    private var fileRegionalSettingsContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            optionGroup(bi("Định dạng vùng cho tệp hiện tại", "Locale for current file")) {
                ForEach([("", bi("Theo hệ thống", "System default")), ("vi-VN", "Tiếng Việt (vi-VN)"), ("en-US", "English (en-US)")], id: \.0) { code, label in
                    Button { preferences.fileLocaleIdentifier = code } label: {
                        radioRow(label, selected: preferences.fileLocaleIdentifier == code)
                    }
                    .buttonStyle(.plain).biHover()
                }
            }
        }
    }

    private var queryReductionSettingsContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            optionGroup(bi("Giảm truy vấn cho mô hình lớn", "Query reduction for large models")) {
                checkboxRow(title: bi("Tạm dừng truy vấn visual mặc định khi mở chế độ Sửa",
                                      "Pause visual queries by default when editing"),
                            isOn: Binding(get: { preferences.queryReductionPauseVisuals }, set: { preferences.queryReductionPauseVisuals = $0 }),
                            disabled: false)
                checkboxRow(title: bi("Thêm nút «Áp dụng mọi slicer» khi tạo trang nhiều slicer",
                                      "Add an «Apply all slicers» button on multi-slicer pages"),
                            isOn: Binding(get: { preferences.queryReductionApplyAllSlicers }, set: { preferences.queryReductionApplyAllSlicers = $0 }),
                            disabled: false)
            }
        }
    }

    private var dataLoadContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            optionGroup(bi("Phát hiện kiểu dữ liệu", "Type Detection")) {
                radioRow(bi("Phát hiện kiểu cột và tiêu đề theo cài đặt từng tệp",
                            "Detect column types and headers for unstructured sources according to each file's setting"), selected: true)
            }

            optionGroup(bi("Dữ liệu nền", "Background Data")) {
                radioRow(bi("Cho phép tải bản xem trước dữ liệu trong nền theo từng tệp",
                            "Allow data previews to download in the background according to each file's setting"), selected: true)
            }

            optionGroup(bi("Trí tuệ thời gian", "Time intelligence")) {
                checkboxRow(title: tr(.autoDateTimeLabel), isOn: $options.autoDateTime, disabled: autoDateTimeBlocker != nil)
                if let autoDateTimeBlocker {
                    Text(autoDateTimeBlocker)
                        .font(DS.Typeface.bodySmall)
                        .foregroundStyle(DS.Palette.secondaryLabel)
                }
            }

            optionGroup(bi("Quan hệ", "Relationships")) {
                checkboxRow(title: tr(.autoDetectRelLabel), isOn: $options.autodetectRelationships, disabled: false)
            }

            optionGroup(bi("Hành vi DAX", "DAX Behavior")) {
                checkboxRow(title: bi("Đặt ValueFilterBehavior thành Independent cho tệp mới",
                                      "Set ValueFilterBehavior to Independent for new files"),
                            isOn: .constant(true), disabled: true)
            }
        }
    }

    private var regionalSettingsContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            optionGroup(bi("Ngôn ngữ giao diện", "Application language")) {
                ForEach(AppLanguage.allCases) { lang in
                    let label = switch lang {
                    case .system: bi("Theo hệ thống", "System default")
                    case .vi: "Tiếng Việt"
                    case .en: "English"
                    }
                    Button { preferences.language = lang } label: {
                        radioRow(label, selected: preferences.language == lang)
                    }
                    .buttonStyle(.plain).biHover()
                }
            }
        }
    }

    private var reportSettingsContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            optionGroup(bi("Chế độ hiển thị", "Appearance")) {
                ForEach(AppAppearance.allCases) { item in
                    let label = switch item {
                    case .system: bi("Theo hệ thống", "System")
                    case .light: bi("Sáng", "Light")
                    case .dark: bi("Tối", "Dark")
                    }
                    Button { preferences.appearance = item } label: {
                        radioRow(label, selected: preferences.appearance == item)
                    }
                    .buttonStyle(.plain).biHover()
                }
            }

            optionGroup(bi("Bố cục báo cáo", "Report canvas")) {
                checkboxRow(title: bi("Bám lưới khi kéo visual", "Snap visuals to grid"),
                            isOn: Binding(get: { preferences.snapToGrid }, set: { preferences.snapToGrid = $0 }),
                            disabled: false)
                checkboxRow(title: bi("Mở báo cáo ở chế độ chỉ xem theo mặc định", "Open reports in View-only mode by default"),
                            isOn: Binding(get: { preferences.viewOnlyDefault }, set: { preferences.viewOnlyDefault = $0 }),
                            disabled: false)
            }
        }
    }

    private func optionGroup(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(DS.Palette.label)
            content()
        }
    }

    private func radioRow(_ title: String, selected: Bool) -> some View {
        HStack(spacing: 8) {
            Circle()
                .strokeBorder(selected ? DS.Palette.accentBrand : DS.Palette.checkboxBorder, lineWidth: 1.5)
                .frame(width: 14, height: 14)
                .overlay {
                    if selected {
                        Circle().fill(DS.Palette.accentBrand).frame(width: 7, height: 7)
                    }
                }
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(DS.Palette.label)
        }
    }

    private func checkboxRow(title: String, isOn: Binding<Bool>, disabled: Bool) -> some View {
        Button {
            if !disabled { isOn.wrappedValue.toggle() }
        } label: {
            HStack(spacing: 8) {
                CheckboxMark(isOn: isOn.wrappedValue)
                Text(title)
                    .font(.system(size: 12))
                    .foregroundStyle(disabled ? DS.Palette.tertiaryLabel : DS.Palette.label)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).biHover()
        .disabled(disabled)
        .opacity(disabled ? 0.6 : 1)
    }
}
