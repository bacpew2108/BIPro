# Quan sát Power Query Editor Đợt 1

Ngày 2026-11-28, Power BI Desktop 2.160.1151.0 64-bit (November 2026), VM Windows 11, giao diện tiếng Anh. W0 bắt đầu từ hai báo cáo Untitled, tạo truy vấn thử trong bộ nhớ và đóng bằng Don't save. M dưới đây được chép nguyên văn từ Advanced Editor hoặc thanh công thức, trừ các biểu thức ghi rõ là probe viết tay.

## Dữ liệu lưới

Nạp [luoi.m](luoi.m) vào Blank Query `Query1`. Applied Steps gồm `Source` và `Staged`. M của `Staged` là `Table.ReorderColumns(Source, {"ID", "Label", "Qty", "Day", "Input"})`. Lưới hiện `5 COLUMNS, 8 ROWS` và `Column profiling based on top 1000 rows`. Ngày trong bảng dưới ghi theo en-US. [Lưới gốc](luoi.png)

| ID | Label | Qty | Day | Input |
|---|---|---|---|---|
| 1 | Alpha | 0 | 1/1/2025 | 1.23456 |
| 2 | alphabet | 1.5 | 1/2/2025 | 12.5% |
| 3 | beta | -2 | 2/1/2025 | 13:04:05 |
| 4 | chuỗi rỗng | null | null | 2025-01-02T13:04:05+07:00 |
| 5 | null | 1.5 | 12/31/2024 | 1.02:03:04 |
| 6 | một dấu cách | 3 | 1/1/2025 | QQ== |
| 7 | Error | Error | Error | oops |
| 8 | Alpha | 1.5 | 1/2/2025 | null |

Null hiển thị chữ nghiêng. Hàng 4 và 6 đều nhìn trống trong `Label`, giá trị khác nhau. Bấm vào `Error` của `Label` hàng 7 thấy `Expression.Error: bad label` dưới lưới. `Qty` và `Day` hàng 7 cũng hiển thị `Error`, thông điệp đầu vào lần lượt là `bad qty` và `bad day` trong fixture. Các ô hợp lệ của hàng 7 vẫn hiện `7` và `oops`. [Chi tiết lỗi ô](loi-o-label.png)

## K0 — tham số, bước, cú pháp và hoàn tác

- **K1R-A01–A02.** Kiểm kê PBIX và thử từng hàm thiếu thuộc vai A. Các nguồn đối chiếu Desktop hiện có gồm tệp M của Excel và CSV, Merge/Append/Group By, JSON/Parquet, PostgreSQL/SQLite, tham số và truy vấn không nạp. [VM-F3](../../phase-f-evidence/vm-f3/QUAN-SAT.md), [VM-F4](../../phase-f-evidence/vm-f4/QUAN-SAT.md), [VM-F7](../../phase-f-evidence/vm-f7/QUAN-SAT.md), [VM-F7b](../../phase-f-evidence/vm-f7/QUAN-SAT-DB.md), [VM-F8](../../phase-f-evidence/vm-f8/QUAN-SAT.md)
- **K1R-A03.** Home ▸ Manage Parameters ▸ New Parameter mở hộp `Manage Parameters`. `Parameter1` mặc định Required bật, Type `Any`, Suggested Values `Any value`, Current Value trống. Nhập `2`. Queries hiện `Parameter1 (2)`, preview có `Current Value` và `Manage Parameter`. Advanced Editor đọc nguyên văn như dưới. Dùng [tham-so-phu.m](tham-so-phu.m) cho truy vấn `Qty` đã có và [tham-so-noi-tiep.m](tham-so-noi-tiep.m) cho `Query1`. `Qty (…)` có cảnh báo cạnh Current Value, nhưng `Query1` tính ngưỡng 3 và chỉ ra hai ô ID `3`, `4`. Apply giữ editor mở. Table view xác nhận `Query1 (2 rows)` với ID `3`, `4`. `Parameter1` vắng khỏi Data pane, `Qty` có mặt vì probe sửa từ một truy vấn scalar đã bật Enable load. Trong BI Pro, yêu cầu ẩn tham số khỏi Queries là quyết định của K1R-A03. VM-F8 xác nhận tham số tạo từ UI có M trong `Expression`. [Hộp thoại](manage-parameters-default.png), [M tham số](parameter-m.png), [Qty](parameter-derived.png), [Preview](parameter-chain-preview.png), [Table view](parameter-chain-applied.png)

```powerquery
2 meta [IsParameterQuery=true, Type="Any", IsParameterQueryRequired=true]
```

- **K1R-A04, K1R-B04.** Trong truy vấn thử, click bước trước thấy preview ở bước đó và thanh công thức hiện biểu thức tương ứng. Lệnh ghi bước thông thường ở giữa dùng `Insert Step` (Insert/Cancel, chuỗi thông báo trong VM-F3). Drill Down ở giữa có hộp khác, xem mục Điều hướng. Với PBIX đã nạp trước đó, Phase F quan sát Desktop đọc lại nguồn theo M, `Refresh Preview` chạy lại các bước trên dữ liệu mới. Khi dời CSV, Desktop báo `DataSource.NotFound` kèm đường dẫn. Bảng mô hình đã nạp của Nhom6 vẫn có dữ liệu khi editor báo thiếu nguồn. Quy tắc dùng bảng đã lưu, trả về đó khi Undo, và khoá khi BI Pro thiếu hàm là yêu cầu sản phẩm của A04. [VM-F3](../../phase-f-evidence/vm-f3/QUAN-SAT.md), [VM-F8](../../phase-f-evidence/vm-f8/QUAN-SAT.md), [PQ closeout](../../phase-f-evidence/pq-editor-closeout.md)
- **K1R-B01.** Advanced Editor với M đúng hiện dấu xanh `No syntax errors have been detected.`. Thêm `=` sau dòng `Staged`, ngay khi gõ xuất hiện `Token Literal expected.`, liên kết `Show error`, gạch đỏ ở ký tự và vạch đỏ trên thước cuộn. Bấm Show error đưa về vùng lỗi, không có cặp số dòng/cột trong dải thông báo thử. Done vẫn hiển thị xanh. Xoá toàn bộ mã, Desktop trở lại dấu xanh và cùng dòng `No syntax errors have been detected.`. Display Options có Display line numbers, Render whitespace, Display mini map và Enable word wrap. BI Pro có thể định vị theo dòng/cột từ parser và giữ quy tắc chặn lưu riêng. [Cú pháp sai](advanced-syntax-error.png), [Ô soạn rỗng](advanced-empty.png), [Display Options](advanced-display-options.png)
- **K1R-B02–B03.** Sau khi đi sang truy vấn mới dạng bảng, Desktop chọn cột đầu khi không có lựa chọn hợp lệ. Khi quay `Query1` từ `Qty`, Desktop tới bước cuối của `Query1`. Ctrl+Z thử sau khi đóng Query Settings để lại `Filtered Rows` và cùng ba dòng preview. Phím macOS và bảo vệ Undo của ô nhập là yêu cầu BI Pro. Đóng qua dấu X, mở lại qua View ▸ Query Settings. [Khung đã đóng](view-query-settings-hidden.png)

Trong lượt bổ sung với [bo-loc-bo-sung.m](bo-loc-bo-sung.m), bấm phải bước Source thấy Edit Settings (mờ), Rename, Delete, Delete Until End, Insert Step After, Move before (mờ), Move after, Extract Previous, View Native Query (mờ), Diagnose, Properties... . Rename Source thành `r` giữ dữ liệu và đổi tham chiếu bước kế thành `Table.SelectRows(r, each ([Label] = "Alpha" or [Label] = "alphabet"))`. Thêm Remove Empty giữa chuỗi hiện `Insert Step`, nút Insert/Cancel. Xóa bước vừa chèn hiện `Delete Step`, nút Delete/Cancel, báo có thể ảnh hưởng các bước sau. Xác nhận Delete thì bước kế trỏ lại Source. Đóng khi còn sửa hiện `Do you want to apply your changes now?` với Yes/Not now/Cancel. [Menu bước](applied-step-menu.png), [Đổi tên](applied-step-renamed.png), [Hộp chèn](insert-step.png), [Hộp xoá](delete-step.png), [Sau khi xoá](delete-step-relinked.png), [Hộp đóng](close-apply-later.png)

Đổi tên cột Label thành `x` bằng nhấp đúp tiêu đề sinh `Renamed Columns = Table.RenameColumns(#"Filtered Rows2",{{"Label", "x"}})`, cột `x` được chọn. Quay về Source thì chọn Label ở cùng vị trí. Khi chọn Day ở Source rồi chuyển sang Large chỉ có ID và Label, lưới chọn ID. B02 áp quy tắc giữ tên còn tồn tại và chọn cột đầu của BI Pro. [Cột đã đổi tên](selection-renamed.png), [Quay lại bước trước](selection-step-label.png), [Cột biến mất](selection-step-fallback.png)

## K2 — menu lưới, chọn và đổi thứ tự cột

| Điểm mở | Thứ tự mục trong phiên thử |
|---|---|
| Chuột phải một tiêu đề Text | Copy → Remove → Remove Other Columns → Duplicate Column → Add Column From Examples... → Remove Duplicates → Remove Errors → Change Type ▸ → Transform ▸ → Replace Values... → Replace Errors... → Split Column ▸ → Group By... → Fill ▸ → Unpivot Columns → Unpivot Other Columns → Unpivot Only Selected Columns → Rename... → Move ▸ → Drill Down → Add as New Query |
| Chuột phải hai tiêu đề Text đang chọn, giữ Ctrl để chọn Label và Input | Copy → Remove Columns → Remove Other Columns → Add Column From Examples... → Remove Duplicates → Remove Errors → Replace Values... → Fill ▸ → Change Type ▸ → Transform ▸ → Merge Columns → Group By... → Unpivot Columns → Unpivot Other Columns → Unpivot Only Selected Columns → Move ▸ |
| Chuột phải ô Text/Number/Date | Copy → Text Filters/Number Filters/Date Filters ▸ → Replace Values... → Drill Down → Add as New Query |
| Chuột phải ô Error của Label | Cùng năm mục của ô Text, gồm Replace Values... . Remove Errors và Replace Errors... có ở menu tiêu đề cột. |
| Bấm nút góc trên trái | Copy Entire Table → Use First Row as Headers → Add Custom Column... → Add Column From Examples... → Invoke Custom Function... → Add Conditional Column... → Add Index Column ▸ → Choose Columns... → Keep Top Rows... → Keep Bottom Rows... → Keep Range of Rows... → Keep Duplicates → Keep Errors → Remove Top Rows... → Remove Bottom Rows... → Remove Alternate Rows... → Remove Duplicates → Remove Errors → Merge Queries... → Append Queries... |

Trên cột Date, menu tiêu đề thiếu Split Column so với Text. Các mục Add Column From Examples, Invoke Custom Function, Add Conditional Column và Merge Columns thuộc đợt sau. K2-B02 theo Desktop: ô lỗi dùng cùng năm mục như ô thường (chốt khi review W0). Hộp thoại và M của lệnh đã có như Replace, Split, Group By, Merge, Append, Custom Column, Index và Keep/Remove Rows tham chiếu bằng chứng Phase F. [Một cột](menu-cot.png), [Nhiều cột](menu-nhieu-cot.png), [Ô lỗi](menu-o-error.png), [Góc bảng](menu-goc-bang.png), [VM-F3](../../phase-f-evidence/vm-f3/QUAN-SAT.md), [VM-F4](../../phase-f-evidence/vm-f4/QUAN-SAT.md)

- Ctrl+bấm giữ danh sách cột không liền. Shift+bấm `Qty` khi điểm neo cuối là `Input` chọn dải `Qty, Day, Input`. Thử phím Delete của Windows trong dải này, lưới và các bước giữ nguyên. K2-B05 yêu cầu phím Delete trên macOS tạo lệnh Remove Columns.
- Ctrl+C khi chọn `Qty, Day, Input` ghi TSV có tiêu đề, CRLF giữa các hàng, ngày theo en-US, literal `null` cho null và trường rỗng cho ô có lỗi. Ở hàng 7, TSV là `\t\toops`, hai ký hiệu `\t` biểu diễn tab. Copy Entire Table sao chép tiêu đề và hết 83 hàng của probe, xem tệp kết quả.
- Kéo biên cột ID ở phần thấp của tiêu đề từ x442 đến x520 đổi chiều rộng, giữ nguyên M và bước. Nhấp đúp lại ngay biên mới đưa về chiều rộng mặc định. Nhấp đúp vùng tên đi vào sửa tên. Kéo tên `Day` đến sau `ID` sinh thứ tự `ID, Day, Label, Qty, Input`. Khi bước đang chọn đã là một phép reorder nhận diện được (`Staged`), Desktop đổi ngay biểu thức bước thành `Table.ReorderColumns(Source,{"ID", "Day", "Label", "Qty", "Input"})`. Phase F kéo sau Keep First Rows sinh bước mới `Reordered Columns`. [Dải chọn](selection-shift.png), [Đổi rộng](resize-column.png), [Kéo cột](reorder-columns.png), [Gate VM-F3](../../phase-f-evidence/vm-f3/CHECKLIST-F6-KET-QUA.md)
- View ▸ Go to Column mở hộp `Go to Column`. Ô tìm có focus, bên phải có nút A/Z, danh sách ban đầu theo thứ tự lưới, `ID` được chọn sẵn. Gõ `d` lọc còn `ID` và `Day` (chứa chuỗi, không phân biệt hoa thường). Có nút xoá chữ trong ô tìm. Nhấp đúp `Day` đóng hộp và chọn cột. Footer có OK/Cancel. [Hộp ban đầu](go-to-column.png), [Đang tìm](go-to-column-search.png)

## K2 — lọc nhanh, danh sách giá trị và hộp Filter Rows

### Lệnh đã thao tác và M Desktop sinh

`Error × 5` nghĩa là hàng cuối preview có `Error` ở cả năm cột, sau các ID nêu trong bảng. Các ID hợp lệ giữ toàn bộ ô như bảng gốc, gồm null và chuỗi rỗng. ID 8 nằm sau lỗi predicate và biến mất khỏi preview trong các ca có lỗi. Filter trên kiểu null so quan hệ có thể bỏ hàng null, probe riêng cho thấy biểu thức quan hệ trả `null`.

| Thao tác | Tên bước | Biểu thức nguyên văn | Preview |
|---|---|---|---|
| Ô `Alpha` hàng 1 ▸ Text Filters ▸ Does Not Equal | Filtered Rows | `Table.SelectRows(Staged, each [Label] <> "Alpha")` | ID 2, 3, 4, 5, 6 rồi Error × 5 |
| Mũi tên Label ▸ Remove Empty | Filtered Rows | `Table.SelectRows(Staged, each [Label] <> null and [Label] <> "")` | ID 1, 2, 3, 6 rồi Error × 5. Giữ dấu cách ở ID 6. |
| Advanced, Qty ≥ 0 And Qty ≤ 3 Or Label equals beta | Filtered Rows | `Table.SelectRows(Staged, each [Qty] >= 0 and [Qty] <= 3 or [Label] = "beta")` | ID 1, 2, 3, 5, 6 rồi Error × 5 |
| Mũi tên Day ▸ Date Filters ▸ After..., chọn 1/1/2025 | Filtered Rows | `Table.SelectRows(Staged, each [Day] > #date(2025, 1, 1))` | ID 2, 3 rồi Error × 5 |
| Ở bước Large của probe, bỏ chọn đúng giá trị 1 trong danh sách | Filtered Rows | `Table.SelectRows(Large, each ([ID] <> 1))` | Dòng đầu ID 2, rồi 3, 4, … . M có ngoặc quanh predicate danh sách. |

[Does Not Equal](filter-not-equal.png), [Remove Empty](filter-remove-empty.png), [Advanced đã chạy](filter-advanced-result.png), [Date After](filter-date-result.png), [Bỏ một giá trị, Advanced Editor](filter-exclude-m.png)

### Menu và hộp thoại

- Ô Text ▸ Text Filters có Equals, Does Not Equal, Begins With, Does Not Begin With, Ends With, Does Not End With, Contains, Does Not Contain. Chọn Does Not Equal chạy ngay theo giá trị ô. Ô Date ▸ Date Filters có Equals, Does Not Equal, Before, Before Or Equal To, After, After Or Equal To. Ô Qty có Number Filters. [Text](menu-o-text-filter.png), [Date](menu-o-date.png), [Number](menu-o-number.png)
- Mũi tên tiêu đề ▸ Sort Ascending, Sort Descending, Clear Sort, Clear Filter, Remove Empty, menu Filters theo kiểu, Search, hộp Select All và danh sách, OK, Cancel. Clear Sort và Clear Filter mờ lúc chưa có sắp/lọc. Sau khi lọc `Label <> "Alpha"`, Clear Filter bật, checkbox Alpha bỏ, Select All ở trạng thái trung gian. Clear Filter xoá bước Filtered Rows cuối và đưa lại 8 hàng của Staged. Trước khi lọc, danh sách Text có `(null)`, `(blank)`, dòng một dấu cách, Alpha, alphabet, beta. Tất cả chọn sẵn. Bên dưới ghi `List may be incomplete.` trong mẫu có lỗi. Khi Qty có filter riêng sau filter Label, từ bước Qty thì mũi tên Label mất biểu tượng phễu và Clear Filter mờ. [Chưa lọc](filter-list.png), [Có lọc](filter-clear.png), [Filter nằm ở bước trước](filter-clear-earlier-disabled.png)
- Với `Large` của probe có 1.205 giá trị số khác nhau, thanh trạng thái `1 COLUMN, 999+ ROWS`. Danh sách báo `Limit of 1000 values reached.`, có thanh cuộn. Với `Large` ở [bo-loc-bo-sung.m](bo-loc-bo-sung.m), có 1.205 hàng và chỉ hai giá trị Label, trong đó `beta` bắt đầu ở hàng 1.001. Trước Load more, chỉ `Alpha` được liệt kê, cùng `List may be incomplete.` và liên kết `Load more`. Bấm Load more hiển thị thêm `beta`, cả hai đều được đánh dấu, dòng cảnh báo và liên kết biến mất. M và preview lưới giữ nguyên. [Đạt giới hạn](filter-1000.png), [Trước Load more](filter-load-more-before.png), [Sau Load more](filter-load-more-after.png)
- Search `al` ở Label lọc danh sách còn `Alpha`, `alphabet`, có nút X xoá chữ và dòng `(Select All Search Results)` thay cho `(Select All)`. Hai giá trị khớp được chọn. OK ở bước Source trước chuỗi có phụ thuộc đã chèn Filtered Rows3 ngay sau Source trong lần thử, hộp Insert Step không xuất hiện. [Search](filter-search.png), [Kết quả](filter-search-result.png)
- Mũi tên Label ▸ Text Filters có tám mục như menu ô, kèm dấu `...`. Does Not Contain... mở Filter Rows Basic với dòng đầu `does not contain`, And mặc định và dòng thứ hai trống. Giá trị cho phép nhập hoặc chọn từ danh sách. [Menu Text](filter-text-menu.png), [Hộp Text](filter-text-dialog.png)
- Mũi tên Qty ▸ Number Filters có Equals..., Does Not Equal..., Greater Than..., Greater Than Or Equal To..., Less Than..., Less Than Or Equal To..., Between... . Between... mở `Filter Rows` với Basic bật, `Keep rows where 'Qty'`, hai hàng ≥ và ≤, And mặc định, Or, giá trị trống dạng nhập/chọn, OK và Cancel. Advanced hiện bốn cột `And/Or`, `Column`, `Operator`, `Value`. Dòng đầu không có And/Or. Add Clause tạo dòng mới And, Qty, toán tử và giá trị trống. Đổi cột sang Label chọn `equals`, có thể chọn giá trị trong dropdown. Menu dấu ba chấm hiện ở dòng đang thao tác. Basic mờ khi ba dòng có điều kiện hỗn hợp. [Basic](filter-basic-between.png), [Advanced](filter-advanced.png), [Thêm dòng](filter-add-clause.png), [Điền xong](filter-advanced-mixed.png)
- Mũi tên Day ▸ Date Filters có Equals..., Before..., After..., Between..., In the Next..., In the Previous..., Is Earliest, Is Latest, Is Not Earliest, Is Not Latest, Year/Quarter/Month/Week/Day/Hour/Minute/Second ▸, Custom Filter... . After... mở hộp Basic với toán tử `is after`, dòng thứ hai trống, nút lịch cạnh cả hai ô giá trị. Danh sách giá trị gồm null và các ngày khác nhau. Lọc tương đối nằm ở các mục menu riêng. [Menu ngày](filter-date-menu.png), [Hộp ngày](filter-date-after-dialog.png)
- [probe-dot1.m](probe-dot1.m) dùng `try` để đo riêng cả tám toán tử Text, Remove Empty, quan hệ số với null và so sánh Date/DateTime. [probe-results.tsv](probe-results.tsv) là TSV 83 hàng lấy trực tiếp từ Desktop. Với chuỗi có phân biệt hoa thường, "Alpha" bắt đầu bằng "Al", "alphabet" thì false, cả hai chứa "pha". `Text.StartsWith`, `Text.EndsWith`, `Text.Contains` và các dạng `not` đều lan truyền lỗi đầu vào, trả null cho null. Những thao tác UI cần đối chiếu thêm nằm trong checklist.

### M nguyên văn trong lượt bổ sung

Tất cả giá trị của hàng giữ lại tra trong `Source` của [bo-loc-bo-sung.m](bo-loc-bo-sung.m); fixture này không có lỗi ô.

| Thao tác | Tên bước | Biểu thức | ID theo thứ tự |
|---|---|---|---|
| Bỏ chọn Alpha và Delta, giữ các ô còn lại | Filtered Rows | `Table.SelectRows(Source, each ([Label] <> "Alpha" and [Label] <> "Delta"))` | 2, 3, 4, 5, 6, 7, 9 |
| Remove Empty trên Qty sau bước trên | Filtered Rows1 | `Table.SelectRows(#"Filtered Rows", each [Qty] <> null and [Qty] <> "")` | 2, 3, 5, 6, 7, 9 |
| Does Not Contain... beta sau bước trên | Filtered Rows2 | `Table.SelectRows(#"Filtered Rows1", each not Text.Contains([Label], "beta"))` | 2, 6, 7, 9 |
| Remove Empty trên Day từ Source, xác nhận chèn | Filtered Rows3 | `Table.SelectRows(Source, each [Day] <> null and [Day] <> "")` | 1, 2, 3, 5, 6, 7, 8, 9 |
| Xóa bước vừa chèn, Search `al` từ Source, chấp nhận hai giá trị khớp | Filtered Rows3 | `Table.SelectRows(Source, each ([Label] = "Alpha" or [Label] = "alphabet"))` | 1, 2 |

[Bỏ hai giá trị](filter-exclude-two.png), [Remove Empty Qty](filter-remove-empty-qty.png), [Does Not Contain](filter-text-not-contains.png), [Remove Empty Day](filter-remove-empty-day.png)

## K2 — Drill Down và Add as New Query

| Thao tác | Tên UI và binding M | Kết quả |
|---|---|---|
| Tiêu đề Day ở Staged ▸ Drill Down | Day, `Day = Staged[Day]` | List Tools, cột `List`, 8 mục như cột Day gốc, giữ null và Error ở đúng vị trí |
| Ô Day dòng 2 ở Source ▸ Drill Down ▸ Continue | Navigation, `Day = Source{1}[Day]` | Hiện scalar `1/2/2025` dưới thanh công thức, DateTime Tools. Staged và bước Day cũ bị thay, Source giữ nguyên. |
| Ô Qty dòng 1 ở Source khi còn Staged và Filtered Rows ▸ Add as New Query | Truy vấn Qty, Source sao chép nguyên `#table`, Navigation có binding `Qty1 = Source{0}[Qty]` | Truy vấn mới được chọn, scalar `0`, Number Tools. Query1 giữ đủ các bước của nó. |
| Tiêu đề Label ở Staged cuối ▸ Add as New Query | Truy vấn Label với Source, Staged, Label1. Biểu thức cuối `Staged[Label]` | 8 mục `Alpha`, `alphabet`, `beta`, chuỗi rỗng, null, dấu cách, Error, `Alpha` |

Hộp `Navigation Step` khi drill từ bước giữa ghi `You are about to create a navigation step that replaces the subsequent steps. Do you want to continue?`, nút Continue/Cancel. Row trong M đếm từ 0. Add as New Query dùng bản sao phần truy vấn đến bước chọn, kể cả khi bước đó chưa cuối, rồi thêm binding điều hướng. Tên binding tránh tên của truy vấn mới, ví dụ `Qty1`. Undo cho BI Pro thuộc tiêu chí A06. [Danh sách](drill-down-column.png), [Hộp Navigation](navigation-confirm.png), [Scalar](drill-down-cell.png), [M scalar](drill-down-cell-m.png), [M truy vấn mới](add-query-cell-m.png), [Truy vấn danh sách](add-query-column.png)

## K2 — kiểu cột và lỗi chuyển kiểu

Bấm biểu tượng kiểu ở đầu tiêu đề mở theo thứ tự Decimal Number, Fixed decimal number, Whole Number, Percentage, Date/Time, Date, Time, Date/Time/Timezone, Duration, Text, True/False, Binary, Using Locale... . Transform ▸ Data Type có 12 kiểu này. Home ▸ Data Type là đường vào Ribbon tương ứng, danh sách 12 kiểu đã ghi ở VM-F3. Binary trong probe có nút Combine Files ở mép phải thay vị trí mũi tên lọc. [Biểu tượng kiểu](menu-kieu.png), [Transform](transform-data-type.png), [Lưới kết quả](probe-converted-grid.png), [VM-F3](../../phase-f-evidence/vm-f3/QUAN-SAT.md)

`Change Type with Locale` có Data Type mặc định kiểu hiện tại (Text), Locale `English (United States)`, OK, Cancel. Dropdown kiểu có đủ 12 lựa chọn. Chọn Time thì hiện `Sample input values:` với `2:45 PM`, `2:45:33 PM`. Bấm OK sinh bước `Changed Type with Locale` và M nguyên văn sau.

```powerquery
#"Changed Type with Locale" = Table.TransformColumnTypes(Staged, {{"Input", type time}}, "en-US")
```

Cột Input theo thứ tự ID 1–8 là Error, Error, `1:04:05 PM`, Error, Error, Error, Error, null. Lỗi ID 1 mở thông báo `Expression.Error: We couldn't parse the input provided as a Time value.`, `Details:` rồi `1.23456`. [Mặc định](locale-default.png), [Danh sách kiểu](locale-types.png), [Mẫu Time](locale-time.png), [Kết quả](changed-type-time.png), [Chi tiết lỗi](loi-doi-time.png)

Probe đổi đồng thời bằng `Currency.Type`, `Percentage.Type`, `type time`, `type datetimezone`, `type duration`, `type binary` trong `Table.TransformColumnTypes`. Desktop lưới trình bày Fixed thành 1.23 và -1.23, trong probe văn bản hoá giá trị thành 1.2346 và -1.23460. Percentage hiển thị 12.50% cho cả "12.5%" và "0.125" (giá trị 0.125). `Time` lưới có giây. `Zoned` giữ dấu và phút lệch múi giờ. `Duration` giữ số ngày và dấu âm. `Binary` dùng Base64, "QQ==" → `41` hex, "oops" cũng là Base64 hợp lệ → `a28a6c`. Hàng null giữ null. Lỗi nguồn giữ `Expression.Error: upstream` cho cả sáu ô. Với "oops", Fixed/Percent là DataFormat.Error về Number, Time/Duration là Expression.Error, Zoned là DataFormat.Error về DateTimeZone. Bảng TSV có nguyên văn từng lỗi. [M của probe](probe-dot1.m), [Lưới đổi kiểu](probe-converted-grid.png), [83 kết quả](probe-results.tsv)

## Phần còn đối chiếu

[SUY ĐOÁN] chỉ những mục ghi trong [CHECKLIST.md](CHECKLIST.md). Bằng chứng Phase F có ngày và build riêng. Những hành vi riêng của BI Pro như snapshot Undo, hủy tác vụ Swift và bảo toàn byte PBIX cần kiểm ở cổng của vai thực hiện.
