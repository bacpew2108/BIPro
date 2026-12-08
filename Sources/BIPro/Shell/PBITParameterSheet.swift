// Đợt 022 (T051–T053, research R4, R12): mở mẫu `.pbit` như Desktop 2.160 (QUAN-SAT §3.3, ảnh `vm/06-pbit-parameter-prompt.png`).
// Cửa sổ của mẫu chỉ hiện hộp hỏi tham số: tiêu đề là tên mẫu, mỗi tham số một dòng (nhãn + ⓘ mô tả), danh sách chọn khi có `List`,
// ô nhập theo kiểu cho tham số khác, nút Load và Cancel. Load tiêm giá trị, dựng mô hình bằng `ModelBuilder` (chạy truy vấn M của mẫu)
// rồi mở tài liệu mới chưa đặt tên (lần lưu đầu hỏi nơi lưu, FR-018) và đóng cửa sổ mẫu.

import AppKit
import Foundation
import PBIXKit
import SwiftUI

/// Nạp mẫu: tiêm tham số → định nghĩa mô hình → `ModelBuilder` → tệp trong thư mục tài liệu mới.
@MainActor
enum PBITTemplateLoader {
    struct Loaded {
        var url: URL
        var tableErrors: [String: String]
        var warnings: [String]
    }

    /// Ném `PBITParameterError` khi tham số thiếu hoặc sai kiểu (không dựng gì).
    static func load(_ package: PBITPackage, values: [String: String], progress: RefreshProgressState?) async throws -> Loaded {
        let schema = try PBITParameterInjector.inject(values: values, specs: package.parameters, into: package.dataModelSchemaJSON)
        let definition = try ModelDefinition(tomJSON: schema)
        let parts = package.reportParts.filter { $0.key.hasPrefix("Report/") || $0.key == "DiagramLayout" }
        let built = try await ModelBuilder.build(definition, reportParts: parts, progress: progress)
        let url = try UntitledDocuments.create(data: built.data)
        return Loaded(url: url, tableErrors: built.tableErrors, warnings: built.warnings)
    }
}

/// Nội dung cửa sổ tài liệu `.pbit`.
struct PBITTemplateWindow: View {
    let templateURL: URL?
    let package: PBITPackage?
    let readError: String?

    @State private var window: NSWindow?
    @State private var progress: RefreshProgressState?
    @State private var parameterError: PBITParameterError?
    @State private var loadError: String?

    var body: some View {
        Group {
            if let package {
                PBITParameterSheet(
                    templateName: templateURL?.deletingPathExtension().lastPathComponent ?? tr(.untitledDocument),
                    parameters: package.parameters,
                    isLoading: progress != nil,
                    parameterError: parameterError,
                    loadError: loadError,
                    onLoad: { load(package, values: $0) },
                    onCancel: { window?.close() }
                )
            } else {
                VStack(spacing: 12) {
                    Text(bi("Không mở được mẫu .pbit", "Couldn't open the .pbit template")).font(DS.Typeface.headlineMedium)
                    Text(readError ?? "").font(DS.Typeface.bodySmall).foregroundStyle(DS.Palette.secondaryLabel)
                    Button(bi("Đóng", "Close")) { window?.close() }.buttonStyle(SecondaryButtonStyle())
                }
                .padding(24)
            }
        }
        .background(WindowCapture { window = $0 })
        .onAppear { DocumentOpenTracker.markOpened() }
    }

    private func load(_ package: PBITPackage, values: [String: String]) {
        parameterError = nil
        loadError = nil
        do {
            _ = try PBITParameterInjector.inject(values: values, specs: package.parameters, into: package.dataModelSchemaJSON)
        } catch let error as PBITParameterError {
            parameterError = error
            return
        } catch {
            loadError = "\(error)"
            return
        }
        let state = RefreshProgressState()
        progress = state
        Task { @MainActor in
            defer { progress = nil }
            do {
                let loaded = try await PBITTemplateLoader.load(package, values: values, progress: state)
                if !loaded.tableErrors.isEmpty || !loaded.warnings.isEmpty {
                    let lines = loaded.tableErrors.sorted { $0.key < $1.key }.map { "• \($0.key): \($0.value)" } + loaded.warnings.map { "• \($0)" }
                    _ = Alerts.ask(bi("Một số bảng không nạp được", "Some tables couldn't be loaded"), lines.joined(separator: "\n"),
                                   buttons: [tr(.close)], style: .warning)
                }
                NSDocumentController.shared.openDocument(withContentsOf: loaded.url, display: true) { _, _, _ in }
                window?.close()
            } catch {
                loadError = (error as? ModelBuilder.BuildError)?.description ?? "\(error)"
            }
        }
    }
}

/// Hộp hỏi tham số của mẫu.
struct PBITParameterSheet: View {
    let templateName: String
    let parameters: [PBITParameterSpec]
    var isLoading = false
    var parameterError: PBITParameterError?
    var loadError: String?
    let onLoad: ([String: String]) -> Void
    let onCancel: () -> Void

    @State private var values: [String: String]

    init(templateName: String, parameters: [PBITParameterSpec], isLoading: Bool = false, parameterError: PBITParameterError? = nil,
         loadError: String? = nil, onLoad: @escaping ([String: String]) -> Void, onCancel: @escaping () -> Void) {
        self.templateName = templateName
        self.parameters = parameters
        self.isLoading = isLoading
        self.parameterError = parameterError
        self.loadError = loadError
        self.onLoad = onLoad
        self.onCancel = onCancel
        _values = State(initialValue: Dictionary(uniqueKeysWithValues: parameters.map { ($0.name, $0.defaultValue ?? "") }))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(templateName)
                .font(DS.Typeface.headlineMedium)
                .foregroundStyle(DS.Palette.label)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(parameters) { param in row(param) }
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: 360)

            if let loadError {
                Text(loadError).font(DS.Typeface.labelSmall).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 10) {
                if isLoading { ProgressView().controlSize(.small) }
                Spacer()
                Button(bi("Tải", "Load")) { onLoad(values) }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .disabled(isLoading)
                    .axID(AXID.pbitParameterLoad)
                Button(bi("Huỷ", "Cancel")) { onCancel() }
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                    .disabled(isLoading)
                    .axID(AXID.pbitParameterCancel)
            }
        }
        .padding(24)
        .frame(width: 520)
        .background(DS.Palette.canvas)
        .axContainerID(AXID.pbitParameterPrompt)
    }

    @ViewBuilder
    private func row(_ param: PBITParameterSpec) -> some View {
        let error = message(for: param)
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(param.name).font(DS.Typeface.label).foregroundStyle(DS.Palette.label)
                if let description = param.description, !description.isEmpty {
                    Image(systemName: "info.circle")
                        .font(.system(size: 11))
                        .foregroundStyle(DS.Palette.secondaryLabel)
                        .help(description)
                        .accessibilityLabel(description)
                }
            }
            Group {
                if let options = param.allowedValues, !options.isEmpty {
                    Picker("", selection: binding(param)) {
                        if !param.isRequired || !options.contains(values[param.name] ?? "") { Text("").tag("") }
                        ForEach(options, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                } else {
                    TextField(placeholder(param.type), text: binding(param))
                        .textFieldStyle(.roundedBorder)
                }
            }
            .frame(width: 300)
            .disabled(isLoading)
            .axID(AXID.pbitParameter(param.name))
            if let error {
                Text(error).font(DS.Typeface.labelSmall).foregroundStyle(.red)
            }
        }
    }

    private func binding(_ param: PBITParameterSpec) -> Binding<String> {
        Binding(get: { values[param.name] ?? "" }, set: { values[param.name] = $0 })
    }

    private func message(for param: PBITParameterSpec) -> String? {
        switch parameterError {
        case .missing(let name) where name == param.name: bi("Cần nhập giá trị.", "A value is required.")
        case .invalid(let name, let type) where name == param.name:
            bi("Giá trị không đúng kiểu \(type.rawValue).", "The value isn't a valid \(type.rawValue).")
        default: nil
        }
    }

    private func placeholder(_ type: MParamType) -> String {
        switch type {
        case .date: "yyyy-MM-dd"
        case .dateTime: "yyyy-MM-dd HH:mm:ss"
        case .dateTimeZone: "yyyy-MM-dd HH:mm:ss +hh:mm"
        case .time: "HH:mm:ss"
        case .logical: "true / false"
        default: ""
        }
    }
}

/// Lấy `NSWindow` chứa view (đóng cửa sổ mẫu sau Load/Cancel).
struct WindowCapture: NSViewRepresentable {
    let onWindow: (NSWindow) -> Void
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async { [weak view] in if let window = view?.window { onWindow(window) } }
    }
}
