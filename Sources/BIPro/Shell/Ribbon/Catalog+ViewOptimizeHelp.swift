import SwiftUI

extension RibbonCatalog {
    /// Tab **View** ở Report view — đúng 4 nhóm theo `contracts/ribbon-catalog.md` và `rb_view-2x.png`.
    /// Không còn nút bật/tắt Data hay Visualizations (đóng/mở bằng `»` / dải dọc thu gọn).
    static let reportView = RibbonTabSpec(
        id: .view,
        title: RibbonTabID.view.title,
        contextual: false,
        groups: [
            // 1. Scale to fit
            RibbonGroupSpec(
                id: "scaleToFit",
                title: Bilingual(vi: "Co giãn vừa khung", en: "Scale to fit"),
                items: [
                    RibbonItemSpec(
                        id: .pageView,
                        title: Bilingual(vi: "Chế độ xem trang", en: "Page view"),
                        symbol: "rectangle.and.arrow.up.right.and.arrow.down.left",
                        tint: .neutral,
                        kind: .large,
                        hasMenu: true,
                        availability: .always
                    ),
                ]
            ),

            // 2. Mobile
            RibbonGroupSpec(
                id: "mobile",
                title: Bilingual(vi: "Di động", en: "Mobile"),
                items: [
                    RibbonItemSpec(
                        id: .mobileLayout,
                        title: Bilingual(vi: "Bố cục di động", en: "Mobile layout"),
                        symbol: "iphone",
                        tint: .neutral,
                        kind: .large,
                        availability: .unsupported(Bilingual(
                            vi: "BI Pro chưa hỗ trợ bố cục di động (Mobile layout)",
                            en: "BI Pro doesn't support Mobile layout"
                        )),
                        // [SUY ĐOÁN] Giao diện Mobile layout chưa quan sát trên VM.
                        observed: false,
                        note: "[SUY ĐOÁN] Chế độ Mobile layout chưa quan sát; ngoài phạm vi Phase H nên đặt unsupported."
                    ),
                ]
            ),

            // 3. Page options
            RibbonGroupSpec(
                id: "pageOptions",
                title: Bilingual(vi: "Tuỳ chọn trang", en: "Page options"),
                items: [
                    RibbonItemSpec(
                        id: .gridlines,
                        title: Bilingual(vi: "Đường lưới", en: "Gridlines"),
                        symbol: "grid",
                        tint: .brand,
                        kind: .checkbox,
                        availability: .always
                    ),
                    RibbonItemSpec(
                        id: .snapToGrid,
                        title: Bilingual(vi: "Bám lưới", en: "Snap to grid"),
                        symbol: "square.grid.3x3",
                        tint: .brand,
                        kind: .checkbox,
                        availability: .always
                    ),
                    RibbonItemSpec(
                        id: .lockObjects,
                        title: Bilingual(vi: "Khoá đối tượng", en: "Lock objects"),
                        symbol: "lock",
                        tint: .brand,
                        kind: .checkbox,
                        availability: .always
                    ),
                ]
            ),

            // 4. Show panes
            RibbonGroupSpec(
                id: "showPanes",
                title: Bilingual(vi: "Hiện ngăn", en: "Show panes"),
                items: [
                    RibbonItemSpec(
                        id: .showFilters,
                        title: Bilingual(vi: "Bộ lọc", en: "Filters"),
                        symbol: "line.3.horizontal.decrease",
                        tint: .neutral,
                        kind: .toggle,
                        availability: .always
                    ),
                    RibbonItemSpec(
                        id: .showBookmarks,
                        title: Bilingual(vi: "Dấu trang", en: "Bookmarks"),
                        symbol: "bookmark",
                        tint: .neutral,
                        kind: .toggle,
                        availability: .always
                    ),
                    RibbonItemSpec(
                        id: .showSelection,
                        title: Bilingual(vi: "Lựa chọn", en: "Selection"),
                        symbol: "square.3.layers.3d",
                        tint: .warning,
                        kind: .toggle,
                        availability: .always
                    ),
                    RibbonItemSpec(
                        id: .performanceAnalyzer,
                        title: Bilingual(vi: "Phân tích hiệu năng", en: "Performance analyzer"),
                        symbol: "gauge.with.dots.needle.67percent",
                        tint: .info,
                        kind: .toggle,
                        availability: .when(
                            { $0.mode == .report && $0.hasData },
                            disabledReason: Bilingual(
                                vi: "Mở báo cáo có dữ liệu ở view Báo cáo để phân tích hiệu năng",
                                en: "Open a report with data in Report view to analyze performance"
                            )
                        )
                    ),
                    RibbonItemSpec(
                        id: .syncSlicers,
                        title: Bilingual(vi: "Đồng bộ slicer", en: "Sync slicers"),
                        symbol: "arrow.triangle.2.circlepath",
                        tint: .brand,
                        kind: .toggle,
                        availability: .always
                    ),
                ]
            ),
        ]
    )

    /// Tab **Optimize** ở Report view — đúng 4 nhóm, 5 nút theo `contracts/ribbon-catalog.md` và `rb_optimize-2x.png`.
    static let reportOptimize = RibbonTabSpec(
        id: .optimize,
        title: RibbonTabID.optimize.title,
        contextual: false,
        groups: [
            // 1. Queries
            RibbonGroupSpec(
                id: "queries",
                title: Bilingual(vi: "Truy vấn", en: "Queries"),
                items: [
                    RibbonItemSpec(
                        id: .pauseVisuals,
                        title: Bilingual(vi: "Tạm dừng visual", en: "Pause visuals"),
                        symbol: "pause.rectangle",
                        tint: .info,
                        kind: .toggle,
                        availability: .always
                    ),
                    RibbonItemSpec(
                        id: .refreshVisuals,
                        title: Bilingual(vi: "Làm mới visual", en: "Refresh visuals"),
                        symbol: "arrow.clockwise.circle",
                        tint: .brand,
                        kind: .large,
                        availability: .always
                    ),
                ]
            ),

            // 2. Report
            RibbonGroupSpec(
                id: "report",
                title: Bilingual(vi: "Báo cáo", en: "Report"),
                items: [
                    RibbonItemSpec(
                        id: .optimizationPresets,
                        title: Bilingual(vi: "Cấu hình tối ưu", en: "Optimization presets"),
                        symbol: "wand.and.stars",
                        tint: .info,
                        kind: .large,
                        hasMenu: true,
                        availability: .always
                    ),
                ]
            ),

            // 3. Review
            RibbonGroupSpec(
                id: "review",
                title: Bilingual(vi: "Đánh giá", en: "Review"),
                items: [
                    RibbonItemSpec(
                        id: .performanceAnalyzer,
                        title: Bilingual(vi: "Phân tích hiệu năng", en: "Performance analyzer"),
                        symbol: "gauge.with.dots.needle.67percent",
                        tint: .info,
                        kind: .large,
                        availability: .when(
                            { $0.mode == .report && $0.hasData },
                            disabledReason: Bilingual(
                                vi: "Mở báo cáo có dữ liệu ở view Báo cáo để phân tích hiệu năng",
                                en: "Open a report with data in Report view to analyze performance"
                            )
                        )
                    ),
                ]
            ),

            // 4. Apply
            RibbonGroupSpec(
                id: "apply",
                title: Bilingual(vi: "Áp dụng", en: "Apply"),
                items: [
                    RibbonItemSpec(
                        id: .applyAllSlicers,
                        title: Bilingual(vi: "Nút áp dụng mọi slicer", en: "Apply all slicers button"),
                        symbol: "rectangle.and.hand.point.up.left",
                        tint: .info,
                        kind: .large,
                        availability: .when(
                            { $0.canEditPBIRVisualsNow },
                            disabledReason: Bilingual(
                                vi: "Chuyển sang chế độ Sửa trên báo cáo PBIR để chèn nút Áp dụng mọi slicer",
                                en: "Switch to Edit mode on a PBIR report to insert an Apply all slicers button"
                            )
                        )
                    ),
                ]
            ),
        ]
    )
}

/// Nội dung Popover Giới thiệu BI Pro (dùng ở File ▸ About và menu Trợ giúp hệ thống).
struct RibbonAboutPopover: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("BI Pro")
                .font(DS.Typeface.headlineLarge)
                .foregroundStyle(DS.Palette.label)
            Text(bi("Phiên bản \(BIProApp.displayVersion) · macOS Native",
                    "Version \(BIProApp.displayVersion) · macOS Native"))
                .font(DS.Typeface.body)
                .foregroundStyle(DS.Palette.secondaryLabel)
            Text(bi("Mở, chỉnh sửa và lưu .pbix (PBIR & Layout cũ), chạy DAX và Power Query native trên Apple Silicon.",
                    "Open, author, and save .pbix (PBIR & legacy Layout) with native VertiPaq, DAX, and Power Query on Apple Silicon."))
                .font(DS.Typeface.bodySmall)
                .foregroundStyle(DS.Palette.label)
        }
        .padding(16)
        .frame(maxWidth: 320)
    }
}
