// Phase J (US1, FR-001a): dải thông tin trên khung trang khi trang đã có visual mà mô hình chưa có bảng, như Desktop 2.159
// ("You need data to build a visual. Select Get Data to add some." có nút ✕; VM 2026-11-26, `docs/phase-j-evidence/vm-j/02`).
// Đóng rồi thì ẩn cho tới khi mở tài liệu khác (trạng thái trong `DocumentState`, không lưu tệp).

import SwiftUI

struct NeedDataBanner: View {
    static func isShown(for state: DocumentState) -> Bool {
        _ = state.modelVersion
        guard state.getDataBlocker == nil, state.workspace.userTables.isEmpty, !state.needDataBannerDismissed else { return false }
        return !(state.page?.visuals.isEmpty ?? true)
    }

    let state: DocumentState

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle")
                .font(.system(size: 12))
                .foregroundStyle(DS.Palette.secondaryLabel)
            Text(biN("Cần dữ liệu để dựng visual. Chọn Lấy dữ liệu để thêm.",
                     "You need data to build a visual. Select Get Data to add some."))
                .font(DS.Typeface.bodySmall)
                .foregroundStyle(DS.Palette.label)
                .lineLimit(1)
                .truncationMode(.tail)
                .axID(AXID.needDataBanner)
            Spacer(minLength: 8)
            Button { state.dismissNeedDataBanner() } label: {
                Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).frame(width: 20, height: 20)
            }
            .buttonStyle(.biPlain)
            .foregroundStyle(DS.Palette.secondaryLabel)
            .help(bi("Đóng", "Close"))
            .accessibilityLabel(bi("Đóng", "Close"))
            .axID(AXID.needDataBannerClose)
        }
        .padding(.horizontal, 14)
        .frame(height: 30)
        .background(DS.Palette.canvas)
        .hairline(.bottom)
    }
}

extension DocumentState {
    func dismissNeedDataBanner() { needDataBannerDismissed = true }
}
