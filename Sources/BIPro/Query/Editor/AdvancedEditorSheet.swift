import SwiftUI

struct AdvancedEditorContent: View {
    let queryName: String
    @State private var model: AdvancedEditorModel
    var scrollable: Bool = true
    let onApply: (String) -> String?
    let onCancel: () -> Void

    init(
        queryName: String,
        initialSource: String,
        scrollable: Bool = true,
        onApply: @escaping (String) -> String?,
        onCancel: @escaping () -> Void
    ) {
        self.queryName = queryName
        self._model = State(initialValue: AdvancedEditorModel(initialSource: initialSource))
        self.scrollable = scrollable
        self.onApply = onApply
        self.onCancel = onCancel
    }

    private var sourceBinding: Binding<String> {
        Binding(
            get: { model.sourceText },
            set: { model.updateSource($0) }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: "curlybraces")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DS.Palette.accent)

                Text(bi("Trình soạn thảo nâng cao — \(queryName)", "Advanced editor — \(queryName)"))
                    .font(DS.Typeface.headlineMedium)
                    .foregroundStyle(DS.Palette.label)
                    .lineLimit(1)

                Spacer()
            }
            .padding(.horizontal, 16)
            .frame(height: 44)
            .background(DS.Palette.chrome)
            .hairline(.bottom)

            // Editor body
            Group {
                if scrollable {
                    PlainCodeEditor(text: sourceBinding, fontSize: 12, syntaxHighlightM: true)
                        .padding(12)
                } else {
                    // Non-scrollable for ImageRenderer
                    Text(model.sourceText)
                        .font(DS.Typeface.monoMedium)
                        .foregroundStyle(DS.Palette.label)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(12)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DS.Palette.canvas)

            // Status bar
            HStack(spacing: 6) {
                if model.showsNoSyntaxErrorsBadge {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(DS.Palette.success)
                    Text(bi("Không có lỗi cú pháp", "No syntax errors"))
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.success)
                        .axID(AXID.pqAdvanced("status"))
                } else if let error = model.displayedError {
                    let isEmpty = model.applyError == nil && model.status == .empty
                    Image(systemName: isEmpty ? "info.circle.fill" : "exclamationmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(isEmpty ? DS.Palette.warning : DS.Palette.danger)
                    Text(error)
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(isEmpty ? DS.Palette.warning : DS.Palette.danger)
                        .lineLimit(2)
                        .axID(AXID.pqAdvanced("status"))
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .frame(height: 30)
            .background(DS.Palette.chrome)
            .hairline(.top)

            // Footer Actions
            HStack(spacing: 10) {
                Spacer()

                Button(bi("Huỷ", "Cancel")) {
                    onCancel()
                }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
                .axID(AXID.pqAdvanced("cancel"))

                Button(bi("Xong", "Done")) {
                    _ = model.validateNow()
                    if let err = onApply(model.sourceText) {
                        model.applyError = err
                    } else {
                        model.applyError = nil
                        onCancel()
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .axID(AXID.pqAdvanced("done"))
            }
            .padding(.horizontal, 16)
            .frame(height: 48)
            .background(DS.Palette.canvas)
            .hairline(.top)
        }
        .frame(width: 760, height: 520)
        .background(DS.Palette.canvas)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.tile))
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.tile).strokeBorder(DS.Palette.separator))
    }
}

struct AdvancedEditorSheet: View {
    let state: QueryEditorState
    var scrollable: Bool = true
    let onClose: () -> Void

    var body: some View {
        AdvancedEditorContent(
            queryName: state.selectedQuery?.name ?? "",
            initialSource: state.advancedSource,
            scrollable: scrollable,
            onApply: { text in
                state.applyAdvancedSource(text)
            },
            onCancel: onClose
        )
    }
}
