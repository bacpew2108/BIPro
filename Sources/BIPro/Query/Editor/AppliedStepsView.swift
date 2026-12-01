import Connectors
import MEngine
import SwiftUI

/// Nhãn hiển thị cho bước trong Applied Steps (B-F9): bước điều hướng đi vào một phần tử (`prev{…}[…]`) hiện "Navigation" như Desktop,
/// giữ nguyên tên binding M ở `step.name`. Bước khác hiện tên của nó, gồm các bước JSON cũng mang `kind == "navigation"`
/// (`Converted to Table`, `Expanded …`). Đổi tên bước thì `kind` không còn là điều hướng.
public enum AppliedStepsDisplay {
    public static func stepTitle(for step: QueryStep) -> String {
        guard step.kind == StepKind.navigation,
              case .fieldAccess(.itemAccess, _, _)? = try? MParser.parse(step.expression) else { return step.name }
        return "Navigation"
    }
}

struct AppliedStepsView: View {
    let state: QueryEditorState
    let existingTableNames: Set<String>
    var scrollable: Bool = true
    /// Phase J: ✕ đóng khung Query Settings (mở lại ở tab View), như Power BI.
    var onClose: () -> Void = {}
    /// B-F1: thông báo người dùng vừa bấm trong khung Applied Steps để bỏ tiêu điểm lưới.
    var onInteract: () -> Void = {}
    /// Phase K1-02: mở hộp Query Properties ("All Properties").
    var onOpenQueryProperties: () -> Void = {}
    /// Phase K1-03 / K1-04: bấm bánh răng sửa bước hoặc chèn bước cần tiêu điểm thanh công thức.
    var onEditStep: (_ index: Int, _ command: StepCommand) -> Void = { _, _ in }
    var onFocusFormulaBar: () -> Void = {}

    @State private var queryNameText: String = ""
    /// Truy vấn mà chữ trong ô tên được lấy ra, và truy vấn có bước đang đổi tên: ô chữ ghi trễ không được áp sang truy vấn khác.
    @State private var queryNameID: UUID? = nil
    @State private var renamingStepQueryID: UUID? = nil
    @State private var queryNameError: String? = nil
    @State private var noticeMessage: String? = nil
    @State private var renamingStepIndex: Int? = nil
    @State private var stepRenameText: String = ""
    /// Lưới Enter Data đang sửa qua bánh răng bước Source (T028); nil khi hộp đóng.
    @State private var editingEnterData: EnterDataTable?
    /// Phase K1-03: hộp Step Properties, Extract Previous, xác nhận xoá bước có bước sau phụ thuộc.
    private enum PendingDeleteReason: Equatable {
        case dependentSteps
        case savedSourceStep
    }

    @State private var stepPropertiesIndex: Int? = nil
    @State private var extractPreviousIndex: Int? = nil
    @State private var pendingDeleteStepIndex: Int? = nil
    @State private var pendingDeleteReason: PendingDeleteReason = .dependentSteps
    @State private var hoveredStepID: UUID? = nil
    @State private var nativeQuerySheetInfo: (stepName: String, dialect: SQLDialect, sql: String)? = nil

    private var currentQuery: QueryModel? {
        state.selectedQuery
    }

    private var foldingAnalysis: SQLFoldingAnalysis? {
        guard let query = currentQuery else { return nil }
        return SQLFoldingEngine.analyze(steps: query.steps.map { ($0.name, $0.expression) })
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .hairline(.bottom)

            if let notice = noticeMessage {
                noticeStrip(message: notice)
                    .hairline(.bottom)
            }

            Group {
                if scrollable {
                    ScrollView(.vertical) {
                        contentBody
                    }
                } else {
                    contentBody
                        .frame(maxHeight: .infinity, alignment: .top)
                }
            }

            footerActions
                .hairline(.top)
        }
        .frame(width: 220)
        .background(
            DS.Palette.chrome
                .onTapGesture {   // biHover-exempt: vùng trống khung bước, bỏ tiêu điểm lưới
                    onInteract()
                }
        )
        .sheet(isPresented: Binding(get: { editingEnterData != nil }, set: { if !$0 { editingEnterData = nil } })) {
            if let table = editingEnterData {
                EnterDataView(table: table, mode: .edit, onCommit: { edited in
                    if let reason = state.setEnterData(edited) { return reason }
                    editingEnterData = nil
                    return nil
                }, onCancel: { editingEnterData = nil })
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
                .interactiveDismissDisabled()
            }
        }
        .sheet(isPresented: Binding(get: { stepPropertiesIndex != nil }, set: { if !$0 { stepPropertiesIndex = nil } })) {
            if let idx = stepPropertiesIndex, let query = currentQuery, query.steps.indices.contains(idx) {
                StepPropertiesDialog(step: query.steps[idx], onCommit: { newName, newDesc in
                    if newName != query.steps[idx].name, let err = state.renameStep(at: idx, to: newName) {
                        return err
                    }
                    if let err = state.setStepDescription(at: idx, to: newDesc) {
                        return err
                    }
                    stepPropertiesIndex = nil
                    return nil
                }, onCancel: { stepPropertiesIndex = nil })
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
            }
        }
        .sheet(isPresented: Binding(get: { extractPreviousIndex != nil }, set: { if !$0 { extractPreviousIndex = nil } })) {
            if let idx = extractPreviousIndex, let query = currentQuery {
                ExtractPreviousDialog(suggestedName: "\(query.name) (Base)", onCommit: { newName in
                    switch state.extractPrevious(before: idx, name: newName) {
                    case .success:
                        extractPreviousIndex = nil
                        noticeMessage = nil
                        return nil
                    case .failure(.rejected(let msg)):
                        return msg
                    case .failure(.hasDependents(let deps)):
                        return deps.joined(separator: ", ")
                    }
                }, onCancel: { extractPreviousIndex = nil })
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
            }
        }
        .sheet(isPresented: Binding(get: { nativeQuerySheetInfo != nil }, set: { if !$0 { nativeQuerySheetInfo = nil } })) {
            if let info = nativeQuerySheetInfo {
                ViewNativeQuerySheet(stepName: info.stepName, dialect: info.dialect, sql: info.sql) {
                    nativeQuerySheetInfo = nil
                }
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
            }
        }
        .confirmationDialog(
            pendingDeleteReason == .savedSourceStep
                ? bi("Xoá bước đã lưu trong tệp?", "Delete step saved in the file?")
                : bi("Xoá bước đang được tham chiếu?", "Delete step referenced by subsequent steps?"),
            isPresented: Binding(get: { pendingDeleteStepIndex != nil }, set: { if !$0 { pendingDeleteStepIndex = nil } }),
            titleVisibility: .visible
        ) {
            Button(bi("Xoá", "Delete"), role: .destructive) {
                if let idx = pendingDeleteStepIndex {
                    pendingDeleteStepIndex = nil
                    noticeMessage = state.deleteStep(at: idx)
                }
            }
            Button(bi("Huỷ", "Cancel"), role: .cancel) {
                pendingDeleteStepIndex = nil
            }
        } message: {
            if pendingDeleteReason == .savedSourceStep {
                Text(bi("BI Pro đang dùng bảng đã lưu trong tệp. Xoá bước này buộc đọc lại nguồn dữ liệu gốc (nếu không tìm thấy tệp nguồn, bạn có thể bấm Hoàn tác để quay lại).",
                        "BI Pro is showing the table saved in the file. Deleting this step requires re-reading the original data source (if the source file isn't available, click Undo to go back)."))
            } else {
                Text(bi("Các bước phía sau có thể bị ảnh hưởng khi xoá bước này.", "Deleting this step may affect subsequent steps in this query."))
            }
        }
        .onAppear {
            syncQueryName()
        }
        .onChange(of: state.selectedQueryID) { _, _ in
            syncQueryName()
        }
        .onChange(of: currentQuery?.name) { _, _ in
            syncQueryName()
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text(bi("Cài đặt truy vấn", "Query Settings"))
                .font(DS.Typeface.headlineSmall)
                .foregroundStyle(DS.Palette.label)
                .lineLimit(1)

            Spacer()

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(DS.Palette.secondaryLabel)
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain).biHover()
            .help(bi("Đóng Query Settings", "Close Query Settings"))
            .accessibilityLabel(bi("Đóng Query Settings", "Close Query Settings"))
            .axID(AXID.pqSettingsClose)
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
    }

    private func noticeStrip(message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 11))
                .foregroundStyle(DS.Palette.danger)

            Text(message)
                .font(DS.Typeface.labelSmall)
                .foregroundStyle(DS.Palette.danger)
                .lineLimit(2)

            Spacer()

            Button {
                noticeMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(DS.Palette.secondaryLabel)
            }
            .buttonStyle(.plain).biHover()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(DS.Palette.danger.opacity(0.08))
    }

    private var contentBody: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Section 1: Thuộc tính
            VStack(alignment: .leading, spacing: 6) {
                Text(bi("THUỘC TÍNH", "PROPERTIES"))
                    .font(DS.Typeface.labelSmall)
                    .tracking(0.5)
                    .foregroundStyle(DS.Palette.tertiaryLabel)

                VStack(alignment: .leading, spacing: 4) {
                    Text(bi("Tên", "Name"))
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.secondaryLabel)

                    if !scrollable {
                        Text(queryNameText.isEmpty ? (currentQuery?.name ?? "") : queryNameText)
                            .font(DS.Typeface.body)
                            .foregroundStyle(DS.Palette.label)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(RoundedRectangle(cornerRadius: DS.Radius.control).fill(DS.Palette.canvas))
                            .overlay(RoundedRectangle(cornerRadius: DS.Radius.control).strokeBorder(DS.Palette.separator))
                    } else {
                        TextField("", text: $queryNameText, onCommit: {
                            commitQueryName()
                        })
                        .textFieldStyle(.plain)
                        .font(DS.Typeface.body)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: DS.Radius.control).fill(DS.Palette.canvas))
                        .overlay(RoundedRectangle(cornerRadius: DS.Radius.control).strokeBorder(DS.Palette.separator))
                    }

                    if let err = queryNameError {
                        Text(err)
                            .font(DS.Typeface.labelSmall)
                            .foregroundStyle(DS.Palette.danger)
                            .padding(.top, 1)
                    }
                }

                Button {
                    onInteract()
                    onOpenQueryProperties()
                } label: {
                    Text(bi("Tất cả thuộc tính", "All Properties"))
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.accent)
                }
                .buttonStyle(.plain).biHover()
                .accessibilityIdentifier("bipro.pq.settings.allProperties")
            }

            // Section 2: Các bước đã áp dụng
            VStack(alignment: .leading, spacing: 6) {
                Text(bi("CÁC BƯỚC ĐÃ ÁP DỤNG", "APPLIED STEPS"))
                    .font(DS.Typeface.labelSmall)
                    .tracking(0.5)
                    .foregroundStyle(DS.Palette.tertiaryLabel)

                if let query = currentQuery {
                    VStack(spacing: 2) {
                        ForEach(Array(query.steps.enumerated()), id: \.element.id) { idx, step in
                            stepRow(step: step, index: idx, stepCount: query.steps.count, editability: state.stepEditability(at: idx))
                        }
                    }
                }
            }
        }
        .padding(12)
    }

    private func stepRow(step: QueryStep, index: Int, stepCount: Int, editability: StepEditability) -> some View {
        let isSelected = index == state.selectedStepIndex
        let lockReason = StepEditabilityDisplay.lockReason(editability)
        let isLocked = lockReason != nil
        let canDelete = index > 0 && stepCount > 1 && !isLocked
        let showDeleteButton = canDelete && (isSelected || hoveredStepID == step.id)
        let error = state.stepErrors[step.name]

        return HStack(spacing: 6) {
            // Icon (bánh răng / khoá) — nằm độc lập, không nằm trong vùng onTapGesture của tên bước
            if let lockReason {
                Image(systemName: "lock.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(isSelected ? Color.white.opacity(0.8) : DS.Palette.tertiaryLabel)
                    .help(lockReason)
            } else if scrollable, let enterData = state.enterDataSource(at: index) {
                // Enter Data (VM-F11a, ảnh a7): bánh răng bước Source mở lại hộp "Tạo bảng" (OK / Huỷ, không có ô Tên).
                Button { editingEnterData = enterData } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 11))
                        .foregroundStyle(isSelected ? Color.white.opacity(0.85) : DS.Palette.accent)
                }
                .buttonStyle(.plain).biHover()
                .help(bi("Sửa bảng nhập tay", "Edit entered table"))
            } else if scrollable, let recognized = state.command(ofStep: index) {
                // Phase K1-04: bánh răng mở lại hộp thoại điền sẵn cho mọi bước nhận dạng được.
                Button {
                    onInteract()
                    state.selectStep(index)
                    onEditStep(index, recognized)
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 11))
                        .foregroundStyle(isSelected ? Color.white.opacity(0.9) : DS.Palette.accent)
                }
                .buttonStyle(.plain).biHover()
                .help(bi("Chỉnh sửa cài đặt bước", "Edit step settings"))
                .accessibilityIdentifier("bipro.pq.step.gear.\(index)")
            } else {
                Button {
                    onInteract()
                    state.selectStep(index)
                    onFocusFormulaBar()
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 11))
                        .foregroundStyle(isSelected ? Color.white.opacity(0.7) : DS.Palette.secondaryLabel)
                }
                .buttonStyle(.plain).biHover()
                .help(bi("Sửa công thức M của bước ở thanh công thức", "Edit step M formula in the formula bar"))
            }

            // Vùng tên bước + biểu tượng phụ: chỉ vùng này chọn bước để không tranh chấp cử chỉ với nút Xoá (X).
            HStack(spacing: 6) {
                if renamingStepIndex == index && scrollable {
                    TextField("", text: $stepRenameText, onCommit: {
                        commitStepRename(index: index)
                    })
                    .textFieldStyle(.plain)
                    .font(DS.Typeface.body)
                } else {
                    Text(AppliedStepsDisplay.stepTitle(for: step))
                        .font(isSelected ? DS.Typeface.headlineSmall : DS.Typeface.body)
                        .foregroundStyle(isSelected ? .white : DS.Palette.label)
                        .lineLimit(1)
                        .accessibilityIdentifier(AXID.pqStep(index))
                }

                Spacer(minLength: 4)

                // Phase P1-01: Chấm chỉ báo trạng thái SQL Query Folding
                if let folding = foldingAnalysis,
                   let status = folding.statuses.first(where: { $0.stepIndex == index }) {
                    Circle()
                        .fill(status.isFolded ? DS.Palette.success : DS.Palette.tertiaryLabel.opacity(0.6))
                        .frame(width: 6, height: 6)
                        .help(status.isFolded
                              ? bi("Query Folding: bước này được đẩy xuống SQL gốc", "Query Folding: this step folds to native SQL")
                              : bi("Đánh giá cục bộ (không fold xuống SQL)", "Evaluated locally (not folded to SQL)"))
                        .accessibilityIdentifier(AXID.pqStepFolding(index))
                }

                // Description info icon (Phase K1-03)
                if !step.stepDescription.isEmpty {
                    let descText = MStep(name: step.name, expression: step.expression, comment: step.stepDescription).descriptionText
                    Image(systemName: "info.circle")
                        .font(.system(size: 11))
                        .foregroundStyle(isSelected ? Color.white.opacity(0.85) : DS.Palette.tertiaryLabel)
                        .help(descText.isEmpty ? step.stepDescription : descText)
                }

                // Warning icon if step has error
                if let error {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(isSelected ? .white : DS.Palette.danger)
                        .help(error)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {   // biHover-exempt: hàng bước bên ngoài đã có .biHover(.row)
                onInteract()
                state.selectStep(index)
            }

            // Nút Xoá (X) khớp Power BI Desktop (taskstream.js): không bao giờ hiện trên bước 0 (Source).
            if showDeleteButton {
                Button {
                    onInteract()
                    requestDeleteStep(at: index)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(isSelected ? Color.white : DS.Palette.secondaryLabel)
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).biHover(.fill(radius: 3))
                .help(bi("Xoá bước này", "Delete this step"))
                .accessibilityLabel(bi("Xoá bước \(AppliedStepsDisplay.stepTitle(for: step))", "Delete step \(AppliedStepsDisplay.stepTitle(for: step))"))
                .accessibilityIdentifier("bipro.pq.step.delete.\(index)")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: DS.Radius.control)
            .fill(isSelected ? DS.Palette.accent : DS.Palette.canvas))
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.control)
            .strokeBorder(isSelected ? Color.clear : DS.Palette.separator))
        .contentShape(Rectangle())
        .biHover(.row)
        .onHover { hovering in
            if hovering {
                hoveredStepID = step.id
            } else if hoveredStepID == step.id {
                hoveredStepID = nil
            }
        }
        .help(lockReason ?? "")
        .contextMenu {
            if !isLocked {
                if let recognized = state.command(ofStep: index) {
                    Button(bi("Chỉnh sửa cài đặt…", "Edit Settings…")) {
                        onInteract()
                        state.selectStep(index)
                        onEditStep(index, recognized)
                    }
                }

                Button(bi("Đổi tên…", "Rename…")) {
                    onInteract()
                    renamingStepQueryID = state.selectedQueryID
                    renamingStepIndex = index
                    stepRenameText = step.name
                    noticeMessage = nil
                }

                if canDelete {
                    Button(bi("Xoá", "Delete")) {
                        onInteract()
                        requestDeleteStep(at: index)
                    }
                }

                if index > 0 {
                    Button(bi("Xoá tới cuối", "Delete Until End")) {
                        onInteract()
                        noticeMessage = state.deleteSteps(from: index)
                    }
                }

                Divider()

                Button(bi("Chèn bước sau", "Insert Step After")) {
                    onInteract()
                    if let reason = state.insertStep(after: index) {
                        noticeMessage = reason
                    } else {
                        noticeMessage = nil
                        onFocusFormulaBar()
                    }
                }

                if index > 0 {
                    Button(bi("Tách các bước trước…", "Extract Previous…")) {
                        onInteract()
                        extractPreviousIndex = index
                    }
                }

                if let folding = foldingAnalysis,
                   let status = folding.statuses.first(where: { $0.stepIndex == index }),
                   status.isFolded,
                   let sql = status.nativeSQL {
                    Divider()
                    Button(bi("Xem truy vấn gốc…", "View Native Query…")) {
                        onInteract()
                        nativeQuerySheetInfo = (step.name, folding.dialect, sql)
                    }
                }

                Divider()

                Button(bi("Chuyển lên", "Move up")) {
                    onInteract()
                    noticeMessage = state.moveStep(at: index, by: -1)
                }

                Button(bi("Chuyển xuống", "Move down")) {
                    onInteract()
                    noticeMessage = state.moveStep(at: index, by: 1)
                }

                Divider()

                Button(bi("Thuộc tính…", "Properties…")) {
                    onInteract()
                    stepPropertiesIndex = index
                }
            }
        }
    }

    private func requestDeleteStep(at index: Int) {
        if state.deletingRereadsSource(at: index) {
            pendingDeleteReason = .savedSourceStep
            pendingDeleteStepIndex = index
        } else if state.hasDependentSteps(after: index) {
            pendingDeleteReason = .dependentSteps
            pendingDeleteStepIndex = index
        } else {
            noticeMessage = state.deleteStep(at: index)
        }
    }

    private var footerActions: some View {
        HStack(spacing: 8) {
            Button {
                onInteract()
                state.undo()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.uturn.backward")
                    Text(bi("Hoàn tác", "Undo")).lineLimit(1)
                }
                .fixedSize()
            }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(!state.canUndo)
            .help(bi("Hoàn tác (⌘Z)", "Undo (⌘Z)"))

            Button {
                onInteract()
                state.redo()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.uturn.forward")
                    Text(bi("Làm lại", "Redo")).lineLimit(1)
                }
                .fixedSize()
            }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(!state.canRedo)
            .help(bi("Làm lại (⇧⌘Z)", "Redo (⇧⌘Z)"))

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(height: 36)
        .background(DS.Palette.chrome)
    }

    private func syncQueryName() {
        queryNameID = currentQuery?.id
        queryNameText = currentQuery?.name ?? ""
        queryNameError = nil
    }

    private func commitQueryName() {
        guard let query = currentQuery, query.id == queryNameID else { return }
        let trimmed = queryNameText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed != query.name {
            if let err = state.renameQuery(query.id, to: trimmed, existingTableNames: existingTableNames) {
                queryNameError = err
            } else {
                queryNameError = nil
            }
        }
    }

    private func commitStepRename(index: Int) {
        // Lần ghi thứ hai của cùng ô chữ, hoặc truy vấn đã đổi: bỏ.
        guard renamingStepIndex == index else { return }
        guard renamingStepQueryID == state.selectedQueryID else {
            renamingStepIndex = nil
            return
        }
        let trimmed = stepRenameText.trimmingCharacters(in: .whitespacesAndNewlines)
        if let reason = state.renameStep(at: index, to: trimmed) {
            noticeMessage = reason
        } else {
            noticeMessage = nil
        }
        renamingStepIndex = nil
    }
}
