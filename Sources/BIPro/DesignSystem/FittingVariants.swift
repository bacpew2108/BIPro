import SwiftUI

/// Chọn phương án rộng nhất vừa bề ngang mà **chỉ dựng một phương án mỗi lần** (Ribbon co giãn, Phase J).
///
/// `ViewThatFits` dựng mọi phương án để đo: với Ribbon (hàng chục nút, nhiều menu AppKit) và hơn chục phương án thì chậm khoảng 25
/// lần. Ở đây phương án đang hiện tự báo bề rộng; tràn thì chuyển sang phương án kế, bề rộng đã đo được nhớ theo `key` nên phóng
/// to cửa sổ quay lại phương án rộng ngay.
struct FittingVariants<Content: View>: View {
    /// Đổi khi nội dung đổi (tab, ngôn ngữ): bề rộng đã đo của nội dung khác không dùng lại.
    let key: String
    /// Số phương án, xếp từ rộng tới gọn.
    let count: Int
    let height: CGFloat
    @ViewBuilder let content: (Int) -> Content

    @State private var widths: [String: [Int: CGFloat]] = [:]
    @State private var available: CGFloat = 0

    /// Phương án đầu tiên chưa đo hoặc đã đo là vừa; không phương án nào vừa thì lấy phương án gọn nhất.
    static func choose(count: Int, widths: [Int: CGFloat], available: CGFloat) -> Int {
        guard available > 0 else { return 0 }
        for index in 0..<count where (widths[index] ?? 0) <= available + 0.5 { return index }
        return max(0, count - 1)
    }

    var body: some View {
        let index = Self.choose(count: count, widths: widths[key] ?? [:], available: available)
        // Nội dung nằm trong `overlay` để bề rộng của nó không đẩy rộng khung chứa (nếu không, bề ngang đo được sẽ sai).
        Color.clear
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { available = $0 }
            .overlay(alignment: .leading) {
                content(index)
                    .fixedSize(horizontal: true, vertical: false)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { widths[key, default: [:]][index] = $0 }
                    .id("\(key)#\(index)")
            }
            .clipped()
    }
}
