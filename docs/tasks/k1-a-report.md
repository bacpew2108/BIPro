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
