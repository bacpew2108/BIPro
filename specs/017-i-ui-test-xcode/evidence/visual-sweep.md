# Quét loại visual (Phase 10, 2026-11-25)

`UITests/BIProUITests/Sweeps/VisualSweepTests.swift` (`--group visual`, ~35 phút toàn bộ; bộ khói `testSmokeOnePerFamily` ~3 phút) và `scripts/ui_visual_import.py`.

Mỗi loại: chèn (ô `bipro.vis.gallery.<loại>` ở Visualizations pane, hoặc `bipro.vis.more.<loại>` ở popover More visuals) → tích `Dim_Trans_Type.operation` rồi `Fact_Transaction.amount` → kiểm đã vẽ (hết dòng "Add fields to draw") → đổi sang loại khác (ô đích chuyển sang `isSelected`) → `⌫` xoá → `⌘Z` đưa lại.

| Nhóm | Số loại | Kết quả |
|---|---|---|
| Biểu đồ (có ô trong pane) | 18 | chèn, vẽ, đổi loại, xoá, hoàn tác đều đạt |
| Visual dữ liệu (map, filledMap, gauge, cardVisual, multiRowCard, kpi, slicer, tableEx, pivotTable) | 9 | đạt; **`cardVisual` và `gauge` không vẽ với cột** (cột bị từ chối, chỉ nhận measure; Data pane của Nhom6 không lộ measure) |
| More visuals (card, advancedSlicerVisual, listSlicer, textSlicer, hundredPercentStackedAreaChart, shapeMap, textbox, shape, actionButton, pageNavigator, bookmarkNavigator, image) | 12 | chèn, xoá, hoàn tác đạt |
| `stackedBarChart` | 1 | cùng ô với `barChart` (`VisualCatalog.matches`); ghi `alias` |
| Ô chưa hỗ trợ (azureMap, rScript, pythonScript, keyInfluencers, decompositionTree, qa, smartNarrative, paginatedReport, powerApps, powerAutomate, arcGIS, moreVisuals) | 12 | vô hiệu + tooltip "BI Pro doesn't support this visual yet" đúng |

Không có lỗi mới của app. Lưu ý khi viết ca: (1) popover More visuals dựng lười, ô cuối (textbox…image) chỉ tồn tại sau khi cuộn tới; cuộn theo khung, không dùng `isHittable`; (2) popover còn mở sau lần chèn hỏng thì bấm nút lần nữa sẽ đóng nó; (3) bấm vào `pageNavigator` có thể trúng nút trang bên trong, nên xoá ngay khi visual còn chọn; (4) đếm từng `staticText` của visual bảng mất ~4 giây mỗi phần tử: dùng một truy vấn có điều kiện.
