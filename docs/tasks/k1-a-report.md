# Báo cáo Phase K Đợt 1, worker A

## Công việc

| ID | Trạng thái | Kết quả |
|---|---|---|
| K1R-A01 | Xong | Test duyệt AST của 53 partition và 3 expression trong 12 PBIX, gồm Nhom6 đọc từ fixture gốc. Danh sách 28 hàm có thể sinh lại bằng `BIPRO_M_INVENTORY=1 swift test --filter MFunctionInventoryTests`. [Kiểm kê](../phase-k-evidence/dot1/a/m-functions.md) |
| K1R-A02 | Xong | Cả 28 hàm trong kiểm kê đã có ở registry, builtin hoặc lớp đọc nguồn. Không phát sinh hàm thư viện cần bổ sung theo A01. |
| K1R-A03 | Xong | Môi trường Preview và Apply đánh giá tham số theo phụ thuộc. Test mở, sửa, Apply, lưu và mở lại PBIX có hai tham số nối tiếp, xác nhận kết quả ID 3 và 4 cùng byte UTF-8 gốc của từng biểu thức. Apply từ chối truy vấn trùng tên tham số, kể cả khác hoa thường. |
| K1R-A04 | Xong | Rename và bước thêm sau phần nguồn dùng kết quả đã nạp. Sửa, xoá, đổi chỗ và chèn vào phần nguồn chạy lại M. Test CSV kiểm lưu rồi mở lại, nguồn bị mất sau một preview thành công, từ chối Apply và Undo trả về dữ liệu đã lưu. Kiểm tĩnh nêu tên hàm lạ. Apply và Refresh bảo vệ bảng mô hình khi kết quả có lỗi ô. |
| K1R-A05 | Xong | Kiểm M và giá trị của 12 toán tử, Advanced nhiều cột, Exclude, Remove Empty cho text/số/ngày, null và lỗi ô. Preview hiện hàng hợp lệ trước lỗi cùng hàng lỗi cuối, Apply từ chối lưu kết quả dở dang. |
| K1R-A06 | Xong | Drill Down sinh biểu thức chọn cột hoặc ô. Confirm Navigation mới thay các bước phía sau. Add as New Query sao chép phần đến bước chọn, chọn truy vấn mới và hỗ trợ Undo/Redo. Preview giữ null và lỗi theo phần tử danh sách. Truy vấn scalar/list mới được tạo ở trạng thái tắt Enable Load. |
| K1R-A07 | Xong | Distinct values đọc đủ kết quả bước chọn ngoài luồng chính. Test 100.000 dòng kiểm giá trị sau mốc preview, giới hạn đúng bằng số giá trị, lỗi ô, huỷ và chuyển bước rồi quay lại. |
| K1R-A08 | Xong | Sinh M cho đủ 12 kiểu và tên bước `Changed Type with Locale` theo W0. Test sáu chuyển đổi kiểm giá trị, null, lỗi gốc và lỗi chuyển kiểu theo ô, gồm đầu vào trộn text với `#datetimezone` và `#binary`. DateTimeZone lưu giờ địa phương và offset trong kết quả M, tỷ lệ percentage dùng giá trị số. |

## Tệp thay đổi

- `Sources/BIPro/Query/` gồm `QueryEditorState.swift`, `QueryEditorState+PhaseK.swift` và `RefreshCoordinator.swift`. `Sources/BIPro/Model/Edit/QueryApply.swift` kiểm toàn bộ kết quả trước khi gửi các chỉnh sửa mô hình vào cùng giao dịch.
- `Sources/MEngine/` gồm `AST.swift`, `Builtins.swift`, `Contracts.swift`, `Dependencies.swift`, `Evaluator.swift`, `Operators.swift`, `Preview.swift`, `Query.swift`, `StepFactory.swift`, `TableBuilder.swift`, `Types.swift`, `Value+Equatable.swift` và `Value.swift`. Trong `Library/` có `ColumnTypeFormats.swift`, `TableColumns.swift`, `TableColumnsTypes.swift`, `TableRows.swift` và `ValueText.swift`.
- Test mới trong `Tests/BIProTests/PhaseK/Engine/` gồm `MFunctionInventoryTests.swift`, `PhaseKPersistenceTests.swift`, `PhaseKDrillDownTests.swift` và `PhaseKDistinctTests.swift`. Test mới trong `Tests/MEngineTests/` gồm `PhaseKFilterTests.swift` và `PhaseKColumnTypeTests.swift`.
- Tài liệu gồm báo cáo này và `docs/phase-k-evidence/dot1/a/{m-functions.md,CHECKLIST.md,probe.m}`.

## Test cũ cập nhật theo hành vi mới

- `QueryEditorStateTests.buocNguonBiKhoa` đổi thành `buocNguonSuaDuocVaUndoTraLaiBangNen`, kiểm chèn cần xác nhận, xoá được bước nguồn, preview báo CSV thiếu và Undo trả về bảng nền.
- `PhaseKRoundOneContractTests.editabilityUsesExistingLockReason` kiểm bước có hàm hỗ trợ sửa được và chỉ số ngoài phạm vi vẫn báo khoá. `newCommandsProduceNoStepsAndLeaveTheQueryUntouched` kiểm hai lệnh lọc thiếu điều kiện thay cho stub. `newStateStubsDoNotModifyTheQuery` kiểm Drill Down với dòng âm giữ nguyên bản nháp và lịch sử.
- `QueryDesktopRoundTripTests.savesColumnTransformsAndReappliesDependentQuery` kỳ vọng tên `Changed Type with Locale` khi đổi kiểu có locale.

## Kiểm thử

| Lệnh | Kết quả |
|---|---|
| `swift build` | `Build complete! (21.52s)`, exit 0. Cảnh báo cũ trong mã ngoài các tệp sửa và fixture Map chưa khai báo. |
| `BIPRO_M_INVENTORY=1 swift test --filter MFunctionInventoryTests` | Đỏ ở bước biên dịch trước khi thêm API duyệt lời gọi. Lượt cuối `MFunctionInventory: 12 PBIX, 28 calls`. `Test run with 1 test in 1 suite passed after 2.865 seconds.` |
| `swift test --filter PhaseKPersistenceTests` | A03 đỏ tại `Tên 'Qty' chưa được khai báo`; sau khi cài, `Test run with 1 test in 1 suite passed after 0.188 seconds.` |
| `swift test --filter 'editedCSVSteps\|savedRowsSurvive\|unsupportedPrefix'` và lượt chạy cùng `QueryEditorStateTests\|QueryApplyTests\|RefreshSourceTests` | A04 đỏ ở khoá bước và lý do thiếu tên hàm. Lượt qua `Test run with 39 tests in 5 suites passed after 1.372 seconds.` |
| `swift test --filter 'PhaseKFilterTests\|filterShowsRowsBeforeCellError\|PhaseKRoundOneContractTests'` | A05 đỏ vì stub chưa sinh M. Lượt qua `Test run with 6 tests in 3 suites passed after 0.116 seconds.` |
| `swift test --filter 'PhaseKDrillDownTests\|PhaseKRoundOneContractTests'` | A06 đỏ vì stub, sau đó `Test run with 6 tests in 2 suites passed after 0.012 seconds.` |
| `swift test --filter 'PhaseKDistinctTests\|ProfileAndPreviewTests'` | A07 đỏ với kết quả nil. Ba ca A07 qua sau khi cài. Lượt đầu phát hiện hồi quy cache khi một bước lỗi. Đã khôi phục việc giữ các bước trước lỗi, có lượt qua chung bên dưới. |
| `swift test --filter 'PhaseK\|ProfileAndPreviewTests\|QueryDesktopRoundTripTests\|CurrencyQueryApplyTests'` | `Test run with 35 tests in 10 suites passed after 6.393 seconds.` Lượt này trước ca bổ sung cho literal có kiểu ở A08 và hai ca bảo vệ dữ liệu trong A03/A04. Các ca bổ sung đều có lượt đỏ trước khi sửa. |
| `swift test --no-parallel` | `Test run with 2682 tests in 452 suites passed after 169.349 seconds.` Exit 0, gồm 136 ca skipped theo điều kiện. |
| `BIPRO_HEAVY=1 swift test -c release -Xswiftc -enable-testing --scratch-path .build-1a-rel --no-parallel --filter "Nhom6\|ORA\|VIS\|ExportCSVTests\|ExportRenderTests\|QuickLookSummaryTests\|V11BDAXGoldenTests"` | `Build complete! (443.66s)`. `Test run with 119 tests in 40 suites passed after 188.971 seconds.` Exit 0, không skip. Lượt khởi tạo cache trước đó dừng do tệp nguồn đổi trong lúc build. |
| `git diff --check` và đối chiếu `git status` với bảng sở hữu | Exit 0, cả 35 tệp đều thuộc vai A. |

Lệnh Swift chạy ngoài sandbox sau khi lần đầu bị chặn ghi cache Clang. Test kiểm kê chỉ bật theo cờ để chạy có chủ đích vì nó sinh lại tệp Markdown.

Golden khớp 30/30 truy vấn DAX Phase B. VIS chạy qua 66/66 truy vấn có tại HEAD, gồm 19/19 có TSV đối chiếu khớp và 47 ca chỉ kiểm thực thi. HEAD có 42 PA, 16 interact và 8 observe2. So với 72 tệp liệt kê khi giao E1, HEAD có ít hơn 5 PA và 1 interact. Số 66 cũng đã được ghi trong kết quả E3. Bộ v1.1b qua 7/7 ca. [Nhiệm vụ E1](c1-e1-engine.md) · [Lịch sử E3](../HISTORY.md)

Fixture Nhom6 dùng `~/Downloads/bipro-golden/Nhom6_work.pbix` vì tên gốc `Nhom6_Dashboard.pbix` vắng mặt. Lượt test thường bỏ qua `F2NewDocFlowTests.taiLieuMoiNhuBuoiVMF11` do thiếu `sales_2026.xlsx`, `customers.xlsx` và `products.csv` trong `build/f2-out/samples/`. `ParquetNestedTests.dungLaiStructVaList` bỏ qua do thiếu `nested.parquet` cùng thư mục. Các ca dùng thư mục fixture F2 có điều kiện tương ứng giữ cách bỏ qua hiện có.

## Quan sát còn lại và đề xuất cho lead

- `[SUY ĐOÁN]` áp cho biến thể tên trường đặc biệt, các tổ hợp And/Or chưa bấm trực tiếp trên Desktop, cách chọn offset khi đầu vào thiếu múi giờ và các biên số, literal. Có phép kiểm TRUE/FALSE riêng trong [probe.m](../phase-k-evidence/dot1/a/probe.m) và các mục đối chiếu ở [CHECKLIST.md](../phase-k-evidence/dot1/a/CHECKLIST.md).
- Vai B dùng `stepEditability(at:)` cho trạng thái sửa bước và `QueryStep.kind == "navigation"` cho nhãn Navigation của Drill Down ô. Binding M giữ tên cột đã khử trùng.
- Tại cổng ghép, kiểm Desktop mở lại PBIX từ ca CSV và tham số. Kiểu DateTimeZone trong mô hình sau khi lưu PBIX thuộc lượt K4-A04, còn bước đợt này kiểm giá trị và lỗi trong engine M.


## Lượt sửa

| ID | Trạng thái | Kết quả |
|---|---|---|
| A-F1 | Xong | Probe p1, Refresh và Làm mới nguồn đều đỏ khi gặp ô lỗi. Sau sửa, Apply nạp đủ ba dòng và ô lỗi lưu thành BLANK. Refresh và Làm mới nguồn trả bảng đủ dòng. Ca lọc dừng giữa chừng vẫn từ chối Apply và giữ bảng đã lưu. |
| A-F2 | Xong | p7 và p9 đỏ vì khai kiểu lưu khi dựng cột từ giá trị M. Ma trận 12 phép chạy trên cả Time, Duration, DateTimeZone và Binary. Kiểm kiểu và giá trị sau Fill Down/Up, Replace Values/Errors, Append, Join, Nested Join, Expand Table/Record/List, Group By và Pivot. Time sang Date/Time lấy ngày gốc 1899-12-30. Duration sang Decimal dùng số ngày. Test giữ null và lỗi gốc khi đổi kiểu. |
| A-F3 | Xong | p3 qua checkbox đỏ vì sinh `#datetime` cho Time. Probe của A dùng `MLiteral(_:sourceType:)` trực tiếp để lọc Time, Duration và DateTimeZone, gồm giây lẻ, khoảng thời gian âm và offset âm. Ca cột nguồn đã lưu đỏ thêm do sai số khi đổi phần ngày sang giây. Engine và literal dùng cùng cách biểu diễn phần giây. B-F4 sẽ dùng API tại các đường sinh lệnh trên giao diện. Ngoại lệ ownership chỉ thêm ba nhánh vào `ColumnFilterModel.literalKey`. |
| A-F4 | Xong | p4 đỏ với `[#"Order Id"]`. Filter Rows, Exclude, Remove Empty, Drill Down và Filter Equals dùng chung cách sinh tên trường. Test kiểm cú pháp, giá trị và tên có dấu đặc biệt. Cách Desktop sinh M cho các tên trong probe còn [SUY ĐOÁN]. |
| A-F5 | Xong | p8 đỏ vì Apply đòi kết quả list là bảng. Tắt nạp giờ gỡ bảng và lưu biểu thức truy vấn. Ca scalar và nguồn ném lỗi vẫn Apply được cùng một truy vấn độc lập đang bật nạp. |
| A-F6 | Xong | Ba đường preview từng đọc lại CSV khi gọi distinct hoặc quay lại bước. Sau sửa, truy vấn ẩn, truy vấn sửa nguồn và bước nguồn sớm đều dùng lại dữ liệu đã tính. Test engine đo 4 bước lần đầu, 0 khi quét distinct đầy đủ, 0 khi quay lại bước trước và 2 khi đổi bước thứ ba. Ca binding ở sau, lỗi không dùng và `try … otherwise` kiểm đường replay lazy. |
| A-F7 | Xong | p5 đỏ vì Remove Columns được chèn sau list. Lệnh bảng giờ từ chối kèm kiểu kết quả M của bước đang chọn, giữ nguyên truy vấn. Chọn lại bước có bảng cho phép áp lệnh. |
| A-F8 | Xong | Binary release trước sửa tái hiện 6 assertion preview rỗng, lần chuyển chậm nhất 0,008 s. Hai bước đầu là Source và Promoted Headers, đều cần CSV chưa từng tồn tại. Benchmark kiểm riêng lý do thiếu CSV rồi đo 15 lần chuyển trên năm bước đã có kết quả, khớp phép đo T064 ban đầu và giữ ngưỡng 500 ms. |

### Tệp thay đổi

- Apply và Preview/Refresh trong `Sources/BIPro/Model/Edit/QueryApply.swift`, `Sources/BIPro/Query/QueryEditorState.swift` và `Sources/BIPro/Query/RefreshCoordinator.swift`.
- Engine M trong `Sources/MEngine/{Lexer,Parser,Preview,StepFactory,TableBuilder}.swift` và `Sources/MEngine/Library/{ColumnTypeFormats,Json,TableRows,TableColumnsTypes,TableJoinGroup}.swift`.
- Ngoại lệ A-F3 trong `Sources/BIPro/Query/Editor/Dialogs/ColumnFilterModel.swift`, giới hạn ở `literalKey`.
- Probe hồi quy trong `Tests/BIProTests/PhaseK/Engine/PhaseKReviewTests.swift`, các test gốc dưới đây và hai tệp bằng chứng `docs/phase-k-evidence/dot1/a/{CHECKLIST.md,probe.m}`.

### Test cũ cập nhật theo hành vi mới

- `PhaseKPersistenceTests.refreshFromCSVWithCellErrorsDoesNotReplaceSavedTable` đổi thành `refreshFromCSVWithCellErrorsStillReturnsTheTable`, kiểm bảng và ô lỗi ở cả hai đường Refresh.
- `PhaseKPersistenceTests.savedRowsSurviveMissingSourceFailedApplyAndUndo` đổi phần cuối để kiểm tắt nạp thành công, bảng bị gỡ và biểu thức nguồn thiếu CSV vẫn được lưu. Phần Apply khi bật nạp vẫn kiểm giữ dữ liệu cũ và Undo.
- `QueryEditorPerformanceTests.chuyenBuocApplyStepsDuoi500ms` dùng đường dẫn CSV tạm chưa tạo, kiểm lỗi ở các bước nguồn chưa có kết quả và đo năm bước đã có kết quả.
- `PreviewCacheTests` thêm ca đếm số bước khi xem bảng cắt dòng, quét đủ dòng và sửa bước nguồn.

### Kiểm thử lượt sửa

| Lệnh | Kết quả |
|---|---|
| `swift test --skip-update --no-parallel --filter 'PhaseKReviewTests\|refreshFromCSVWithCellErrorsStillReturnsTheTable'` | p1, p3, p4, p5, p7, p8 và p9 đỏ trước sửa. Lượt đích `Test run with 16 tests in 2 suites passed after 0.385 seconds.` |
| `swift build` | `Build complete! (11.52s)`. Exit 0. Cảnh báo fixture Map chưa khai báo đã có từ trước. |
| `swift test --no-parallel` | `Test run with 2735 tests in 461 suites failed after 255.702 seconds with 2 issues.` Hai assertion tại dòng 114–115 thuộc cùng một ca `QueryEditorShortcutsAndEditabilityTests.stepEditabilityDisplaySurfacesLockReason` (B-F10). Bộ test có 131 ca skip theo điều kiện. |
| `BIPRO_HEAVY=1 swift test -c release -Xswiftc -enable-testing --scratch-path .build-1a-rel --no-parallel --filter "Nhom6\|ORA\|VIS\|ExportCSVTests\|ExportRenderTests\|QuickLookSummaryTests\|V11BDAXGoldenTests"` | `Build complete! (0.58s)` ở lượt xác nhận. `Test run with 119 tests in 40 suites passed after 196.802 seconds.` Exit 0, không skip. |
| Release cùng scratch path, `--skip-build --no-parallel --filter chuyenBuocApplyStepsDuoi500ms` | `Test run with 1 test in 1 suite passed after 1.740 seconds.` Lần chuyển chậm nhất 0,005 s. |
| Release cùng scratch path, `--skip-build --no-parallel --filter luuNhom6ChiT2` | `Test run with 1 test in 1 suite passed after 8.775 seconds.` Ba lần lưu 2,19, 2,25 và 2,30 s. |
| `swift test --skip-build --no-parallel --filter layoutComputationFor1000x30IsFast` | `Test run with 1 test in 1 suite passed after 0.053 seconds.` |
| `git diff --check` và đối chiếu ownership | Exit 0. Có 20 tệp owner A và một ngoại lệ A-F3. |

Lượt chạy đồng thời build release với test debug có ca đo bố cục lưới 62,97 ms (ngưỡng 50 ms). Ca này qua khi chạy riêng và trong bộ tuần tự cuối. Golden trước bản sửa giây lẻ có ca hủy DAX quá 100 ms. Ca hủy qua trên binary cuối. Lượt golden đầu trên binary cuối có ca lưu Nhom6 chỉ T2 vượt 3 s, nhanh nhất 22,53 s. Ca đó qua khi chạy riêng trên cùng binary. Các ngưỡng giữ nguyên.

Golden giữ 30/30 truy vấn DAX khớp và 66/66 truy vấn VIS chạy qua, gồm 19 ca khớp TSV và 47 ca kiểm thực thi. Bộ v1.1b qua 7/7 ca.

Fixture Nhom6 dùng bản cục bộ `Nhom6_work.pbix`. Lượt tuần tự đã chạy ca `taiLieuMoiNhuBuoiVMF11` với các tệp Excel/CSV và ca `dungLaiStructVaList` với Parquet trong `build/f2-out/samples/`.

### Theo dõi ở cổng ghép

- A-F4 còn [SUY ĐOÁN] về cách Desktop viết tên trường. Các ca tự đủ dữ liệu và bước đối chiếu menu ở [probe.m](../phase-k-evidence/dot1/a/probe.m) và [CHECKLIST.md](../phase-k-evidence/dot1/a/CHECKLIST.md).
- B-F4 nối literal có kiểu vào các đường vào bộ lọc. B-F5 nhận cả tên trường viết trực tiếp và tên được quote. B-F10 thuộc lượt sửa B.
