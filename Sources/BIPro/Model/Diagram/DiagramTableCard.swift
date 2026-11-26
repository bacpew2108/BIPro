import PBIXKit
import SwiftUI

/// Thẻ bảng trên sơ đồ Model kiểu dbdiagram.io (Phase J, US5): đầu thẻ màu với tên bảng, mỗi cột một dòng (tên trái, kiểu dữ
/// liệu TMDL phải, khoá in đậm kèm biểu tượng), measure cuối thẻ sau đường kẻ. Rê chuột tô viền thẻ và dòng.
struct DiagramTableCard: View {
    let state: DocumentState
    let table: ModelMetadata.Table
    /// Cột đầu "một" (`pk`) và đầu "nhiều" (`fk`) của các quan hệ.
    let keys: (pk: Set<String>, fk: Set<String>)
    let isSelected: Bool
    /// Cột thuộc quan hệ đang được rê chuột hay chọn.
    let highlighted: Set<String>
    var onHover: (Bool) -> Void = { _ in }
    /// Quãng đã cuộn của danh sách cột, để đường nối bám đúng dòng.
    var onScroll: (CGFloat) -> Void = { _ in }

    @State private var hovering = false
    @State private var hoveredRow: String?

    var body: some View {
        let columns = state.workspace.columns(of: table.name)
        let measures = state.workspace.measures(of: table.name)
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(columns, id: \.id) { column in
                        columnRow(column)
                            // Kéo cột này thả lên cột của bảng khác để tạo quan hệ (Phase E). NSItemProvider vì `.draggable` không chạy (R9).
                            .onDrag { NSItemProvider(object: Self.dragPayload(table: table.name, column: column.name) as NSString) }
                            .onDrop(of: [.plainText], isTargeted: nil) { providers in
                                guard let provider = providers.first else { return false }
                                let target = RelationshipDraft.ColumnRef(table: table.name, column: column.name)
                                _ = provider.loadObject(ofClass: NSString.self) { object, _ in
                                    guard let text = object as? String, let source = Self.parseDragPayload(text) else { return }
                                    DispatchQueue.main.async { state.proposeRelationship(drag: source, drop: target) }
                                }
                                return true
                            }
                    }
                    if !measures.isEmpty {
                        Rectangle().fill(DS.Palette.separator).frame(height: 1)
                        ForEach(measures, id: \.name) { measure in
                            row(id: "m:\(measure.name)", symbol: "function", symbolTint: DS.Palette.measure, title: measure.name, bold: false,
                                type: nil, badge: nil, hidden: measure.isHidden, isHighlighted: false, axID: nil)
                        }
                    }
                }
                .padding(.vertical, DiagramMetrics.padding)
            }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, offset in
                onScroll(offset)
            }
        }
        .background(DS.Palette.chrome)
        .opacity(table.isHidden ? 0.55 : 1)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4)
            .strokeBorder(isSelected || hovering ? DS.Palette.accent : DS.Palette.separator, lineWidth: isSelected ? 1.5 : 1))
        .shadow(color: .black.opacity(isSelected || hovering ? 0.14 : 0.07), radius: isSelected || hovering ? 8 : 3, y: 2)
        .onHover { inside in
            hovering = inside
            onHover(inside)
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "tablecells").font(.system(size: 11))
            Text(table.name)
                .font(.system(size: 12.5, weight: .bold))
                .lineLimit(1)
                .truncationMode(.tail)
                .help(table.name)
                .axID(AXID.modelTable(table.name))
            Spacer(minLength: 0)
            Menu {
                Button(table.isHidden ? bi("Hiện bảng trong chế độ báo cáo", "Unhide in report view") : bi("Ẩn bảng trong chế độ báo cáo", "Hide in report view")) {
                    state.setTableHidden(table.name, hidden: !table.isHidden)
                }
                .disabled(state.modelEditingBlocker != nil)
                if state.diagramTables(state.currentDiagram) != nil {
                    Divider()
                    Button(bi("Gỡ khỏi bố cục này", "Remove from this layout")) { state.removeTableFromCurrentDiagram(table.name) }
                }
            } label: {
                Image(systemName: table.isHidden ? "eye.slash" : "ellipsis").font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .menuStyle(.button)
            .buttonStyle(.plain).biHover()
            .menuIndicator(.hidden)
            .frame(width: 22)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .frame(height: DiagramMetrics.header)
        .background(DS.Palette.diagramHeader)
    }

    private func columnRow(_ column: ModelMetadata.Column) -> some View {
        let one = keys.pk.contains(column.name), many = keys.fk.contains(column.name)
        return row(id: column.name,
                   symbol: one ? "key" : (many ? "link" : nil), symbolTint: DS.Palette.tertiaryLabel,
                   title: column.name, bold: one, type: column.dataType.tmdlName,
                   badge: column.kind == .calculated ? "DAX" : nil, hidden: column.isHidden,
                   isHighlighted: highlighted.contains(column.name),
                   axID: AXID.modelCardRow(table: table.name, column: column.name))
    }

    private func row(id: String, symbol: String?, symbolTint: Color, title: String, bold: Bool, type: String?, badge: String?,
                     hidden: Bool, isHighlighted: Bool, axID: String?) -> some View {
        HStack(spacing: 5) {
            Text(title)
                .font(.system(size: 12, weight: bold ? .bold : .regular))
                .foregroundStyle(hidden ? DS.Palette.tertiaryLabel : DS.Palette.label)
                .lineLimit(1)
                .truncationMode(.tail)
                .accessibilityIdentifier(axID ?? "")
            if let symbol { Image(systemName: symbol).font(.system(size: 9)).foregroundStyle(symbolTint) }
            if hidden { Image(systemName: "eye.slash").font(.system(size: 8)).foregroundStyle(DS.Palette.tertiaryLabel) }
            Spacer(minLength: 8)
            if let type {
                Text(type)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(DS.Palette.secondaryLabel)
                    .lineLimit(1)
                    .fixedSize()
            }
            if let badge {
                Text(badge)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(DS.Palette.secondaryLabel)
                    .padding(.horizontal, 3)
                    .background(RoundedRectangle(cornerRadius: 2).fill(DS.Palette.controlFill))
            }
        }
        .padding(.horizontal, 10)
        .frame(height: DiagramMetrics.row)
        .background(isHighlighted || hoveredRow == id ? DS.Palette.selectionSoft : .clear)
        .contentShape(Rectangle())
        .help(type.map { "\(title) · \($0)" } ?? title)
        .onHover { inside in
            if inside { hoveredRow = id } else if hoveredRow == id { hoveredRow = nil }
        }
    }

    static func dragPayload(table: String, column: String) -> String { "bipro-column\t\(table)\t\(column)" }

    static func parseDragPayload(_ text: String) -> RelationshipDraft.ColumnRef? {
        let parts = text.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        return parts.count == 3 && parts[0] == "bipro-column" ? RelationshipDraft.ColumnRef(table: parts[1], column: parts[2]) : nil
    }
}
