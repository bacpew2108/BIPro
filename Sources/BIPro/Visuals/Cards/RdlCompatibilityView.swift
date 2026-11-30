import Foundation
import PBIXKit
import SwiftUI

/// Khung tương thích chỉ đọc an toàn cho Báo cáo phân trang SSRS (`rdlVisual` — REA Power BI Desktop 2.160.1151.0).
/// Bảo toàn nguyên vẹn từng byte định nghĩa PBIR khi lưu tệp `.pbix` trên macOS.
struct RdlCompatibilityView: View {
    let visual: ReportVisual
    let theme: ReportTheme

    private var boundParameters: [ReportField] {
        visual.fields.filter { $0.role == "parameterValues" }
    }

    var body: some View {
        let accent = Color(hex: theme.dataColors.first ?? "#118DFF") ?? .accentColor
        let reportName = visual.objects.string("reportInfo", "reportName")
            ?? visual.containerObjects.string("title", "text")
            ?? bi("Báo cáo phân trang (Paginated Report)", "Paginated Report (RDL)")

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "doc.plaintext")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text(reportName)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Color(hex: "#252423") ?? .primary)
                        .lineLimit(1)
                    Text(bi("Visual báo cáo phân trang (chế độ bảo toàn PBIR ngoại tuyến)",
                            "Paginated report visual (offline PBIR preservation mode)"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color(hex: "#605E5C") ?? .secondary)
                }
                Spacer()
            }

            Divider()

            Text(bi("Báo cáo phân trang (.rdl) cần máy chủ Power BI Service / SSRS để kết xuất. BI Pro giữ nguyên cấu hình PBIR và danh sách tham số khi lưu tệp.",
                    "Paginated reports (.rdl) require Power BI Service / SSRS to render. BI Pro preserves the PBIR definition and bound parameters unchanged on save."))
                .font(.system(size: 11))
                .foregroundStyle(Color(hex: "#605E5C") ?? .secondary)

            if !boundParameters.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(bi("Tham số đang gắn (\(boundParameters.count)):", "Bound parameters (\(boundParameters.count)):"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color(hex: "#323130") ?? .primary)
                    ForEach(boundParameters.prefix(6), id: \.queryRef) { f in
                        Text("• \(f.label)")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Color(hex: "#605E5C") ?? .secondary)
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: "#F3F2F1") ?? Color.gray.opacity(0.08)))
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.white)
    }
}
