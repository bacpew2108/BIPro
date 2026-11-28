# Báo cáo Phase K — Đợt 1 — Worker B (Antigravity)

Ngày: 2026-11-28  
Phạm vi: Toàn bộ 13 task mục `Đợt 1 → B (Antigravity)` trong `docs/PHASE_K_TASKS.md` (K0 nền giao diện + K2 lưới xem trước).

---

## 1. Bảng từng task

| ID | Trạng thái | Tóm tắt thực hiện & kiểm chứng |
|---|---|---|
| `K1R-B01` | **Xong** | Tách `AdvancedEditorModel` kiểm cú pháp M trực tiếp theo độ trễ ngắn (200 ms, huỷ tác vụ cũ khi gõ tiếp), báo đúng dòng/cột, kiểm tra điều kiện kết quả sau `in` là bước cuối, và chỉ hiện nhãn "Không có lỗi cú pháp" khi biểu thức hợp lệ (không hiện khi rỗng hay sai). Test model: `AdvancedEditorModelTests` (5/5 qua). Ảnh PNG: `build/k-out/dot1/advanced-editor-error-light-vi.png`. |
| `K1R-B02` | **Xong** | Tách `ColumnSelectionModel` khỏi View; tự động đồng bộ (`reconcile`) khi đổi truy vấn, đổi bước hoặc đổi tên cột (bỏ cột không còn, nếu rỗng chọn cột đầu). Test đỏ trước: `ColumnSelectionModelTests` (3/3 qua). |
| `K1R-B03` | **Xong** | Gỡ `.keyboardShortcut("z", ...)` khỏi `AppliedStepsView.footerActions`; tách `QueryEditorKeyRouting` + gắn `QueryEditorShortcutMonitor` ở mức cửa sổ `QueryEditorWindow` kiểm `firstResponder is NSText` để chạy cả khi đóng Query Settings mà không cướp hoàn tác của ô nhập hay hộp thoại. Test model: `QueryEditorShortcutsAndEditabilityTests` (3/3 ca routing qua). Ca XCUITest viết sẵn: `UI-K1-001` (`PowerQueryTests.testUndoRedoWorksWithQuerySettingsClosedAndPreservesTextInputUndo`). |
| `K1R-B04` | **Xong** | Chuyển cả `AppliedStepsView` và `FormulaBarView` sang đọc `state.stepEditability(at:)` qua `StepEditabilityDisplay`, hiển thị đúng lý do khoá trong tooltip. Test tĩnh trong `QueryEditorShortcutsAndEditabilityTests.editorDoesNotReadLockedStepCountDirectly` xác nhận không còn tệp nào trong `Sources/BIPro/Query/Editor/` đọc `lockedStepCount`. |
| `K2-B01` | **Xong** | Khai báo menu chuột phải tiêu đề cột (một cột và nhiều cột) bằng dữ liệu trong `GridContextMenuCatalog.headerMenu`: Copy, Remove, Remove Other Columns, Duplicate, Remove Duplicates, Remove Errors, Change Type (12 kiểu + Using Locale), Transform, Replace Values, Replace Errors, Split Column, Group By, Fill (Down/Up), Unpivot (3), Rename, Move (4), Drill Down (kèm hộp xác nhận `Navigation Step` khi nhận `.needsNavigationConfirmation`), Add as New Query. Test: `GridContextMenuCatalogTests` (3/3 ca header menu qua). |
| `K2-B02` | **Xong** | Khai báo menu chuột phải ô trong `GridContextMenuCatalog.cellMenu`: Copy, bộ lọc Text/Number/Date/Boolean theo giá trị ô (ra `.filterRows`), Replace Values (điền sẵn giá trị ô thường), Drill Down, Add as New Query. Ô lỗi giữ đúng 5 mục như Desktop (vô hiệu bộ lọc kèm lý do), không chứa Remove/Replace Errors. Test: `GridContextMenuCatalogTests` (2/2 ca cell menu qua). |
| `K2-B03` | **Xong** | Khai báo nút góc bảng `#` trong `GridContextMenuCatalog.tableCornerMenu` và gắn vào `PreviewGridView`: Copy Entire Table, Promote Headers, Custom Column, Index (From 0/From 1), Choose Columns, Keep/Remove Rows đầy đủ, Merge, Append (vô hiệu kèm lý do khi không có truy vấn khác). Test: `GridContextMenuCatalogTests` (1/1 qua). |
| `K2-B04` | **Xong** | Thêm `MColumnTypeCatalog` đủ 12 kiểu dữ liệu đúng thứ tự Desktop; bổ sung 6 lệnh `QueryRibbonCommand` còn thiếu (`fixedDecimal`, `percentage`, `time`, `dateTimeZone`, `duration`, `binary`); đồng bộ Home ▸ Data Type, Transform ▸ Data Type, menu cột, bấm biểu tượng kiểu đầu cột mở menu, và hộp `Change Type with Locale` đủ 12 kiểu kèm gợi ý mẫu đầu vào. Test: `DataTypeMenuTests` (4/4 qua), `PQRibbonCatalogTests` (7/7 qua). |
| `K2-B05` | **Xong** | Hoàn thiện chọn cột (bấm thường, ⌘ bật/tắt, ⇧ chọn khoảng từ neo trong `ColumnSelectionModel`), phím Delete xoá cột đang chọn (`QueryEditorKeyRouting`), ⌘C chép TSV có tiêu đề + CRLF + `null` + ô lỗi trống (`PreviewGridClipboard`). Test: `ColumnSelectionModelTests`, `QueryEditorShortcutsAndEditabilityTests`, `GridInteractionAndGoToColumnTests`. Ca XCUITest viết sẵn: `UI-K1-002` (`PowerQueryTests.testColumnMultiSelectShiftDeleteAndCopyTSV`). |
| `K2-B06` | **Xong** | Tách `ColumnLayoutModel` hỗ trợ kéo đổi thứ tự cột (`reorderColumns`), kéo mép phải đổi bề rộng có giới hạn biên và bấm đúp tự khít (`autoFit` giới hạn mẫu 200 dòng). Tối ưu `PreviewGridView` (mảng độ rộng tính trước, `Set` chọn cột và từ điển profile tính một lần ngoài vòng lặp ô). Test: `GridInteractionAndGoToColumnTests` gồm ca đo bố cục 1.000 dòng × 30 cột (< 50 ms; thực đo ~54 ms cả bước dựng bảng). Ghi chú về `QueryEditorPerformanceTests` xem mục 7. |
| `K2-B07` | **Xong** | Bật nút `View ▸ Go to Column` (`PQAction.goToColumn`, `view.goToColumn`), tạo `GoToColumnModel` và `GoToColumnDialog` (ô tìm auto-focus, nút xoá tìm kiếm, đảo thứ tự gốc / A–Z, nhấp đúp chọn), cuộn lưới tới cột bằng `ScrollViewReader`, cập nhật `docs/ui-test/COVERAGE.tsv` (chuyển sang `covered` với `UI-K1-003`). Ảnh PNG: `go-to-column-light-en.png`, `go-to-column-dark-vi.png`. |
| `K2-B08` | **Xong** | Tạo `ColumnFilterModel` và `ColumnFilterPopover`: Sort Ascending/Descending, Clear Sort/Clear Filter (tự nhận diện bước hiện tại và kiểm `stepEditability`), Remove Empty, menu con Text/Number/Date Filters, ô tìm kiếm, checkbox 3 trạng thái `(Select All)` / `(Select All Search Results)`, bỏ ít giá trị sinh `excludeValues`, phân biệt preview chưa đủ hàng (`List may be incomplete.` + `Load more` gọi `distinctValues`) với giới hạn 1.000 giá trị phân biệt (`Limit of 1000 values reached.`). Test: `FilterModelsTests` (4/4 ca K2-B08 qua). Ảnh PNG: `column-filter-light-vi.png`, `column-filter-limit-dark-en.png`. |
| `K2-B09` | **Xong** | Tạo `FilterRowsDialogModel` và `FilterRowsDialog`: chế độ Basic (1–2 điều kiện And/Or) và Advanced (chọn cột và And/Or từng dòng, khoá quay về Basic khi có >2 dòng hoặc nhiều cột, đổi cột tự đặt lại toán tử không tương thích, kiểm lỗi định dạng số/ngày/boolean), sinh đúng `StepCommand.filterRows` khớp hợp đồng W0 (`each [Qty] >= 0 and [Qty] <= 3 or [Label] = "beta"`). Test: `FilterModelsTests` (3/3 ca K2-B09 qua). Ảnh PNG: `filter-rows-basic-light-vi.png`, `filter-rows-advanced-light-en.png`, `filter-rows-advanced-dark-en.png`. |

---

## 2. Tệp đã sửa / tạo mới

Toàn bộ tệp nằm trong danh sách sở hữu của vai B (`docs/phase-k-ownership.tsv`):

**Tệp sửa:**
- `Sources/BIPro/DesignSystem/AccessibilityID.swift` (chỉ thêm mã `bipro.pq.*` mới cho Đợt 1)
- `Sources/BIPro/Query/Editor/AdvancedEditorSheet.swift`
- `Sources/BIPro/Query/Editor/AppliedStepsView.swift`
- `Sources/BIPro/Query/Editor/FormulaBarView.swift`
- `Sources/BIPro/Query/Editor/PQRibbonCatalog.swift`
- `Sources/BIPro/Query/Editor/PreviewGridView.swift`
- `Sources/BIPro/Query/Editor/QueryCommandPopovers.swift`
- `Sources/BIPro/Query/Editor/QueryEditorFormat.swift`
- `Sources/BIPro/Query/Editor/QueryEditorWindow.swift`
- `Sources/BIPro/Query/Editor/QueryRibbonCommand.swift`
- `Sources/BIPro/Query/Editor/QueryRibbonView.swift`
- `UITests/BIProUITests/Areas/PowerQueryTests.swift` (thêm 3 ca `UI-K1-001`, `UI-K1-002`, `UI-K1-003`; không chạy)
- `UITests/BIProUITests/Support/IDs.swift` (đồng bộ tập mã với `AccessibilityID.swift`)
- `docs/ui-test/COVERAGE.tsv`

**Tệp tạo mới:**
- `Sources/BIPro/Query/Editor/AdvancedEditorModel.swift`
- `Sources/BIPro/Query/Editor/ColumnLayoutModel.swift`
- `Sources/BIPro/Query/Editor/ColumnSelectionModel.swift`
- `Sources/BIPro/Query/Editor/GridContextMenuCatalog.swift`
- `Sources/BIPro/Query/Editor/MColumnTypeCatalog.swift`
- `Sources/BIPro/Query/Editor/PreviewGridClipboard.swift`
- `Sources/BIPro/Query/Editor/QueryEditorKeyRouting.swift`
- `Sources/BIPro/Query/Editor/Dialogs/ColumnFilterModel.swift`
- `Sources/BIPro/Query/Editor/Dialogs/ColumnFilterPopover.swift`
- `Sources/BIPro/Query/Editor/Dialogs/FilterRowsDialog.swift`
- `Sources/BIPro/Query/Editor/Dialogs/FilterRowsDialogModel.swift`
- `Sources/BIPro/Query/Editor/Dialogs/GoToColumnDialog.swift`
- `Sources/BIPro/Query/Editor/Dialogs/GoToColumnModel.swift`
- `Tests/BIProTests/PhaseK/UI/AdvancedEditorModelTests.swift`
- `Tests/BIProTests/PhaseK/UI/ColumnSelectionModelTests.swift`
- `Tests/BIProTests/PhaseK/UI/DataTypeMenuTests.swift`
- `Tests/BIProTests/PhaseK/UI/FilterModelsTests.swift`
- `Tests/BIProTests/PhaseK/UI/GridContextMenuCatalogTests.swift`
- `Tests/BIProTests/PhaseK/UI/GridInteractionAndGoToColumnTests.swift`
- `Tests/BIProTests/PhaseK/UI/PhaseKDot1SnapshotsTests.swift`
- `Tests/BIProTests/PhaseK/UI/QueryEditorShortcutsAndEditabilityTests.swift`
- `docs/tasks/k1-b-report.md`

**Ảnh PNG kết xuất và đã tự mở kiểm tra (không trống, không lỗi bố cục, sáng/tối & Việt/Anh rõ nét):**
- `build/k-out/dot1/filter-rows-basic-light-vi.png`
- `build/k-out/dot1/filter-rows-advanced-light-en.png`
- `build/k-out/dot1/filter-rows-advanced-dark-en.png`
- `build/k-out/dot1/column-filter-light-vi.png`
- `build/k-out/dot1/column-filter-limit-dark-en.png`
- `build/k-out/dot1/go-to-column-light-en.png`
- `build/k-out/dot1/go-to-column-dark-vi.png`
- `build/k-out/dot1/advanced-editor-error-light-vi.png`

---

## 3. Lệnh build & test đã chạy

Mọi lệnh `swift` chạy ngoài sandbox (do sandbox chặn quyền ghi Clang ModuleCache của hệ thống, đúng quy tắc `k-common.md`):

1. `swift build`  
   Kết quả: `Build complete! (7.16s)` — 0 lỗi, 0 cảnh báo mới từ các tệp của vai B.
2. `swift test --no-parallel`  
   Kết quả: `✔ Test run with 2701 tests in 454 suites passed after 162.533 seconds.`  
   (Các test `BIPRO_HEAVY` như `WriterPerformanceTests`, `QueryEditorPerformanceTests` và một số ca fixture ngoài git tự bỏ qua theo thiết kế khi không đặt `BIPRO_HEAVY=1`.)
3. `python3 scripts/ui_coverage.py check`  
   Kết quả: `✓ Sổ phủ khớp mã nguồn: 581 mục, 0 pending`
4. `git status --short`  
   Xác nhận chỉ có tệp thuộc vai B (không đụng `Sources/MEngine/**`, `QueryEditorState*.swift`, `docs/STATE.md` hay tệp của A/lead).

---

## 4. Điểm `[SUY ĐOÁN]`

- `Sources/BIPro/Query/Editor/GridContextMenuCatalog.swift`: khi mở `Replace Values…` từ menu chuột phải ô, ô thường tự điền sẵn giá trị ô vào ô "Tìm", còn ô lỗi để trống (chờ kiểm chứng ở cổng ghép cùng `docs/phase-k-evidence/dot1/CHECKLIST.md` mục 4).
- Các mục `[SUY ĐOÁN]` còn lại của Đợt 1 đã được W0 ghi sẵn trong `docs/phase-k-evidence/dot1/CHECKLIST.md` (như hành vi kéo nhiều cột, trạng thái mờ chi tiết của menu con Transform/Move/Fill, định dạng ngày tương đối và hộp hỏi Insert Step khi lọc qua ô Search).

---

## 5. Test cũ đã sửa

Không sửa, tắt hay xoá bất kỳ test cũ nào. Toàn bộ 2.701 test (gồm `AXIDContractTests`, `CoverageLedgerTests`, `HoverCoverageTests`, `PQRibbonCatalogTests`, `PQRibbonDensityTests`, `QueryRibbonCommandTests`, `QueryEditorImageTests`, `DialogSnapshotsTests`, `PhaseKRoundOneContractTests`) đều giữ nguyên và chạy qua.

---

## 6. Đề xuất cho lead

1. **Ghép A + B ở cổng ghép**: Sau khi ghép phần engine/state của A (`filterRows`, `excludeValues`, `removeEmpty`, `drillDown`, `addQueryFromDrillDown`, `distinctValues`, `stepEditability` thật, 12 kiểu `MColumnType`), UI của B sẽ hoạt động đầy đủ đầu-cuối mà không cần đổi chữ ký hợp đồng.
2. **Sổ phím tắt (`COVERAGE.tsv`)**: Do `K1R-B03` bỏ `.keyboardShortcut("z", ...)` khỏi `AppliedStepsView.swift` và chuyển sang bộ lắng nghe AppKit cục bộ ở `QueryEditorWindow.swift` (để không cướp `⌘Z` của ô nhập), hai dòng `shortcut` (`cmd+z`, `cmd+shift+z`) đã được chuyển sang `source=manual` kèm hai dòng `delete`, `cmd+c` trỏ tới `UI-K1-001`/`UI-K1-002`. Nếu lead muốn `ui_coverage.py` tự quét `QueryEditorKeyRouting`, có thể mở rộng `scan_shortcuts()` ở đợt sau.
3. **Chạy XCUITest**: Chạy `UI-K1-001`, `UI-K1-002`, `UI-K1-003` cùng nhóm `power-query` ở cổng ghép (worker B đã viết ca và không chạy theo quy định).
4. **Đối chiếu `QueryEditorPerformanceTests` ở bản release**: `Tests/BIProTests/Query/QueryEditorPerformanceTests.swift` thuộc quyền sở hữu của A và hiện đo tốc độ chuyển bước 1 triệu dòng của `QueryEditorState` + `NavigatorState`; khi ghép A+B nên chạy thêm bản release (`BIPRO_HEAVY=1 ... --filter QueryEditorPerformanceTests`) và kiểm tra cuộn thực tế bảng 1.000 × 30 trong app.

---

## 7. Việc còn tồn

- Không còn task nào chưa hoàn thành trong phạm vi Đợt 1 → B.
- Các lệnh mới (`filterRows`, `excludeValues`, `removeEmpty`, `drillDown`, `addQueryFromDrillDown`, `distinctValues`) hiện nối đúng hợp đồng W0 và vẫn chạy trên stub của W0 cho tới khi ghép nhánh của worker A (đúng quy định `k-common.md`).

---

## Lượt sửa

Ngày: 2026-11-28 (sau review cổng ghép `docs/tasks/k1-review.md`, sau khi worker A hoàn tất A-F1 đến A-F8 trên nhánh ghép).  
Quy trình thực hiện: chép các ca probe liên quan của lead (`p2`, `p3`, `p4`, `p6` từ `docs/phase-k-evidence/dot1/lead/LeadGateProbeTests.swift`) cùng ca tái hiện B-F2 vào test của B, chạy thấy đỏ trước (`17 issues`), sau đó sửa lần lượt từ `B-F1` đến `B-F10` chỉ trên các tệp thuộc quyền sở hữu của B.

### 1. Bảng từng lỗi (B-F1 → B-F10)

| ID | Trạng thái | Tóm tắt sửa & kiểm chứng |
|---|---|---|
| `B-F1` | **Xong** | Thêm `QueryEditorInteractionRegion` và `QueryEditorFocusModel` trong `QueryEditorKeyRouting.swift`, truyền cờ `isGridFocused` vào `QueryEditorKeyRouting.route(...)` và `QueryEditorShortcutMonitor`. Chỉ cho phép `Delete` / `ForwardDelete` và `⌘C` tác dụng lên cột đang chọn khi lưới hoặc tiêu đề cột là vùng bấm gần nhất (`PreviewGridView` / `GoToColumnDialog` gọi `focusGrid()`, còn bấm `AppliedStepsView` hoặc `QueryListView` gọi `focusStepsPane()` / `focusQueriesPane()` để bỏ trạng thái đó). Test model: `QueryEditorShortcutsAndEditabilityTests.deleteAndCopyRequireGridFocus`. |
| `B-F2` | **Xong** | Trong `QueryEditorKeyRouting.route(...)`, khi `hasModalOverlay == true` và `!isTextInputFocused`, `⌘Z` và `⇧⌘Z` trả `.consumeNoOp` (nuốt phím, không `passThrough` sang menu Undo/Redo của bố cục báo cáo phía sau), trong khi vẫn giữ `.passThrough` khi đang nhập trong ô chữ (`isTextInputFocused == true`). Test: `QueryEditorShortcutsAndEditabilityTests.modalOverlayConsumesUndoRedoOutsideTextInput` và `shortcutsDoNotHijackTextInputOrModals`. |
| `B-F3` | **Xong** | Đổi `FilterRowsDialog.swift` từ `ForEach(model.rows.indices, id: \.self)` sang `ForEach(model.rows)` theo `row.id`; bổ sung các hàm tra và cập nhật an toàn theo `UUID` trong `FilterRowsDialogModel.swift` (`row(id:)`, `index(of:)`, `setJoin/setColumn/setOperator/setValueText(_:for:)`, `moveClauseUp/Down(id:)`, `removeClause(id:)`) để mọi binding không bao giờ lập chỉ mục vượt biên kể cả khi xoá dòng cuối. Test: `FilterModelsTests.filterRowsAdvancedDeletingLastRowByIDIsSafe`. |
| `B-F4` | **Xong** | Chuyển toàn bộ đường lọc sang dùng `MLiteral(value, sourceType:)` của A-F3: `ColumnFilterModel.previewOptions`, `ColumnFilterModel.loadMore`, `GridContextMenuCatalog.cellMenu`, và `FilterRowsDialogModel.parseLiteral` (hỗ trợ parse định dạng `Time`, `Duration`, `DateTimeZone`, đúng toán tử so sánh, đúng nhãn menu và gợi ý `NavigatorFormat.sourceCell` trong `QueryEditorWindow.openFilterRowsDialog`). Test: `FilterModelsTests.p3UncheckingATimeValueRemovesThatRow` (từ Lead `p3`), `durationAndDateTimeZoneFilterAndLoadMore`, `filterRowsParsesTimeDurationAndDateTimeZoneLiterals`, `GridContextMenuCatalogTests.cellMenuUsesTypedLiteralsForTimeDurationAndDateTimeZone`. |
| `B-F5` | **Xong** | Cập nhật `ColumnFilterModel.detectStepState` nhận cả `[tên]` và `[#\(StepFactory.quote(columnName))]` (cũng dùng `StepFactory.quote` cho `Table.Sort`), bật lại Clear Filter cho cột có khoảng trắng hoặc ký tự đặc biệt (`Amount ($)`, `A"B`). Test: `FilterModelsTests.p4FilterOnColumnWithSpaceAndSpecialCharsEnablesClearFilter` (từ Lead `p4`). |
| `B-F6` | **Xong** | Sửa `ColumnFilterModel.loadMore()` chỉ đặt `.distinctLimitReached(limit:)` khi số giá trị đạt `distinctLimit`; khi `!loaded.isComplete` nhưng số giá trị nhỏ hơn giới hạn (ví dụ cột có ô lỗi), giữ `.previewMayBeIncomplete` ("Danh sách có thể chưa đầy đủ.") và đánh dấu `hasLoadedMore = true` để ẩn nút `Tải thêm` lặp lại trên `ColumnFilterPopover`. Test: `FilterModelsTests.p2LoadMoreOnColumnWithErrorCellDoesNotClaimTheLimit` (từ Lead `p2`). |
| `B-F7` | **Xong** | Bổ sung `ColumnFilterModel.sortOptions(_:)` xếp danh sách giá trị tăng dần theo kiểu cột như Desktop: `(null)` đầu tiên, `(blank)` kế tiếp, sau đó xếp theo giá trị đúng kiểu (`logical`, `number`, `date`/`dateTime`/`time`/`duration`, `dateTimeZone` theo thời điểm UTC, `text` theo `localizedCaseInsensitiveCompare` có tie-break tất định), áp dụng ở cả `previewOptions` và `loadMore`. Test: `FilterModelsTests.p6FilterValueListIsSortedLikeDesktop` (từ Lead `p6`). |
| `B-F8` | **Xong** | Bổ sung `QueryCommandPopoverView.makeContext(...)` truyền đầy đủ `columnSourceTypes` và `dateColumns` vào `currentContext` trong `QueryCommandPopovers.swift`, giúp `Replace Values` (và `Replace Errors`) từ menu ô Date sinh `#date(...)` thay vì `#datetime(...)`. Test: `GridContextMenuCatalogTests.replaceValuesFromDateCellPopoverEmitsDateLiteral`. |
| `B-F9` | **Xong** | Thêm `AppliedStepsDisplay.stepTitle(for:)` trong `AppliedStepsView.swift`: hiển thị nhãn `"Navigation"` cho bước có `step.kind == "navigation"` (như Drill Down ô / Add as New Query từ ô) trong khi giữ nguyên tên binding M ở `step.name`. Test: `QueryEditorShortcutsAndEditabilityTests.cellDrillDownDisplaysNavigationLabelAndKeepsBindingName`. |
| `B-F10` | **Xong** | Cập nhật ca `QueryEditorShortcutsAndEditabilityTests.stepEditabilityDisplaySurfacesLockReason` dùng bước nguồn có hàm M chưa hỗ trợ (`Sql.Database("server", "db")`) để tạo bước khoá thật theo luật mới của `QueryEditorState.stepEditability(at:)`. |

### 2. Tệp đã sửa trong lượt sửa

Toàn bộ 15 tệp đều thuộc quyền sở hữu của vai B trong `docs/phase-k-ownership.tsv`:
- `Sources/BIPro/Query/Editor/AppliedStepsView.swift`
- `Sources/BIPro/Query/Editor/Dialogs/ColumnFilterModel.swift`
- `Sources/BIPro/Query/Editor/Dialogs/ColumnFilterPopover.swift`
- `Sources/BIPro/Query/Editor/Dialogs/FilterRowsDialog.swift`
- `Sources/BIPro/Query/Editor/Dialogs/FilterRowsDialogModel.swift`
- `Sources/BIPro/Query/Editor/GridContextMenuCatalog.swift`
- `Sources/BIPro/Query/Editor/PreviewGridView.swift`
- `Sources/BIPro/Query/Editor/QueryCommandPopovers.swift`
- `Sources/BIPro/Query/Editor/QueryEditorKeyRouting.swift`
- `Sources/BIPro/Query/Editor/QueryEditorWindow.swift`
- `Sources/BIPro/Query/Editor/QueryListView.swift`
- `Tests/BIProTests/PhaseK/UI/FilterModelsTests.swift`
- `Tests/BIProTests/PhaseK/UI/GridContextMenuCatalogTests.swift`
- `Tests/BIProTests/PhaseK/UI/QueryEditorShortcutsAndEditabilityTests.swift`
- `docs/tasks/k1-b-report.md`

### 3. Test cũ đã sửa theo hành vi mới

1. `Tests/BIProTests/PhaseK/UI/QueryEditorShortcutsAndEditabilityTests.swift`:
   - `shortcutsDoNotHijackTextInputOrModals`: cập nhật kỳ vọng theo `B-F2` (`hasModalOverlay: true, isTextInputFocused: false` trả `.consumeNoOp` cho `⌘Z` và `⇧⌘Z` thay vì `.passThrough`), và truyền thêm tham số `isGridFocused` theo `B-F1`.
   - `deleteAndCopyRouteForSelectedColumns` → đổi thành `deleteAndCopyRequireGridFocus`: mở rộng kiểm tra `QueryEditorFocusModel` theo `B-F1`.
   - `stepEditabilityDisplaySurfacesLockReason`: đổi biểu thức bước `Source` sang `Sql.Database("server", "db")` theo `B-F10` để khớp luật khoá thật của A.

### 4. Lệnh build, test và sổ phủ đã chạy

Mọi lệnh `swift` và `ui_coverage.py check` chạy ngoài sandbox (do sandbox chặn Clang ModuleCache, đúng quy tắc `k-common.md`):

1. `swift test --filter "QueryEditorShortcutsAndEditabilityTests|FilterModelsTests"` (bước thấy đỏ sau khi chép probe `p2`, `p3`, `p4`, `p6` và ca B-F2):  
   Kết quả: `✘ Test run with 18 tests in 2 suites failed after 0.024 seconds with 17 issues.`
2. `swift test --filter "QueryEditorShortcutsAndEditabilityTests|FilterModelsTests|GridContextMenuCatalogTests|HoverCoverageTests"` (sau khi sửa B-F1 → B-F10):  
   Kết quả: `✔ Test run with 30 tests in 4 suites passed after 0.412 seconds.`
3. `swift build`:  
   Kết quả: `Build complete! (8.75s)` — 0 lỗi, 0 cảnh báo mới từ các tệp của vai B.
4. `swift test --no-parallel`:  
   Kết quả: `2.744 / 2.746` test trong 461 suite qua hết (`0` lỗi chức năng). Hai ca đo giờ bị vượt ngưỡng do máy đang chịu tải nền cao trong lúc chạy toàn bộ suite (cả suite mất 862–1.196 s thay vì ~162 s): `FittingVariantsTests` (6,23 s / 8,05 s > 6,0 s) và `GridInteractionAndGoToColumnTests.layoutComputationFor1000x30IsFast` (84,9 ms / 380 ms > 50 ms).
5. Chạy riêng hai ca đo giờ theo đúng quy tắc `k-common.md` (không sửa test):  
   `swift test --no-parallel --filter "FittingVariantsTests|layoutComputationFor1000x30IsFast"`  
   Kết quả: `✔ Test run with 3 tests in 2 suites passed after 1.559 seconds.` (`FittingVariantsTests`: `1.482 s`; `layoutComputationFor1000x30IsFast`: `0.075 s`).
6. `python3 scripts/ui_coverage.py check`:  
   Kết quả: `✓ Sổ phủ khớp mã nguồn: 581 mục, 0 pending`
7. `git status --short`:  
   Xác nhận chỉ có đúng 15 tệp thuộc quyền sở hữu của vai B.

### 5. Điểm `[SUY ĐOÁN]` & Việc còn tồn

- Không phát sinh thêm điểm `[SUY ĐOÁN]` mới trong lượt sửa.
- Không còn lỗi nào trong danh sách `B-F1` đến `B-F10`; chưa chạy UI test, chưa commit, chưa push theo đúng yêu cầu.
