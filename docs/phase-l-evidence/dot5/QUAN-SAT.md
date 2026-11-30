# Quan sát REA — Phase L Đợt 5 (Sparkline, Visual Calculations, 3 AI Visuals, Mobile Layout & Find Anomalies)

- **Nguồn trích xuất**: Power BI Desktop `2.160.1151.0` (`build/l-out/rea/Microsoft.PowerBI.Client.Windows.dll`, `Microsoft.PowerBI.Client.Shared.dll`)
- **Ngày quan sát**: 2026-11-30
- **Phạm vi**: L5-01 (`Add a sparkline`), L5-02 (`New visual calculation`), L5-03 (`Decomposition tree`), L5-04 (`Narrative`), L5-05 (`Key influencers`), L5-06 (`Mobile layout`), L5-07 (`Find anomalies`).

---

## 1. Sparklines (`L5-01`)
- Xác nhận khóa tính năng trong `Microsoft.PowerBI.Client.Shared.dll`: `get_SparklinesEnabled`, `DataShapeEngine_InlineSparklineMeasureKey`, `SparklineCalculationGroupTargetKey`.
- **Schema PBIR**: lưu danh sách cấu hình sparkline trên visual `tableEx` / `pivotTable` trong `visual.objects.sparkline` (tối đa 5 sparkline/visual, mỗi mục gồm `id`, `yTable`, `yField`, `aggregation`, `xTable`, `xField`, `chartType` (`line` / `column`), `colorHex`, `lineWidth`, `highlightPoints`).
- Vẽ trực tiếp mini line/column chart trong cột bổ sung của `TableVisual` và `MatrixVisual`, tô màu điểm min/max/first/last.

## 2. Visual Calculations (`L5-02`)
- Xác nhận trong `Microsoft.PowerBI.Client.Windows.dll` / `Shared.dll`: `VisualCalculationsAuthoring`, `VisualCalculationHighlightOptions`, `VisualCalculationEmptyAxisKey`.
- **11 hàm cửa sổ & phân cấp lõi** đánh giá trực tiếp trên `DataView` (ma trận kết quả của visual, không cần sửa mô hình):
  - `RUNNINGSUM([Field])`
  - `MOVINGAVERAGE([Field], windowSize[, includeCurrent])`
  - `PREVIOUS([Field][, steps])`
  - `NEXT([Field][, steps])`
  - `FIRST([Field])`, `LAST([Field])`
  - `INDEX([Field], position)`
  - `RANGE([Field], steps)`
  - `COLLAPSE([Field], axis)` (tổng cấp cha), `EXPAND([Field], axis)` (giá trị cấp con), `ISATLEVEL([Field])` (kiểm tra cấp phân cấp hiện tại).
- Lưu cấu hình visual calculation trong `visual.objects.visualCalculations` và mở chế độ chỉnh sửa chia đôi (`VisualCalcFocusView`: visual phía trên + thanh công thức & bảng kết quả phía dưới).

## 3. Ba Visual Phân tích Cục bộ (`L5-03`, `L5-04`, `L5-05`)
- Xác nhận khóa tính năng trong `Microsoft.PowerBI.Client.Windows.dll`: `EnableDecompositionTreeVisual`, `EnableSmartNarrative`, `SmartNarrativesValueSelectionWithoutQnA`.
- **Decomposition Tree (`decompositionTreeVisual`)**:
  - Ô trường: `Analyze` (measure/giá trị phân tích) và `ExplainBy` (danh sách chiều phân rã).
  - Hỗ trợ mở rộng nhiều cấp theo cột cụ thể hoặc tự động xếp hạng `High value` / `Low value` và lọc chéo khi bấm nút nhánh.
- **Narrative (`narrative`)**:
  - Chế độ ngoại tuyến không cần Q&A/Cloud: tự sinh tóm tắt thống kê song ngữ VI/EN từ dữ liệu trang hiện tại và cho phép chèn **Dynamic value** (biểu thức DAX đánh giá trực tiếp theo ngữ cảnh lọc hiện hành).
- **Key Influencers (`keyInfluencers`)**:
  - Ô trường: `Analyze` (cột mục tiêu hoặc measure) và `ExplainBy` (các cột giải thích).
  - Bộ phân tích thống kê cục bộ (`KeyInfluencerAnalyzer`): tính trung bình/tỉ lệ tổng thể, độ chênh lệch (lift/impact) và số mẫu cho từng giá trị yếu tố theo chiều Tăng (Increase) / Giảm (Decrease), hiển thị biểu đồ bong bóng ảnh hưởng + biểu đồ cột phân khúc.

## 4. Mobile Layout (`L5-06`)
- Xác nhận trong `Microsoft.PowerBI.Client.Windows.dll`: `mobileState`, `mobileStateVersion`, `mobileStateSupportedVersion`.
- **Schema PBIR**: lưu toạ độ bố cục di động độc lập với toạ độ Desktop vào `page.objects.mobileState` (lưới 12 cột trên khung `320×568`, mỗi visual lưu `row`, `col`, `rowSpan`, `colSpan`, `zOrder`). Kéo thả/đổi cỡ ở Mobile layout tuyệt đối không thay đổi `visual.position` trên Desktop.

## 5. Find Anomalies (`L5-07`)
- Xác nhận trong `Microsoft.PowerBI.Client.Windows.dll`: `EnableAnomalyDetection`.
- **Schema PBIR**: lưu trong `visual.objects.anomalies` trên `lineChart` gồm `show` (`Bool`), `sensitivity` (`0...100`, mặc định `70`), và `explainBy`.
- **Thuật toán cục bộ (`AnomalyDetector`)**: tính giá trị kỳ vọng (trung bình trượt / xu hướng cục bộ) và dải chấp nhận dựa trên độ lệch chuẩn / MAD điều biến bởi `sensitivity`. An toàn tuyệt đối với chuỗi ngắn (`< 4` điểm) và chuỗi phẳng (`std == 0`, không `NaN`/`Inf`).
