# Kết quả cổng đợt 022 (T057–T059, 2026-12-08)

Bộ tệp sinh bằng `BIPRO_P_GATE=1 swift test --filter PhasePGateTests` (`build/p-out/gate/`). Desktop 2.160 trên VM Windows 11; PowerPoint Mac 16.115.3.

| Tệp | Kết quả | Ghi chú |
|---|---|---|
| `cv-bipro.pbix` | Đạt | Mở không lỗi; trang D1 có visual biproProbe vẽ "Total_Credit_Inflow by region", Update count 1 ([ảnh](cv-bipro-desktop.png)) |
| `pbip/cvproj.pbip` | Đạt | Mở không lỗi; trang "BI Pro đã lưu", custom visual còn, Financials 480 dòng, không dải cảnh báo ([ảnh](pbip-desktop-reopen.png)). Lần đầu thấy dải "refresh / incomplete data" là do chép thiếu `/H` (bỏ `.pbi/`), xem QUAN-SAT §3b |
| `pbip-nocache/cvproj.pbip` | Đạt (T065, T066) | Truy vấn Financials rỗng như Desktop, BI Pro dựng bảng 0 dòng và ghi `cache.abf`. Desktop dùng thẳng cache đó: không dải cảnh báo, `COUNTROWS` BLANK như bảng rỗng ([ảnh](pbip-nocache-desktop.png)). Trước khi sửa bộ đọc TMDL (giữ dấu cách trong M) và tên bảng ngày, Desktop bỏ cache BI Pro ghi |
| `dot4-loaded.pbix` | Đạt | 3 bảng khớp golden; tham số `200 meta […]`, `"North" meta […]` giữ List/DefaultValue |
| `dot4-bipro.pbit` | Đạt sau sửa | Lần đầu thiếu (i) mô tả tham số; sửa (`setQuery` mang `description`), mở lại thấy (i) ([ảnh](pbit-bipro-prompt.png)). Load 200/North ra đúng golden |
| `Nhom6_work.pptx` | Đạt | PowerPoint Mac mở không hộp Repair, 3 slide, có ghi chú ([ảnh](pptx.png)) |

Ba điểm `[SUY ĐOÁN]` đã kiểm trên Desktop (T067, 2026-12-08), chi tiết ở QUAN-SAT §3b. Nhập lại cùng guid thì Desktop hỏi "Visual already exists" ([ảnh](pbiviz-reimport-desktop.png)), không nhân đôi gói. Gói không còn visual dùng vẫn được giữ. Tiêu đề cửa sổ dự án là `cvproj`.

**SC-001 bấm tay (T069, 2026-12-08):** app release 0.5.1, bản chép `tuan6.2.pbix`. Các bước: More visuals ▸ From my files… ▸ Import ▸ chọn `biproProbe.pbiviz` ▸ OK ▸ bấm biểu tượng visual mới ▸ Trust and run ▸ tích "Sản phẩm" và "Ngân sách". Visual vẽ "Sản phẩm and Sum of Ngân sách", Update count 1 ([ảnh](sc001-bipro.png)). Tổng cộng 11 thao tác, app phản hồi mỗi bước dưới 2 s. Đồng hồ ghi 83 s khi agent tự bấm, nhưng con số này gồm cả thời gian chụp và đọc ảnh giữa các bước. Người bấm thẳng ước dưới 1 phút `[ƯỚC TÍNH]`; cần người dùng bấm thử một lần để chốt.

**SC-001 chốt bằng UI test (2026-12-09):** `PhasePCompletionTests/testSC001ImportAndRenderUnderOneMinute` bấm thật trên app release, bản chép `tuan6.2.pbix`, đúng các bước trên, tự bấm giờ từ lúc bấm More visuals: **9,6 s** (Import 1,9 s; OK 2,4 s; Trust and run 3,8 s; tích Sản phẩm 7,6 s; tích Ngân sách 8,3 s; visual nhận dữ liệu 9,6 s). Đạt, dư hơn 50 s cho người chọn tệp trong hộp Open (test thay hộp đó bằng `BIPRO_UITEST_PBIVIZ`). Dấu "đã nhận dữ liệu" là nhãn trợ năng mới `bipro.cv.host.status` (chữ trong WKWebView cô lập XCUITest không đọc được); ảnh: [sc001-uitest.png](sc001-uitest.png).

Build release: `zsh scripts/build-app.sh release` sạch, `codesign --verify --deep --strict` đạt. UI test nhóm `phasep` 5/5.

# Kết quả cổng SC-003 đợt 023 (T024, 2026-12-09)

Bộ tệp sinh bằng `BIPRO_P3_GATE=1 swift test --filter PhaseP3GateTests` (`build/p3-out/gate/`): bản chép `pbip-desktop`, BI Pro thêm measure `Test Measure = [Total Sales] * 2` và đổi `formatString` của `Total Profit` thành `$#,0.00`, rồi lưu. So với bản Desktop gốc chỉ 3 dòng trong `Financials.tmdl` đổi. Desktop 2.160 trên VM Windows 11; agent lái VM bằng `prlctl` (không dùng chuột).

| Mục kiểm | Kết quả |
|---|---|
| Mở `cvproj.pbip` | Đạt: không hộp lỗi, không dải "cần làm mới"; custom visual vẽ đủ 5 nước (`vm/pbip-023/04-cong-sc003-desktop-mo.png`) |
| Financials có dữ liệu, cột Date còn phân cấp ngày | Đạt: Financials 480 dòng, `LocalDateTable_795b…` 731 dòng, cột Date còn 1 `variation` (TOM) |
| Measure mới cùng số với BI Pro | Đạt: `Test Measure` = 217114744 ở cả hai (BI Pro: 217114744.0) |
| `Total Profit` định dạng mới | Đạt: TOM `FormatString` = `$#,0.00`; `Test Measure` giữ `lineageTag` BI Pro cấp (`a80caaae-…`) |
| Desktop lưu lại (Ctrl+S) | Đạt: Desktop ghi lại mọi tệp (giờ sửa mới) và mọi tệp TMDL, `cache.abf`, báo cáo trùng từng byte bản BI Pro; chỉ thêm `.pbi/localSettings.json` |

Dọn VM: `taskkill`, `rmdir /S /Q C:\Users\bacpew\p23g`, kiểm `if exist` → đã xoá.

# Kết quả cổng SC-004 đợt 024 (T029, 2026-12-09)

Bộ tệp sinh bằng `BIPRO_P3_GATE=1 swift test --filter PhaseP3GateTests` (`build/p3-out/gate/pbip-params`, `CHECKLIST-024.md`): bản chép `vm/pbip-params-steps/03-query-add`. BI Pro đổi `Threshold` 10 → 20, thêm tham số `Limit` = 100 (Decimal Number, bắt buộc, mô tả "Row limit"), thêm bước `Sorted` vào `Countries`, rồi lưu. So với bản Desktop gốc chỉ `expressions.tmdl` (khối `Threshold`, `Countries`, khối mới `Limit`) và dòng `PBI_QueryOrder` của `model.tmdl` đổi. Desktop 2.160 trên VM Windows 11, agent lái VM (chuột Mac, được phép đợt 024).

| Mục kiểm | Kết quả |
|---|---|
| Mở `cvproj.pbip` | Đạt: không hộp lỗi, không dải "cần làm mới"; biểu đồ Financials có dữ liệu ([ảnh](024-01-desktop-mo.png)) |
| Power Query Editor | Đạt: 5 truy vấn; `Countries` trong thư mục `Helpers`, bước Source, Countries, Sorted; Other Queries theo thứ tự Financials, Threshold (20), Region (North), Limit (100) ([ảnh](024-02-power-query.png)) |
| Manage Parameters | Đạt: `Limit` mô tả "Row limit", Required, Decimal Number, Any value, 100 ([ảnh](024-03-manage-parameters.png)); `Threshold` "Sales threshold", Decimal Number, 20; `Region` "Sales region", Text, List of values North/South, mặc định North, hiện tại North |
| Desktop lưu lại (Ctrl+S) | Đạt: Desktop ghi lại dự án; mọi tệp (TMDL, `cache.abf`, báo cáo) trùng từng byte bản BI Pro, trừ `.pbi/localSettings.json` Desktop thêm (đã xoá khỏi bản chép) |

Dọn VM: `taskkill`, `rmdir /S /Q C:\Users\bacpew\p24g` và `C:\Users\bacpew\p24`, kiểm `if exist` → đã xoá. Ảnh chỉ khung cửa sổ Desktop, không có tài khoản; ảnh tạm đã xoá.

# Kết quả cổng SC-002 đợt 025 (T030, 2026-12-10)

Bộ tệp sinh bằng `BIPRO_P3_GATE=1 swift test --filter PhaseP3GateTests/generateCalcGroupGate` (`build/p3-out/gate/`, `CHECKLIST-025.md`):
- `pbip-calcgroup/cvproj.pbip`: bản chép `vm/calcgroup-steps/02-items`; BI Pro đổi tên nhóm thành `Scenario`, sửa `Double` thành `* 3`, precedence 10, thêm nhóm `Scale` (precedence 11), rồi lưu. So với Desktop `07-group2` chỉ khác `lineageTag` ngẫu nhiên của bảng `Scale` mới và `diagramLayout.json` (giới hạn đã biết).
- `calcgroup.pbix`: cùng nội dung, lưu thành `.pbix`.
- `legacy-converted.pbix`: nhóm dạng cũ 0.5.3 (`Time Calc`, bảng nạp + `BIPro_CalculationGroups`) trên Financials của `pbip-desktop`, BI Pro mở rồi Lưu thành, không sửa gì.

Desktop 2.160 trên VM Windows 11; agent lái VM chỉ bằng `prlctl` (mở tệp, DAX/DMV qua `daxq.ps1`, chụp `prlctl capture`), không chiếm chuột Mac.

**Lần chạy đầu trượt:** Desktop cho `Double` = 3, `Share`/`Double` tráo nhau (lọc `"Double"` ra 1, `"Share"` ra 3). Desktop nối dòng thứ i của bảng nhóm với mục thứ i trong bộ mục (thứ tự ID), còn cột `Ordinal` mới là thứ tự hiển thị: Desktop `07-group2` lưu dòng `Current, Double, Share` với `Ordinal` 0, 2, 1; BI Pro lưu theo thứ tự hiển thị mà giữ ID mục cũ. Sửa: `MetadataWriter` ghi dòng theo ID mục (test `storedRowsFollowItemIDs` so dòng với Desktop 07). Lần chạy lại:

| Mục kiểm | Kết quả |
|---|---|
| Mở `pbip-calcgroup/cvproj.pbip` | Đạt: không hộp lỗi, không dải "cần làm mới"; ô Data có `Scale`, `Scenario` biểu tượng nhóm tính toán ([ảnh](025-pbip-open.png)) |
| Nhóm, mục, thứ tự, biểu thức (DMV `TMSCHEMA_CALCULATION_*`) | Đạt: `Scenario` precedence 10 (`Current` 0, `Share` 1, `Double` 2 = `SELECTEDMEASURE() * 3`), `Scale` precedence 11 (`Thousands`); `formatStringDefinition` `"0.00%"` của `Share`; `DiscourageImplicitMeasures` = True |
| Số theo nhóm | Đạt, khớp BI Pro và golden `dax-golden.tsv`: `Current` 108557372, `Double` 325672116, `Share` 1; × `Thousands`: 108557.372, 325672.116, 0.001 |
| Mở `calcgroup.pbix` | Đạt: như trên, cùng số ([ảnh](025-pbix-open.png)) |
| Mở `legacy-converted.pbix` | Đạt: `Time Calc` là nhóm tính toán (precedence 5, `Current` 0, `Double` 1 `* 2`, định dạng `"#,##0"`), `DiscourageImplicitMeasures` = True; `Current` 108557372, `Double` 217114744 như BI Pro trước khi chuyển ([ảnh](025-legacy-open.png)) |

**T033 (review, cùng ngày):** sinh lại bộ tệp sau các sửa review, mở lại `pbip-calcgroup` trong Desktop: số và DMV như bảng trên (thay cho Model view và matrix: `SUMMARIZECOLUMNS` theo cột nhóm cho đúng số một matrix dựng theo cột đó). Phím Ctrl+S gửi qua `prlctl` không làm Desktop lưu; agent báo trước rồi dùng chuột Mac bấm biểu tượng Lưu. Desktop ghi lại cả dự án: mọi tệp TMDL, báo cáo và `cache.abf` trùng từng byte bản BI Pro, trừ `diagramLayout.json` (Desktop thay nút `Calculation group` bằng `Scenario`, thêm `Scale`; giới hạn đã biết, BI Pro chưa sửa sơ đồ khi thêm, đổi tên, xoá bảng) và `.pbi/localSettings.json` Desktop thêm.

Dọn VM: `taskkill`, `rmdir /S /Q C:\Users\bacpew\g025`, kiểm `if exist` → đã xoá; VM tắt như lúc đầu. Ảnh chỉ khung VM, Desktop chưa đăng nhập nên không có tài khoản; ảnh tạm đã xoá.
