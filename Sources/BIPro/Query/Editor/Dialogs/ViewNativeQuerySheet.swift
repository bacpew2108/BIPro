// Phase P Hướng A (P1-01): Hộp thoại "Xem truy vấn gốc / View Native Query" cho bước Power Query đã fold sang SQL.
import AppKit
import Connectors
import SwiftUI

struct ViewNativeQuerySheet: View {
    let stepName: String
    let dialect: SQLDialect
    let sql: String
    let onClose: () -> Void

    @State private var copied = false

    private var dialectBadge: String {
        switch dialect {
        case .postgres: return "PostgreSQL"
        case .mysql: return "MySQL"
        case .sqlServer: return "SQL Server (T-SQL)"
        case .sqlite: return "SQLite"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(bi("Truy vấn SQL gốc", "Native Query"))
                        .font(DS.Typeface.headlineMedium)
                        .foregroundStyle(DS.Palette.label)
                    Text(bi("Bước: \(stepName) · \(dialectBadge)", "Step: \(stepName) · \(dialectBadge)"))
                        .font(DS.Typeface.bodySmall)
                        .foregroundStyle(DS.Palette.secondaryLabel)
                }
                Spacer()
                Badge(text: bi("Query Folding bật", "Query Folding active"), color: DS.Palette.success)
            }

            ScrollView([.vertical, .horizontal]) {
                Text(sql)
                    .font(.system(size: 12.5, design: .monospaced))
                    .foregroundStyle(DS.Palette.label)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(12)
            }
            .frame(minWidth: 520, minHeight: 200, maxHeight: 340)
            .background(RoundedRectangle(cornerRadius: DS.Radius.control).fill(DS.Palette.chrome))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.control).strokeBorder(DS.Palette.separator))

            HStack {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(sql, forType: .string)
                    copied = true
                } label: {
                    Label(copied ? bi("Đã sao chép", "Copied") : bi("Sao chép SQL", "Copy SQL"),
                          systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(SecondaryButtonStyle())
                .axID(AXID.pqViewNativeQuery)

                Spacer()

                Button(bi("Đóng", "Close")) { onClose() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 580)
        .background(DS.Palette.canvas)
    }
}
