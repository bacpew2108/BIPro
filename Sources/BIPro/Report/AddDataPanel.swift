// Đợt tồn đọng sau Phase F, T029: màn "Thêm dữ liệu vào báo cáo" như "Add data to your report" của Desktop 2.159 (VM-F11a, ảnh a3,
// a11–a14 ở docs/phase-f2-evidence/vm-f11/): hiện giữa khung trang khi mô hình chưa có bảng người dùng nào, biến mất khi có bảng đầu tiên.
// Bốn ô (Excel, SQL Server, dán vào bảng trống, dữ liệu mẫu) và liên kết "Lấy dữ liệu từ nguồn khác →". BI Pro chưa có SQL Server và
// dữ liệu mẫu nên hai ô đó xám kèm lý do.

import Connectors
import SwiftUI

struct AddDataPanel: View {
    enum Action: Equatable { case excel, sqlServer, paste, sample, otherSource }

    struct Tile {
        let action: Action
        let title: String
        let symbol: String
        let tint: Color
        let disabledReason: String?
    }

    /// Tính lại mỗi lần đọc (không `static let`): tiêu đề phụ thuộc ngôn ngữ, đổi ngôn ngữ khi đang chạy phải thấy ngay (BUG-02).
    static var tiles: [Tile] { [
        Tile(action: .excel, title: biN("Nhập dữ liệu từ Excel", "Import data from Excel"), symbol: "tablecells", tint: DS.Palette.success, disabledReason: nil),
        Tile(action: .sqlServer, title: biN("Nhập dữ liệu từ SQL Server", "Import data from SQL Server"), symbol: "server.rack", tint: DS.Palette.accent,
             disabledReason: biN("BI Pro chưa hỗ trợ SQL Server", "BI Pro doesn't support SQL Server yet")),
        Tile(action: .paste, title: biN("Dán dữ liệu vào bảng trống", "Paste data into a blank table"), symbol: "doc.on.clipboard", tint: DS.Palette.warning, disabledReason: nil),
        Tile(action: .sample, title: biN("Dùng dữ liệu mẫu", "Try a sample dataset"), symbol: "cylinder", tint: DS.Palette.paperSecondaryLabel,
             disabledReason: biN("BI Pro chưa có dữ liệu mẫu", "BI Pro has no sample data yet")),
    ] }

    /// Hiện khi mô hình nạp được bảng mà chưa có bảng người dùng nào **và** trang hiện tại chưa có visual (Phase J, FR-001: Desktop
    /// ẩn màn này ngay khi thêm visual đầu tiên và hiện lại khi xoá hết, VM 2026-11-26).
    static func isShown(for state: DocumentState) -> Bool {
        _ = state.modelVersion   // `workspace` không phát thay đổi; đọc bộ đếm để view vẽ lại khi nạp hay hoàn tác bảng
        guard state.getDataBlocker == nil && state.workspace.userTables.isEmpty else { return false }
        return state.page?.visuals.isEmpty ?? true
    }

    /// Ô Excel mở thẳng hộp chọn tệp Excel (như Desktop); dán mở hộp Tạo bảng; nguồn khác mở Get Data. Ô xám không làm gì.
    static func perform(_ action: Action, on state: DocumentState,
                        pickFile: (SourceKind) -> String? = GetDataFilePicker.pick) {
        switch action {
        case .excel: state.showGetData(kind: .excel, pickFile: pickFile)
        case .paste: state.showEnterData()
        case .otherSource: state.showGetData()
        case .sqlServer, .sample: break
        }
    }

    let state: DocumentState

    var body: some View {
        VStack(spacing: 16) {
            Text(tr(.addDataTitle))
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(DS.Palette.paperLabel)
            subtitleText
                .font(.system(size: 14.5))
                .foregroundStyle(DS.Palette.paperSecondaryLabel)
            HStack(spacing: 16) {
                ForEach(Self.tiles, id: \.title) { tile in tileView(tile) }
            }
            .padding(.top, 10)
            Button(bi("Lấy dữ liệu từ nguồn khác →", "Get data from another source →")) { Self.perform(.otherSource, on: state) }
                .buttonStyle(.plain).biHover()
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(DS.Palette.accentBrand)
                .padding(.top, 6)
        }
        .padding(28)
    }

    private var subtitleText: Text {
        if AppPreferences.shared.effectiveLanguage == .en {
            return Text("Once loaded, your data will appear in the ")
                + Text("Data").bold()
                + Text(" pane.")
        }
        return Text(biN("Sau khi nạp, dữ liệu của bạn sẽ hiện trong pane ", "Once loaded, your data will appear in the "))
            + Text(biN("Dữ liệu", "Data")).bold() + Text(biN("", " pane."))
            + Text(".")
    }

    private func pastelHeaderColor(for action: Action) -> Color {
        switch action {
        case .excel: Color(hex: "#E6F4EA")!
        case .sqlServer: Color(hex: "#E8F0FE")!
        case .paste: Color(hex: "#FEF7E0")!
        case .sample, .otherSource: Color(hex: "#F1F3F4")!
        }
    }

    private func tileView(_ tile: Tile) -> some View {
        let enabled = tile.disabledReason == nil
        let displayTitle: String = switch tile.action {
        case .excel: bi(tile.title, "Import data from Excel")
        case .sqlServer: bi(tile.title, "Import data from SQL Server")
        case .paste: bi(tile.title, "Paste data into a blank table")
        case .sample: bi(tile.title, "Try a sample dataset")
        case .otherSource: bi(tile.title, "Get data from another source")
        }
        let displayDisabled: String? = switch tile.action {
        case .sqlServer: tile.disabledReason.map { bi($0, "SQL Server is not yet supported in BI Pro") }
        case .sample: tile.disabledReason.map { bi($0, "Sample dataset is not yet included in BI Pro") }
        default: tile.disabledReason
        }
        let cardKind: String = switch tile.action {
        case .excel: "excel"
        case .sqlServer: "sql"
        case .paste: "paste"
        case .sample: "sample"
        case .otherSource: "other"
        }
        return Button { Self.perform(tile.action, on: state) } label: {
            VStack(spacing: 0) {
                Image(systemName: tile.symbol)
                    .font(.system(size: 28))
                    .foregroundStyle(enabled ? tile.tint : DS.Palette.paperTertiaryLabel)
                    .frame(maxWidth: .infinity, minHeight: 92)
                    .background(pastelHeaderColor(for: tile.action))
                Text(displayTitle)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(enabled ? DS.Palette.paperLabel : DS.Palette.paperTertiaryLabel)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 50, alignment: .center)
                    .padding(.horizontal, 12)
            }
            .frame(minWidth: 160, idealWidth: 252, maxWidth: 252)
            .background(enabled ? DS.Palette.paperCard : DS.Palette.paperCardDisabled)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(DS.Palette.paperBorder, lineWidth: 1))
            .shadow(color: .black.opacity(enabled ? 0.10 : 0.04), radius: 2, y: 1)
        }
        .buttonStyle(.plain).biHover()
        .disabled(!enabled)
        .help(displayDisabled ?? displayTitle)
        .axID(AXID.emptyCard(cardKind))
    }
}
