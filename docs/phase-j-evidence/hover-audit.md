# Phase J — Danh sách rà hover (SC-005)

Rà ngày 2026-11-26 trên mã nguồn app. Chốt chặn tự động: `Tests/BIProTests/PhaseJ/HoverCoverageTests.swift` (mọi chỗ dùng kiểu nút trơn,
menu không viền hay `onTapGesture` phải có hover hoặc ghi lý do miễn), `HoverLayerTests` (thấy được trên nền đặc), UI-J-050…053
(đo điểm ảnh; nút vô hiệu không đổi). Điều khiển chuẩn macOS (nút bordered, Toggle, Picker, Stepper, bảng AppKit) giữ giao diện hệ
thống (FR-010, research R6).

## Chỗ có hover: 227 chỗ trong 70 tệp

| Tệp (`Sources/BIPro/`) | Chỗ có hover | Chỗ miễn |
|---|---|---|
| `DesignSystem/Components.swift` | 6 | 0 |
| `Export/ExportSheet.swift` | 1 | 0 |
| `Model/Diagram/DiagramLine.swift` | 0 | 2 |
| `Model/Diagram/DiagramTableCard.swift` | 1 | 0 |
| `Model/ModelPropertiesPanel.swift` | 2 | 0 |
| `Model/ModelWorkspace.swift` | 3 | 2 |
| `Panes/AnalyticsPane.swift` | 1 | 0 |
| `Panes/BuildWells.swift` | 3 | 0 |
| `Panes/ConditionalFormattingSheet.swift` | 1 | 0 |
| `Panes/DAXUpdateModelSheet.swift` | 1 | 0 |
| `Panes/DataPane.swift` | 4 | 0 |
| `Panes/FilterEditor.swift` | 8 | 0 |
| `Panes/FormatPane.swift` | 9 | 0 |
| `Panes/LeftContextMenu.swift` | 1 | 0 |
| `Panes/ManageRelationshipsSheet.swift` | 1 | 0 |
| `Panes/ManageRolesSheet.swift` | 2 | 0 |
| `Panes/PerformanceAnalyzerPane.swift` | 2 | 0 |
| `Panes/ReportPanes.swift` | 10 | 0 |
| `Panes/ThemePickerPopover.swift` | 4 | 0 |
| `Panes/ViewAsRoleSheet.swift` | 1 | 0 |
| `Query/CodeActionBar.swift` | 6 | 0 |
| `Query/CompletionPopup.swift` | 1 | 0 |
| `Query/Editor/AppliedStepsView.swift` | 5 | 0 |
| `Query/Editor/ColumnProfileView.swift` | 1 | 0 |
| `Query/Editor/Dialogs/AppendDialog.swift` | 5 | 0 |
| `Query/Editor/Dialogs/CustomColumnDialog.swift` | 2 | 0 |
| `Query/Editor/Dialogs/ExpandColumnPopover.swift` | 3 | 0 |
| `Query/Editor/Dialogs/GroupByDialog.swift` | 10 | 0 |
| `Query/Editor/Dialogs/MergeDialog.swift` | 3 | 0 |
| `Query/Editor/Dialogs/QueryDependenciesView.swift` | 2 | 0 |
| `Query/Editor/FormulaBarView.swift` | 4 | 0 |
| `Query/Editor/NavigatorTreeView.swift` | 3 | 0 |
| `Query/Editor/NavigatorView.swift` | 1 | 0 |
| `Query/Editor/PreviewGridView.swift` | 4 | 2 |
| `Query/Editor/QueryCommandPopovers.swift` | 3 | 0 |
| `Query/Editor/QueryEditorWindow.swift` | 3 | 2 |
| `Query/Editor/QueryListView.swift` | 3 | 0 |
| `Query/Editor/QueryRibbonView.swift` | 4 | 1 |
| `Query/EnterDataView.swift` | 4 | 0 |
| `Query/QueryResultsView.swift` | 1 | 0 |
| `Query/QueryTabBar.swift` | 2 | 0 |
| `Query/QueryWorkspaces.swift` | 7 | 0 |
| `Query/ResultGrid.swift` | 6 | 0 |
| `Report/AddDataPanel.swift` | 2 | 0 |
| `Report/Edit/EditCanvasOverlay.swift` | 1 | 0 |
| `Report/LiveVisual.swift` | 2 | 1 |
| `Report/NeedDataBanner.swift` | 1 | 0 |
| `Report/ReportCanvas.swift` | 3 | 2 |
| `Report/ReportWorkspace.swift` | 6 | 0 |
| `Settings/OnboardingView.swift` | 1 | 0 |
| `Settings/SettingsView.swift` | 2 | 0 |
| `Shell/BackstageView.swift` | 4 | 0 |
| `Shell/FileOptionsView.swift` | 1 | 0 |
| `Shell/GetDataDialog.swift` | 2 | 1 |
| `Shell/OptionsDialog.swift` | 5 | 0 |
| `Shell/Rail.swift` | 1 | 0 |
| `Shell/RecentFilesList.swift` | 3 | 0 |
| `Shell/Ribbon/Catalog+Table.swift` | 1 | 0 |
| `Shell/Ribbon/RibbonItemViews.swift` | 7 | 0 |
| `Shell/Ribbon/RibbonMenus.swift` | 1 | 0 |
| `Shell/Ribbon/RibbonView.swift` | 4 | 0 |
| `Shell/StartScreen.swift` | 5 | 0 |
| `Shell/StatusBar.swift` | 4 | 0 |
| `Shell/TitleBar.swift` | 3 | 0 |
| `Table/ColumnPropertiesEditor.swift` | 1 | 0 |
| `Table/MeasurePropertiesPanel.swift` | 1 | 0 |
| `Table/TableWorkspace.swift` | 2 | 0 |
| `Visuals/Charts/CartesianChart.swift` | 0 | 1 |
| `Visuals/Charts/DonutChart.swift` | 0 | 1 |
| `Visuals/Charts/FunnelChart.swift` | 0 | 1 |
| `Visuals/Charts/RibbonChart.swift` | 0 | 1 |
| `Visuals/Charts/ScatterChart.swift` | 0 | 1 |
| `Visuals/Charts/Treemap.swift` | 0 | 1 |
| `Visuals/Charts/WaterfallChart.swift` | 0 | 1 |
| `Visuals/Map/GeoMapView.swift` | 0 | 1 |
| `Visuals/Map/ShapeMap.swift` | 0 | 1 |
| `Visuals/Matrix/MatrixVisual.swift` | 7 | 0 |
| `Visuals/Matrix/TableVisual.swift` | 2 | 0 |
| `Visuals/Slicer/AdvancedSlicers.swift` | 7 | 0 |
| `Visuals/Slicer/DropdownSlicer.swift` | 4 | 0 |

## Chỗ miễn: 22

| Vị trí | Lý do |
|---|---|
| `Model/Diagram/DiagramLine.swift:36` | đường nối đã tô đậm và hiện nhãn khi rê |
| `Model/Diagram/DiagramLine.swift:60` | điểm giữa đường đã báo rê chuột cho đường nối |
| `Model/ModelWorkspace.swift:142` | nền sơ đồ, bấm để bỏ chọn |
| `Model/ModelWorkspace.swift:183` | thẻ bảng đã đổi viền khi rê |
| `Query/Editor/PreviewGridView.swift:192` | ô dữ liệu: chỉ ô lỗi bấm được, nhãn Lỗi đã nổi bật |
| `Query/Editor/PreviewGridView.swift:238` | bấm đúp tên cột nằm trong tiêu đề đã có hover |
| `Query/Editor/QueryEditorWindow.swift:199` | nền mờ, bấm để đóng hộp |
| `Query/Editor/QueryEditorWindow.swift:222` | nền mờ, bấm để đóng hộp |
| `Query/Editor/QueryRibbonView.swift:232` | nút vô hiệu, không hover |
| `Report/LiveVisual.swift:287` | lớp nền bấm ra ngoài để đóng menu |
| `Report/ReportCanvas.swift:45` | nền trang, bấm để bỏ chọn |
| `Report/ReportCanvas.swift:138` | nền trang, bấm để bỏ chọn |
| `Shell/GetDataDialog.swift:323` | cùng phần tử đã có biHover ở trên (bấm đúp và bấm đơn) |
| `Visuals/Charts/CartesianChart.swift:1247` | biểu đồ hiện tooltip khi rê chuột lên điểm dữ liệu |
| `Visuals/Charts/DonutChart.swift:610` | biểu đồ hiện tooltip khi rê chuột lên điểm dữ liệu |
| `Visuals/Charts/FunnelChart.swift:160` | biểu đồ hiện tooltip khi rê chuột lên điểm dữ liệu |
| `Visuals/Charts/RibbonChart.swift:165` | biểu đồ hiện tooltip khi rê chuột lên điểm dữ liệu |
| `Visuals/Charts/ScatterChart.swift:229` | biểu đồ hiện tooltip khi rê chuột lên điểm dữ liệu |
| `Visuals/Charts/Treemap.swift:482` | biểu đồ hiện tooltip khi rê chuột lên điểm dữ liệu |
| `Visuals/Charts/WaterfallChart.swift:189` | biểu đồ hiện tooltip khi rê chuột lên điểm dữ liệu |
| `Visuals/Map/GeoMapView.swift:244` | biểu đồ hiện tooltip khi rê chuột lên điểm dữ liệu |
| `Visuals/Map/ShapeMap.swift:317` | biểu đồ hiện tooltip khi rê chuột lên điểm dữ liệu |
