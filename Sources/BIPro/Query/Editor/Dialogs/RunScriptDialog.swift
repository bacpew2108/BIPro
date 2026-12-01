// Phase O Nhóm 1 (O1-05): Hộp thoại soạn thảo & xác nhận tin cậy cho `Run Python script` / `Run R script` trong Power Query Editor.
import MEngine
import SwiftUI

struct RunScriptDialog: View {
    let language: MScriptLanguage
    let onCommit: (String) -> Void
    let onCancel: () -> Void

    @State private var script: String
    @State private var trustedForSession: Bool = true

    init(language: MScriptLanguage, initialScript: String? = nil, onCommit: @escaping (String) -> Void, onCancel: @escaping () -> Void) {
        self.language = language
        self.onCommit = onCommit
        self.onCancel = onCancel
        let defaultText: String = switch language {
        case .python:
            """
            # 'dataset' chứa bảng dữ liệu đầu vào của bước trước
            output = dataset
            """
        case .r:
            """
            # 'dataset' chứa data.frame dữ liệu đầu vào của bước trước
            output <- dataset
            """
        }
        _script = State(initialValue: initialScript ?? defaultText)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: language == .python ? "p.square.fill" : "r.square.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(DS.Palette.accentBrand)
                Text(language == .python
                     ? bi("Chạy mã Python", "Run Python script")
                     : bi("Chạy mã R", "Run R script"))
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
            }

            Text(bi(
                "Biến `dataset` chứa dữ liệu từ bước trước. Mọi bảng (DataFrame / data.frame) tạo trong mã sẽ được trả về dưới dạng bảng `[Name, Value]`.",
                "The `dataset` variable holds the previous step's data. All resulting DataFrames / data.frames are returned as a `[Name, Value]` table."
            ))
            .font(.system(size: 12))
            .foregroundStyle(.secondary)

            TextEditor(text: $script)
                .font(.system(size: 12.5, design: .monospaced))
                .frame(minHeight: 180)
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 6).fill(DS.Palette.canvas))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(DS.Palette.separator, lineWidth: 1))
                .axID(AXID.pqRunScript("editor"))

            Toggle(isOn: $trustedForSession) {
                Text(bi(
                    "Tin cậy và cho phép chạy cục bộ mã \(language.rawValue) này trong phiên hiện tại (giới hạn 15 giây)",
                    "Trust and allow running this local \(language.rawValue) script for the current session (15s timeout)"
                ))
                .font(.system(size: 12))
            }
            .toggleStyle(.checkbox)
            .axID(AXID.pqRunScript("trustConfirm"))

            HStack {
                Spacer()
                Button(bi("Huỷ", "Cancel")) { onCancel() }
                    .keyboardShortcut(.cancelAction)
                    .axID(AXID.dialog("runScript", "cancel"))
                Button(bi("Chạy & Chèn bước", "Run & Insert Step")) {
                    if trustedForSession {
                        MScriptRuntimeConfig.shared.trust(language: language, script: script)
                    }
                    onCommit(script)
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .axID(AXID.pqRunScript("ok"))
            }
        }
        .padding(18)
        .frame(width: 540)
    }
}
