# Review cổng ghép Đợt 1 Phase K (2026-11-28): chưa qua

Đầu vào: `k1-codex` (35 tệp) và `k1-agy` (36 tệp) trên `20e2a1b`. Ghép thử A rồi B ở `../PowerBINative-k1-int`; sau review đã commit từng nhánh và ghép thành `k1-ghep` tại đó, `main` chưa nhận mã.

## Kết quả cổng

| Bước | Kết quả |
|---|---|
| 1. Phạm vi tệp, diff, `/code-review` | Đúng bảng sở hữu, không chồng tệp. 10 lỗi mức quan trọng từ review, lead thêm 5 |
| 2. `swift build` | Qua |
| 2. `swift test --no-parallel` | 2.719 test, 2 lỗi ở một ca của B (kỳ vọng theo stub W0) |
| 2. Golden nặng | 119 test qua |
| 2. `ui_coverage.py check`, `build-app.sh` | Qua |
| Ngoài lệnh cổng: `QueryEditorPerformanceTests` (release) | 6 lỗi, **có sẵn trên `main`** cùng số lỗi. Chuyển bước tệ nhất 0,005 s |
| 3. UI test, 4. đối chiếu Desktop | Chưa chạy vì bước 2 chưa qua |

Test tái hiện: [LeadGateProbeTests.swift](../phase-k-evidence/dot1/lead/LeadGateProbeTests.swift), 9 ca, trượt cả 9 trên cây ghép. Trên `main`: `p1` qua; `p9` (chạy riêng cùng nội dung) qua.

## Thứ tự sửa

A sửa trước, B sửa sau, cùng ở worktree `../PowerBINative-k1-int` (nhánh ghép). Mỗi vai được giao lại một lần. Quyền tệp theo `phase-k-ownership.tsv` (đã bỏ từ đợt 2, xem lịch sử git).

## Việc của A

| ID | Lỗi | Bằng chứng | Xong khi |
|---|---|---|---|
| A-F1 | Một ô lỗi làm Close & Apply bị từ chối cho mọi truy vấn, Refresh và "Làm mới nguồn" thất bại (`QueryApply.swift` `validatedResult`, `RefreshCoordinator.swift`, `refreshSource`). Trước đợt này bảng được nạp, ô lỗi để trống; `specs/010-f-get-data-power-query-t3/spec.md:191` yêu cầu ô lỗi không làm hỏng việc nạp | `p1` | Bảng có ô lỗi nạp như trước. Chỉ từ chối khi nguồn không đọc được hoặc đánh giá dừng dở (`incompleteTable`, lỗi ném ra). Sửa test A đã thêm đang khẳng định ngược và liệt kê trong báo cáo |
| A-F2 | Cột Time, Duration, DateTimeZone, Binary: `MTables.cell` trả giá trị có kiểu nhưng nơi dựng lại cột vẫn khai theo kiểu lưu (`TableRows`, `TableJoinGroup.mType`, `Json`, `TableColumnsTypes`). Fill, Replace, Merge, Append, Expand, Group By, Pivot lỗi; đổi Time sang Date/Time hay Duration sang Decimal ra ô lỗi. Cột `time` của PostgreSQL trước đây chạy được | `p7`, `p9` | Suy kiểu M từ `sourceType` và kiểu lưu; test từng phép cho bốn kiểu |
| A-F3 | `MLiteral` không có time, duration, datetimezone nên không viết được điều kiện lọc đúng kiểu | `p3` | Thêm `public init?(_ value: StoredValue, sourceType: MSourceType?)` và các case tương ứng, sinh `#time`, `#duration`, `#datetimezone`. Được sửa `switch` trong `ColumnFilterModel.literalKey` (tệp của B) vừa đủ để biên dịch, ghi vào báo cáo |
| A-F4 | `filterRows`, `excludeValues`, `removeEmpty`, `drillDown` viết `[#"Order Id"]`, khác `filterEquals` sẵn có (`[Order Id]`) | `p4` | Tên chỉ gồm chữ, số, `_`, `.` và khoảng trắng giữa các phần thì viết `[Order Id]`, còn lại giữ `[#"…"]`. `[SUY ĐOÁN]` tới khi đối chiếu Desktop |
| A-F5 | Truy vấn đã nạp bị sửa thành list, scalar hoặc lỗi thì không tắt Enable load được: Apply đánh giá rồi từ chối, chặn luôn các truy vấn khác | `p8` | Tắt nạp không đòi kết quả là bảng không lỗi |
| A-F6 | `previewValue` gọi `cache.replay` khi không dùng bảng đã lưu (truy vấn ẩn, Enter Data, đã sửa bước nguồn, bước nguồn sớm): mỗi lần bấm bước hay đọc distinct values là đọc lại nguồn và tính lại mọi bước | Đọc mã | Dùng bộ đệm từng bước; `replay` chỉ cho trường hợp cần ngữ nghĩa lazy. Test đếm số bước phải tính |
| A-F7 | Sau Drill Down ra list, `perform` vẫn nhận lệnh bảng (ví dụ Remove Columns) và tạo bước hỏng | `p5` | Từ chối kèm lý do khi giá trị bước đang chọn không phải bảng |
| A-F8 | Có sẵn trên `main`: `QueryEditorPerformanceTests.chuyenBuocApplyStepsDuoi500ms` trượt 6 lần. Nghi do ca chuyển cả vào bước nguồn trong khi tệp nguồn giả không tồn tại, chưa xác nhận | Chạy release trên `main` | Xác nhận nguyên nhân; nếu kỳ vọng của ca sai thì sửa và ghi vào báo cáo, nếu lỗi mã thì sửa mã |

## Việc của B (sau khi A xong)

| ID | Lỗi | Bằng chứng | Xong khi |
|---|---|---|---|
| B-F1 | Phím Delete ở bất kỳ đâu ngoài ô nhập đều xoá cột dữ liệu, vì cột đầu luôn tự được chọn. Bấm một bước rồi Delete sẽ thêm Removed Columns. ⌘C bị lấy tương tự (`QueryEditorKeyRouting`) | Đọc mã | Delete và ⌘C chỉ tác dụng khi lưới hoặc tiêu đề cột là chỗ bấm gần nhất; bấm khung bước hay truy vấn thì bỏ trạng thái đó. Test model |
| B-F2 | ⌘Z, ⇧⌘Z khi đang mở hộp trong editor được `passThrough` tới menu và hoàn tác bố cục báo cáo phía sau | Đọc mã | Khi có hộp mở và không ở ô nhập thì nuốt phím |
| B-F3 | Xoá điều kiện trong Filter Rows Advanced có thể văng vì `ForEach(model.rows.indices)` và binding theo chỉ số (`FilterRowsDialog.swift`) | Đọc mã, chưa tái hiện | Lặp theo id của dòng, binding tra an toàn; test xoá dòng cuối |
| B-F4 | Lọc cột Time, Duration, DateTimeZone sinh literal `#datetime`, số hoặc chuỗi: bỏ chọn giá trị không lọc gì (cả popover, Load more, menu ô, Filter Rows) | `p3` | Dùng `MLiteral(value, sourceType:)` của A-F3 ở mọi đường |
| B-F5 | Clear Filter mờ với cột có khoảng trắng hoặc ký tự đặc biệt (`detectStepState` chỉ tìm `[tên]`) | `p4` | Nhận cả `[tên]` và `[#"tên"]` |
| B-F6 | Load more trên cột có ô lỗi báo "đã đạt giới hạn 1.000 giá trị" dù chỉ có vài giá trị | `p2` | Chỉ báo giới hạn khi số giá trị đạt giới hạn; còn lại báo danh sách có thể chưa đủ |
| B-F7 | Danh sách giá trị theo thứ tự xuất hiện; Desktop xếp tăng dần, `(null)` và `(blank)` ở đầu (`filter-list.png`, `filter-number-menu.png`) | `p6` | Xếp theo kiểu cột |
| B-F8 | Replace Values từ menu ô Date sinh `#datetime`, không thay dòng nào (`QueryCommandPopovers.currentContext` thiếu `dateColumns`) | Đọc mã | Test lệnh sinh `#date` |
| B-F9 | Bước Drill Down ô hiện tên cột; Desktop hiện `Navigation` (`QUAN-SAT.md`, mục Drill Down). A đã đặt `QueryStep.kind == "navigation"` | Đọc mã | Applied Steps hiện nhãn `Navigation`, tên binding giữ nguyên |
| B-F10 | `QueryEditorShortcutsAndEditabilityTests.stepEditabilityDisplaySurfacesLockReason` trượt sau ghép | `swift test` | Tạo ca khoá thật theo luật mới (bước nguồn dùng hàm chưa hỗ trợ) |

## Kiểm lượt sửa A (2026-11-28): đạt

21 tệp, đúng bảng sở hữu; ngoại lệ A-F3 là 3 dòng trong `ColumnFilterModel.literalKey`. Test cũ được sửa khớp hành vi mới ở bảng trên.

| Kiểm | Kết quả |
|---|---|
| `swift build` | Qua |
| `swift test --no-parallel` | 2.735 test, 2 lỗi cùng một ca của B (B-F10) |
| Golden nặng | 119 test qua |
| `QueryEditorPerformanceTests` (release) | 3/3 qua |
| `LeadGateProbeTests` | `p1`, `p4`, `p5`, `p7`, `p8`, `p9` qua; `p2`, `p3`, `p6` còn trượt, thuộc B-F6, B-F4, B-F7 |
| Probe thêm của lead | Literal Time, Duration, DateTimeZone ngẫu nhiên khớp giá trị (2.400 giá trị mỗi lượt, 3 lượt); Apply với ô lỗi và truy vấn tham chiếu qua |

Ghi nhận, không giao lại:

- Cột tên `0x` sinh `[0x]` và M báo số thập lục phân không hợp lệ (51/52 tên lạ khác qua). Do luật A-F4 của lead; tên khó gặp.
- Ngay sau Drill Down, trước khi bản xem trước tính xong, `perform` vẫn nhận lệnh bảng. Chỉ đáng kể khi nguồn chậm.
- Đối chiếu Desktop ở cổng ghép: cột tên bắt đầu bằng số (`2024`, `1.5`, hay gặp sau Pivot), hai khoảng trắng liền, dấu chấm đầu hoặc cuối. BI Pro đọc được `[tên]`, chưa biết Desktop có nhận. `[SUY ĐOÁN]`

## Kiểm lượt sửa B và chạy lại cổng ghép (2026-11-28): chưa qua

| Bước | Kết quả |
|---|---|
| Phạm vi tệp của B | 15 tệp, đúng bảng sở hữu |
| `swift build` | Qua |
| `swift test --no-parallel` | 2.746 test qua hết, gồm hai ca đo giờ B báo trượt |
| `ui_coverage.py check`, golden nặng, hiệu năng, `build-app.sh` | 581 mục 0 pending; 119 qua; 3/3 qua; đóng gói được |
| `LeadGateProbeTests` | 9/9 qua |
| `/code-review` (medium) trên diff lượt sửa | 7 mục, gộp vào bảng dưới |
| UI test, đối chiếu Desktop | Chưa chạy |

Test tái hiện (khẳng định hành vi đúng, đang trượt): [LeadFixBProbeTests.swift](../phase-k-evidence/dot1/lead/LeadFixBProbeTests.swift), [LeadReviewProbeTests.swift](../phase-k-evidence/dot1/lead/LeadReviewProbeTests.swift).

Nên sửa trước khi ghép vào `main`:

| ID | Lỗi | Nguồn gốc | Bằng chứng |
|---|---|---|---|
| G-1 | Chèn, đổi tên, xoá bước hay đổi tên truy vấn sửa nhầm từ thứ hai trở đi trong `[Lead Source]` (`MQuery.rewrite` chỉ bỏ qua từ ngay sau `[`). Chèn bước sau `Source` làm hỏng cú pháp; đổi tên truy vấn `Sales` thành `Revenue` biến `[Total Sales]` thành `[Total Revenue]`, trỏ sang cột khác | Có trên `main` với bộ lọc theo giá trị và M viết trần; A-F4 (luật của lead) mở rộng sang 4 lệnh | Tái hiện chèn bước (5 lệnh) và đổi tên truy vấn; xoá, đổi tên bước: đọc mã |
| G-2 | Applied Steps hiện `Navigation` cho mọi bước JSON (`Converted to Table`, `Expanded Column1`) và che tên đã đổi, vì `JsonQuery` cũng dùng `kind == "navigation"` | Mới, do B-F9; đặc tả của lead thiếu | `jsonStepsKeepTheirNames`, `renamedNavigationStepShowsTheNewName` |
| G-3 | Một phần giá trị Time tròn giây hiện sai (06:03:51 thành `06:03:50.1`) ở lưới và Navigator (`NavigatorFormat.sourceCell`); chọn gợi ý đó trong Filter Rows lọc sai dòng | Có trên `main` từ `c3e7651` | 123/2.000 giá trị ngẫu nhiên; `filterRowsAcceptsEveryGridSuggestion` |
| G-4 | Delete vẫn xoá cột ngoài ý muốn: bấm ô dữ liệu rồi Delete xoá cột đang chọn sẵn, không phải cột của ô; chọn menu chuột phải ở khung bước hay truy vấn không bỏ tiêu điểm lưới | B-F1 chưa đủ; đặc tả của lead cho phép "lưới" | Đọc mã |

Có thể để sau:

| ID | Lỗi | Nguồn gốc |
|---|---|---|
| G-5 | Replace Values và Replace Errors trên Time, Duration: không tạo được lệnh; Replace Values trên DateTimeZone tạo bước lỗi | Chưa bao giờ chạy đúng; đợt review trước bỏ sót |
| G-6 | Cột Binary chứa chuỗi không giải mã được (PostgreSQL `bytea_output = escape`) làm Fill Down lỗi; Merge, Append cùng đường mã | Mới, do A-F2 |
| G-7 | `type [A = text, ...]` thành bản ghi có trường tên `...` thay vì báo lỗi | Mới, do A-F4 (parser) |
| G-8 | ⌘Z trong hộp dạng sheet vẫn hoàn tác báo cáo phía sau; ⌘C sau khi bấm khung bước có thể tới lệnh Sao chép visual (chưa xác minh) | ⌘Z có sẵn; ⌘C do B-F1 |

Đối chiếu Desktop thêm: tiêu đề menu và toán tử lọc của Time, Duration, DateTimeZone, định dạng nhập `d.hh:mm:ss`, thứ tự xếp giá trị chữ. B thêm các phần này mà không ghi `[SUY ĐOÁN]`.

A và B đã dùng hết lượt giao lại. Cách sửa tiếp chờ người dùng quyết.

## Lead sửa G-1 đến G-4 (2026-11-28)

Người dùng chọn để lead tự sửa, không giao thêm lượt.

| ID | Sửa | Test |
|---|---|---|
| G-1 | `MQuery.rewrite` bỏ qua mọi token thuộc tên trường: sau `[` và sau dấu phẩy nằm trực tiếp trong `[...]` | `FieldNameRewriteTests` |
| G-2 | `Navigation` chỉ cho bước `kind` điều hướng có dạng `prev{…}[…]`; đổi tên bước thì `kind` thành `custom` | `AppliedStepsTitleTests` |
| G-3 | Chữ ô Time làm tròn cả giá trị tới 100 ns trước khi tách. `normalizedSeconds` (MEngine) cũng làm tròn tới 100 ns, nên giá trị phần lẻ từ PostgreSQL lọc khớp | `TimeCellDisplayTests` (đủ 86.400 giây, mẫu phần trăm giây và micro giây) |
| G-4 | Delete chỉ xoá đúng cột vừa bấm tiêu đề, khi nội dung đang xem chưa đổi. Mọi cú bấm chuột trong cửa sổ bỏ tiêu điểm trước, view bấm trúng lưới đặt lại. ⌘C giữ nguyên khi bấm trong lưới | `QueryEditorColumnFocusTests` |

`/code-review` (medium) trên lượt sửa đầu tìm ra 5 mục: hoàn tác bật lại Delete; mũi tên lọc và nút mở rộng đặt tiêu điểm mà không chọn cột; Time phần trăm giây lọc không khớp; ⌘C bị mất sau khi bấm ô; bấm ngoài tiêu đề không bỏ tiêu điểm. Đã sửa cả 5, không review lại lượt thứ hai.

Test cũ đã sửa: 20 lời gọi `route` trong `QueryEditorShortcutsAndEditabilityTests` thêm tham số `canDeleteColumns`, cùng giá trị `isGridFocused`.

| Cổng | Kết quả |
|---|---|
| `swift build`, `build-app.sh` | Qua |
| `swift test --no-parallel` | 2.765 test qua hết |
| Golden nặng, hiệu năng, `ui_coverage.py check` | 119 qua; 3/3 qua; 581 mục 0 pending |
| Test tái hiện của lead | Còn trượt 7 assertion: G-5 (4), G-6 (1), G-7 (1), và `renamedNavigationStepShowsTheNewName` (1) vì dựng bước bằng tay; đường đổi tên thật do `AppliedStepsTitleTests` kiểm |
| UI test, đối chiếu Desktop | Chưa chạy. Phần bắt cú bấm chuột (G-4) chỉ kiểm được bằng UI test hoặc bấm tay |

Còn để lại: G-5 đến G-8.

## UI test Power Query (2026-11-28, tại `eee3139`): chưa qua

`zsh scripts/ui-test.sh --only PowerQueryTests`: 24 ca, 17 qua, 7 trượt. Gồm một ca mới của lead cho G-4 (`testDeleteOnlyRemovesAColumnJustClickedOnItsHeader`, chưa commit). Ảnh lúc trượt ở `build/ui-test/failures/20261128T185056/`.

| ID | Lỗi | Bằng chứng |
|---|---|---|
| U-1 | Mở Power Query Editor, thanh công thức giữ tiêu điểm bàn phím và bấm tiêu đề cột không lấy lại. Delete xoá chữ công thức, ⌘C chép công thức, ⌘Z không hoàn tác bước | `testColumnMultiSelect…`, `testAppliedStepsUndoRedo`, `testUndoRedoWorksWithQuerySettingsClosed…`, `testDeleteOnlyRemoves…`; ảnh cho thấy ô công thức đang được chọn |
| U-2 | Sau lệnh Ribbon (Unpivot), thanh công thức vẫn hiện công thức bước cũ, nút ✓ sáng. Theo mã, nhấn Enter sẽ ghi công thức cũ đè lên bước mới (`FormulaBarView.commitExpression`) | 3 ca `testUnpivot…`; phần ghi đè mới đọc mã, chưa tái hiện |

Nguyên nhân (theo mã, chưa chạy UI test trên bản cũ hơn để đối chứng): trên `main` bước nguồn bị khoá nên thanh công thức là chữ chỉ đọc. Đợt 1 mở khoá các bước đó (K1, `FormulaBarView.isCurrentStepLocked` theo `stepEditability`), ô này thành `TextField` và macOS tự đưa tiêu điểm vào. Bản sửa G-1 đến G-4 không đụng tới phần này. Hành vi G-4 trên app thật vì vậy vẫn chưa kiểm được.

Chưa chạy: `PhaseJPowerQueryTests`, đối chiếu Desktop.

**Quyết định (2026-11-28):** người dùng chọn ghép `k1-ghep` vào `main` ngay, sửa U-1, U-2 sau. Ca UI test mới đi cùng và đang trượt do U-1.

## Sửa U-1, U-2, U-3 (2026-11-28): đạt

Nguyên nhân đã tái hiện bằng cửa sổ editor thật đặt ngoài màn hình (`QueryEditorTextFocusTests`): khi AppKit chuyển tiêu điểm sang ô kế tiếp, ô công thức nhận bàn phím. Đo thêm: `onCommit` của ô chữ chạy **trễ** sau khi mất tiêu điểm và chạy cả khi chữ không đổi; gửi phím Return thì ghi ngay.

| Phần | Sửa |
|---|---|
| U-1 | `QueryEditorTextFocus`: ô nhập chỉ giữ bàn phím sau khi người dùng bấm chuột hoặc gõ phím trong cửa sổ. Bấm lưới, khung bên, menu, Ribbon hay nút đóng thì ghi chữ đang gõ (Return) rồi nhả; cú bấm trong chính ô đang gõ thì giữ |
| U-2 | `FormulaDraft`: chữ chỉ ghi vào đúng truy vấn, bước và biểu thức nó được lấy ra; chữ không đổi thì không ghi. Ô tên truy vấn, đổi tên bước, truy vấn, cột bỏ qua lần ghi trễ hoặc ghi sang đối tượng khác |

`/code-review` (medium) trên bản sửa đầu: 9 mục. Đã sửa rò bộ nhớ (closure giữ view), lỗi bước khoá khi chữ không đổi, tên áp nhầm truy vấn hay bước, các đường chưa nhả bàn phím, nút X làm mất công thức đang gõ, trạng thái đổi tên bị kẹt. Không review lại lượt hai.

Để lại (cùng nhóm G-5 đến G-8): công thức sai cú pháp mất chữ khi đổi sang bước khác (có từ trước); lệnh Ribbon bấm ngay sau khi sửa công thức dùng bản xem trước cũ; công cụ trợ năng đặt tiêu điểm vào ô trước khi người dùng chạm cửa sổ sẽ bị nhả.

Cổng: `swift build`, `build-app.sh`, `ui_coverage.py check` qua; `swift test --no-parallel` 2.775 qua hết. Golden không chạy lại (không đụng engine).

### UI test sau bản sửa (2026-11-28)

| Lớp | Kết quả |
|---|---|
| `PowerQueryTests` | 22/24 qua (trước 17/24). Trượt `testColumnMultiSelectShiftDeleteAndCopyTSV`, `testDeleteOnlyRemovesAColumnJustClickedOnItsHeader` |
| `PhaseJPowerQueryTests` | 5/5 qua |

Hai ca trượt (U-3). Lượt sửa đầu cho rằng cử chỉ bấm đúp trên tên cột làm trễ; chạy lại 2 ca vẫn trượt, đã hoàn lại bản sửa đó.

Chạy ca Shift+bấm với nhật ký tạm cho thấy: cú bấm tiêu đề chỉ có tác dụng khoảng 0,4 giây sau khi nhấn chuột. Cú bấm `Region` chạy khi Shift của cú sau đã giữ (thành chọn dải), ⌘C đến trước khi cú bấm `Qty` có tác dụng (bị bỏ qua), rồi `Qty` được chọn đơn vì Shift đã nhả. Nguồn trễ là `onTapGesture` trên tiêu đề kéo được (`draggable`) — suy ra, vì bỏ bấm đúp không hết trễ.

Sửa: `ColumnHeaderPress` chọn cột ngay lúc nhấn chuột, với phím đang giữ của chính sự kiện đó; chỉ nghe, không chặn kéo, bấm đúp, menu chuột phải; tắt khi có hộp phủ lưới. Thay đổi hành vi: kéo tiêu đề để đổi thứ tự cũng chọn cột đó. `QueryEditorHeaderClickTests` (cửa sổ ngoài màn hình) bắt được một lỗi trong bản sửa đầu tiên: mọi tiêu đề nhận cú nhấn của nhau. Cổng sau sửa: 2.778 test, `ui_coverage.py check`, `build-app.sh` qua.

Chạy cả lớp `PowerQueryTests` sau bản sửa đó: 14/24, 10 ca không thấy tiêu đề cột. Hồi quy do `accessibilityAction` thêm vào tiêu đề gộp cả tiêu đề thành một `AXButton`. Sửa thành hành động có tên gắn ở chữ tên cột; `columnNamesStayTextsForAccessibility` kiểm cây trợ năng ngoài màn hình. Cổng sau sửa: 2.779 test, `ui_coverage.py check`, `build-app.sh` qua.

**UI test lượt cuối: `PowerQueryTests` 24/24, `PhaseJPowerQueryTests` 5/5.**

## Đối chiếu Desktop, phần dòng lệnh (2026-11-28): chưa qua

Chi tiết: [dot1/lead/desktop/QUAN-SAT.md](../phase-k-evidence/dot1/lead/desktop/QUAN-SAT.md). Desktop **không mở được** tệp BI Pro lưu khi có một truy vấn lọc cột tên `a.` (D-1). Bỏ truy vấn đó thì tệp mở, 18/18 bảng làm mới được và dữ liệu khớp (trừ DateTimeZone, đã hẹn K4-A04). Cần sửa: D-1, D-2 (Group By, Extract viết tên trần), D-3. Phần bấm giao diện Desktop chưa làm.

## Sửa D-1 đến D-3 và đối chiếu lại (2026-11-28): phần dòng lệnh đạt

`StepFactory.fieldSelector` thành luật chung cho Filter, Group By, Extract và Custom Column. Desktop mở tệp 23 truy vấn, làm mới 23/23, dữ liệu khớp; ca tham số và ca CSV mở được. Cổng: `swift build`, 2.783 test, `ui_coverage.py check`, golden 119, `build-app.sh` qua. UI test không chạy lại (chỉ đổi chữ M sinh ra và một chuỗi chèn ở hộp Custom Column). Còn phần đối chiếu cần bấm giao diện Desktop.

## Sửa G-5 đến G-8 (2026-11-29): đạt

| ID | Sửa | Test |
|---|---|---|
| G-5 | Replace Values và Replace Errors đọc Time, Duration, DateTimeZone bằng cùng bộ đọc với Filter Rows (`temporalLiteral`). Nhiều cột chỉ thay chung khi cùng kiểu DAX và cùng kiểu nguồn | `ReplaceTypedValuesTests` |
| G-6 | Sửa ở nguồn: PostgreSQL đổi bytea dạng `escape` sang hex lúc nạp | `byteaDangEscapeThanhDangHex` |
| G-7 | `...` cuối kiểu bản ghi là dấu kiểu mở (đặc tả M); ở chỗ khác báo lỗi cú pháp | `OpenRecordTypeTests` |
| G-8 | Lệnh menu của báo cáo (hoàn tác, cắt, chép, dán, nhân bản, căn lề, nhóm, làm mới) không chạy khi có sheet che hay có hộp modal. Đang gõ trong ô chữ thì lệnh vẫn tới ô đó | `SheetCoversReportCommandsTests` (phần nhận biết sheet), UI-K1-005 (menu thật) |

`/code-review` (medium): không có lỗi do bản sửa gây ra, 4 mục có sẵn đã sửa: ⇧⌘R chạy sau sheet; hộp chọn tệp modal; `optional ...` và `B ...` vẫn thành tên trường; Replace Values trên Binary tạo bước lỗi (nay chỉ thay được bằng null, `[SUY ĐOÁN]`). Không review lại lượt hai.

Cổng: `swift build`, 2.796 test, `ui_coverage.py check`, golden 119, `build-app.sh` qua. Perf không chạy lại.

UI test: `PowerQueryTests` 25/25, `PhaseJPowerQueryTests` 5/5. G-8 kiểm thêm trên app thật, đối chứng bằng `EditCommands.swift` bản `5ad9b55` (các ca trên hộp Manage relationships chỉ chạy tạm, không đưa vào kho):

| Lúc có hộp che | Bản cũ | Bản sửa |
|---|---|---|
| ⌘Z trong Manage relationships | Hoàn tác báo cáo | Không đổi |
| Menu Edit ▸ Undo, Paste Visual (Manage relationships, Power Query Editor) | Đổi báo cáo | Không đổi |
| ⌘V trong cả hai hộp | Không đổi | Không đổi |

⌘C sau khi bấm khung bước chưa kiểm riêng; cùng đi qua chỗ chặn đó. UI-K1-005 trượt ở bản cũ (31 → 33 visual) và qua ở bản sửa; bản đầu của ca này dùng ⌘V nên qua cả hai bản, đã viết lại. Ca viết lại chạy riêng, không chạy lại cả lớp.

Chưa kiểm trên Desktop (thêm vào phần bấm giao diện): Replace Values trên Time, Duration, DateTimeZone, Binary.

Ca tái hiện `fillDownKeepsUndecodableBinaryText` dựng bảng chứa sẵn chuỗi escape bằng tay; theo mã nó vẫn trượt (chưa chạy lại), nhưng nguồn PostgreSQL không còn tạo dữ liệu đó.

Còn để lại 3 mục của U-1 đến U-3. Công thức sai mất chữ khi đổi bước, và lệnh bấm trước khi bản xem trước tính xong (gồm ngay sau Drill Down): cần xem Desktop làm gì trước khi sửa. Tiêu điểm do công cụ trợ năng đặt bị nhả: hệ quả của bản sửa U-1.

## Đối chiếu Desktop, phần bấm giao diện (2026-11-29): chưa khớp

Chi tiết: [dot1/lead/desktop/QUAN-SAT-UI.md](../phase-k-evidence/dot1/lead/desktop/QUAN-SAT-UI.md). Khớp: M lọc và Replace Values trên Time (G-5), ô lỗi để trống hộp Replace Values, ghi công thức khi bấm ra ngoài, kéo tiêu đề cột, hộp Navigation Step. Khác: V-1–V-12. V-3 trả lời câu hỏi còn treo của U-1–U-3 (công thức sai mất chữ): Desktop giữ chữ trong bước. V-9 cho thấy phần Binary sửa ở lượt `/code-review` chưa đúng Desktop.

## Sửa khác biệt V-1–V-15 (2026-11-29)

Sửa bốn lượt theo [ba lượt xem Desktop](../phase-k-evidence/dot1/lead/desktop/QUAN-SAT-UI.md). V-1–V-6, V-8–V-14 ở `f749ac8`; lọc ngày (V-7), toán tử earliest/latest (V-6) và V-15 là phần sau commit đó.

| ID | BI Pro bây giờ | Khác Desktop hoặc `[SUY ĐOÁN]` |
|---|---|---|
| V-1 | Bước lọc theo danh sách (hay `each true`): lọc cột nào cũng sửa chính bước đó, mỗi cột một nhóm trong ngoặc, nhóm vừa sửa xuống cuối, tích lại hết thì bỏ nhóm (`ValueListFilter`). Bước khác thì thêm bước. OK không đổi gì thì không viết lại | Bước lọc **đã lưu trong tệp**: mở danh sách của cột đang bị lọc thì hỏi "đọc lại nguồn / thêm bước mới" (hộp riêng của BI Pro); cột khác thì thêm bước. Clear Filter trên bước gộp chỉ bỏ nhóm của cột đó |
| V-2 | OK của danh sách giá trị chèn bước không hỏi | Chèn giữa các bước đã lưu vẫn hỏi, kèm câu báo sẽ đọc lại nguồn |
| V-3 | Công thức sai cú pháp được ghi vào bước, preview báo lỗi | Apply bị chặn khi bước chưa lưu còn sai cú pháp (Desktop không mở được tệp có M hỏng) |
| V-4 | `0.01:00:00`; âm dưới một ngày và tròn giây là `-02:30:00` | Thời lượng bằng không, âm có phần lẻ |
| V-5 | Xếp chữ theo mã ký tự không phân biệt hoa thường (khớp hai mẫu) | |
| V-6 | Cột Time: Greater Than, Less Than, bốn mục Is Earliest…Is Not Latest; hộp Filter Rows có `is earliest`…`is not latest` | |
| V-7 | Cột `date`, `datetime`, `datetimezone`: menu đúng 19 mục và tám menu con Year…Second của Desktop; hộp Filter Rows đủ 20 toán tử, ô số và đơn vị cho `is in the next/previous`, ô chọn kỳ cho `is in …`; M và ngữ nghĩa hàm `IsIn…` khớp số đo Desktop | Tuần bắt đầu Chủ nhật (đo ở `en-US`); thứ tự ô chọn của quarter…second; Advanced không có `is in the next/previous`; số kỳ phải nguyên dương; chữ ngày chỉ nhận `yyyy-MM-dd[ HH:mm[:ss]]`; một lần chạy truy vấn dùng một mốc giờ |
| V-8 | Cột khác kiểu và cột Binary (từ Ribbon): thay chữ với `Replacer.ReplaceValue`; nhiều cột số khác kiểu thay bằng số (đã xem Desktop) | Ngày gõ vào hộp thành chữ. Replace Errors trên Binary chỉ nhận null. BI Pro giữ kiểu cột nguyên sau khi thay, Desktop đổi sang Decimal |
| V-9 | Cột Binary: không Replace Values ở menu; menu ô không Filters | |
| V-10 | Cột Time nhận `1:05 PM` | |
| V-11 | Ở bước giữa, mọi hộp của lệnh thêm bước hỏi Insert Step trước khi mở | Mới xem Replace Values, Replace Errors, Filter Rows, Group By. Mở cột lồng (Expand) chưa đổi |
| V-12 | Đang sửa công thức thì lệnh biến đổi, Refresh Preview, Merge, Append mờ | Menu chuột phải của lưới ghi công thức trước khi mở |
| V-13 | (Select All) trung gian bỏ tích hết; OK loại mọi giá trị đang liệt kê | Khi đang Search mà không tích gì thì OK vẫn tắt |
| V-14 | Menu nhiều cột không còn Replace Errors | |
| V-15 | Menu nhiều cột số có Sum, Product (`List.Sum`, `List.Product`) đúng M và tên bước của Desktop | Desktop đặt sau Merge Columns (BI Pro làm ở đợt 2). `List.Product` bỏ qua null lẫn trong dòng |

Kèm theo: lệnh Ribbon bấm khi bản xem trước đang tính thì chờ (một lệnh), bỏ nếu người dùng đổi bước hay mở hộp khác.

`/code-review` (medium) ba lượt: 7, 5 và 3 lỗi đáng kể, đều do bản sửa gây ra, đã sửa; các mục nhỏ đã xử lý. Không review lại sau lượt ba. Chưa có test: hộp lọc hiện muộn, hàng đợi lệnh Ribbon và hộp hỏi đọc nguồn ở tầng cửa sổ (chỉ kiểm phần trạng thái).

Test cũ đã sửa vì đổi hành vi: `QueryEditorStateTests.xoaDoiTenVaSuaBieuThuc`, `QueryEditorTextFocusTests` ca công thức sai (V-3), `FilterModelsTests` ca Chọn tất cả (V-13), `QueryRibbonCommandTests` ca Date với DateTime và ba ca `ReplaceTypedValuesTests` (V-8). Lượt lọc ngày: `DesktopMatchTests.dateColumnMenusFollowDesktop` (chỉ còn kiểm tiêu đề, mục menu chuyển sang `DateFilterTests`) và `timeColumnsUseGreaterAndLessThan` (thêm bốn toán tử).

Cổng: `swift build`, 2.839 test, `ui_coverage.py check`, golden 119, perf 3/3, `build-app.sh` qua. UI test (2026-11-29): `PowerQueryTests` 27/27, `PhaseJPowerQueryTests` 5/5, `GetDataTests` 8/8. Lượt đầu trượt UI-K1-006 và UI-K1-007 mới thêm: (1) lỗi của app có từ trước, dòng trong hộp lọc cột dùng `.buttonStyle(.plain)` nên bấm vào khoảng trống giữa tên và số đếm không ăn, đã đổi sang `.biPlain(.row)`; (2) UI-K1-007 bấm Close & Apply khi đang ở tab Transform, đã sửa test. Hai ca đó chạy lại riêng và qua; các ca khác chạy trước sửa (2). Sau cả hai sửa: 2.839 test, `ui_coverage.py check`, `build-app.sh` qua.

Lượt lọc ngày: `/code-review` (medium) một lượt, 5 mục (sập khi ngày ngoài phạm vi; `datetimezone` sai ngày ở máy có giờ mùa hè; chữ ngày đọc sai lặng lẽ; mỗi dòng một mốc giờ; lỗi ô bị đổi thành lỗi kiểu trong `List.Sum`/`Product`), đã sửa, không review lại. Cổng: 2.858 test, `ui_coverage.py check`, golden 119, perf 3/3, `build-app.sh` qua. Đối chiếu PBIX trên Desktop: khớp 16/16 trước và sau làm mới ([QUAN-SAT.md](../phase-k-evidence/dot1/lead/desktop/QUAN-SAT.md), lượt 3; chạy trước khi sửa 5 mục review, các sửa đó không đổi M được ghi). UI test (2026-11-29, 17:50): `PowerQueryTests` 26/28, `PhaseJPowerQueryTests` 4/5, `GetDataTests` 8/8; UI-K1-006 đến UI-K1-008 qua. Trượt `testApplyKeepsEditorOpen` (nút Home ở x = -1678, không bấm được), `testReportMenuCommandsDoNotRunBehindTheEditor` (không thấy cửa sổ chính khi mở Nhom6), `testDisabledItemsHaveTooltips` (OCR đọc `yet` thành `vet`). Lượt này cửa sổ app mở trên màn hình ngoài 1080p (ảnh 1x thay vì Retina). Chạy lại riêng ba ca (cùng mã, màn hình ngoài vẫn nối) qua 3/3, nên ba lớp đã qua đủ 41/41 ca. Nguyên nhân nghi do vị trí cửa sổ ở máy nhiều màn hình, chưa xác nhận. **Đợt 1 đạt cổng ghép.**

## Prompt giao lại

Mở agent trong `../PowerBINative-k1-int` (nhánh `k1-ghep`). A xong, lead kiểm và commit rồi mới chạy B.

A (Codex):

```text
Bạn là worker A, Phase K đợt 1, lượt sửa sau review. Đọc docs/tasks/k-common.md, docs/tasks/k1-review.md và docs/phase-k-ownership.tsv. Làm A-F1 đến A-F8 theo thứ tự. Chép các ca liên quan trong docs/phase-k-evidence/dot1/lead/LeadGateProbeTests.swift vào test của bạn, thấy đỏ rồi mới sửa. Chỉ sửa tệp owner A, trừ ngoại lệ ghi ở A-F3. Xong khi swift build, swift test --no-parallel (chỉ được còn ca của B ghi ở B-F10) và golden nặng qua. Ghi thêm mục "Lượt sửa" vào docs/tasks/k1-a-report.md. Không commit, không push, không tải gì từ mạng. Trả lời bằng tiếng Việt.
```

B (Antigravity):

```text
Bạn là worker B, Phase K đợt 1, lượt sửa sau review. A đã sửa xong trong worktree này. Đọc docs/tasks/k-common.md, docs/tasks/k1-review.md và docs/phase-k-ownership.tsv. Làm B-F1 đến B-F10 theo thứ tự. Chép các ca liên quan trong docs/phase-k-evidence/dot1/lead/LeadGateProbeTests.swift vào test của bạn, thấy đỏ rồi mới sửa. Chỉ sửa tệp owner B. Xong khi swift build, swift test --no-parallel qua hết và python3 scripts/ui_coverage.py check qua. Ghi thêm mục "Lượt sửa" vào docs/tasks/k1-b-report.md. Không chạy UI test, không commit, không push, không tải gì từ mạng. Trả lời bằng tiếng Việt.
```
