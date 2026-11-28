# Phase K: Hoàn thiện Power Query Editor

Trạng thái: **bản nháp chờ duyệt** (2026-11-28). Chưa viết code, chưa tạo `specs/`.

## 1. Mục tiêu

Mọi chức năng của Power Query Editor trong Power BI Desktop mà BI Pro làm được ngoại tuyến đều dùng được, số liệu và mã M khớp Desktop. Phần cố ý không làm ghi ở mục 6.

## 2. Cách rà soát và giới hạn

Rà bằng đọc mã (`Sources/BIPro/Query/`, `Sources/MEngine/`, `docs/ui-test/COVERAGE.tsv`) trên bản 0.3 Beta build 131. Chưa chạy app, chưa chạy test, chưa quan sát thêm trên Power BI Desktop. Lỗi ghi **[đọc mã]** cần một test đỏ trước khi sửa. Danh sách chức năng Desktop mà Ribbon không thể hiện (menu chuột phải, hộp thoại) lấy từ hiểu biết chung, **[SUY ĐOÁN]** tới khi quan sát VM.

## 3. Đã dùng được

43 mục Ribbon: Close & Apply, Refresh Preview, Advanced Editor, Choose/Remove Columns, Keep/Remove Rows, Sort, Split Column, Group By, Data Type, Using Locale, Promote Headers, Replace Values/Errors, Fill, Pivot, Unpivot, Move, Format, Extract, một phần Date, Index, Custom Column, Duplicate, Merge, Append, Query Dependencies, các ô ở tab View. Cùng với đó là Applied Steps (đổi tên, xoá, đổi chỗ, chèn), thanh công thức, hồ sơ cột 1.000 dòng, hoàn tác.

## 4. Chỗ chưa hoàn thiện

### 4.1 Lỗi và giới hạn gốc (nặng nhất)

| # | Hiện tượng | Chỗ trong mã |
|---|---|---|
| G1 | Mọi bước của truy vấn đã nạp đọc từ `.pbix` (và bước nguồn của Get Data) bị **khoá**: không sửa, xoá, đổi chỗ, chèn trước. Lưu rồi mở lại thì các bước người dùng đã thêm cũng khoá. Ngoại lệ: bảng Enter Data và truy vấn tắt Enable load. Gỡ khoá chỉ qua Advanced Editor (sửa phần đầu) hoặc khi truy vấn phụ thuộc được chạy lại lúc Apply. | `QueryEditorState.addQueries(from:)`, `lockedReason` |
| G2 | **[đọc mã]** Tham số truy vấn bị loại khỏi danh sách và không được đưa vào môi trường xem trước/Apply, nên truy vấn dùng tham số sẽ báo tên chưa khai báo khi phải chạy lại. `RefreshCoordinator` thì có đưa vào. | `QueryEditorState.preparedCache` |
| G3 | Advanced Editor luôn hiện "Không có lỗi cú pháp" cho tới khi bấm Done, kể cả khi đang gõ sai. | `AdvancedEditorSheet.swift` |
| G4 | **[đọc mã]** Cột đang chọn không được bỏ khi đổi truy vấn, đổi bước hay đổi tên cột, nên lệnh Ribbon có thể nhắm vào cột không còn tồn tại. | `QueryEditorWindow.initDefaultColumnSelection` |
| G5 | **[đọc mã]** ⌘Z và ⇧⌘Z gắn vào nút ở khung Query Settings; đóng khung thì mất phím tắt. | `AppliedStepsView.footerActions` |

### 4.2 Khung Queries và Applied Steps

- Menu truy vấn chỉ có Enable load và Rename. Thiếu: truy vấn trống, xoá, nhân bản, tham chiếu, sắp thứ tự, nhóm thư mục, thuộc tính (mô tả, Include in report refresh).
- Không đổi tên được truy vấn đã nạp thành bảng.
- Bánh răng của bước chỉ chạy với Enter Data; không mở lại được hộp thoại của Filter, Replace, Split, Group By, Merge, Append, Custom Column, Pivot…
- Thiếu: Delete Until End, Insert Step After, Extract Previous, mô tả bước.

### 4.3 Lưới xem trước

- Không có menu chuột phải ở tiêu đề cột, ô và góc bảng.
- Bấm biểu tượng kiểu không mở menu kiểu. Menu Data Type thiếu Fixed Decimal, Percentage, Date/Time/Timezone, Time, Duration, Binary. Using Locale chỉ có 4 kiểu.
- Không kéo đổi thứ tự cột, không đổi bề rộng (cố định 140 pt), Shift không chọn khoảng, không có phím Delete, không chép ô/cột/bảng.
- Hộp lọc chỉ có danh sách giá trị. Thiếu: sắp xếp, xoá lọc, tìm kiếm, Remove Empty, Load more, bộ lọc Text/Number/Date với And/Or.

### 4.4 Nút Ribbon đang xám (57)

| Tab | Số | Nút |
|---|---|---|
| Home | 9 | New Source, Recent Sources, Enter Data, Data source settings, Manage Parameters, Export query results, Properties, Manage, Combine Files |
| Transform | 17 | Transpose, Count Rows, Detect Data Type, Rename, Convert to List, Merge Columns, Parse, Statistics, Standard, Scientific, Trigonometry, Rounding, Information, Time, Duration, Run R, Run Python |
| Add Column | 14 | Column From Examples, Invoke Custom Function, Conditional Column, Format, Merge Columns, Parse, 6 nhóm số, Time, Duration |
| View | 2 | Always allow, Go to Column |
| Tools | 4 | Diagnose Step, Start, Stop, Options |
| Help | 11 | Liên kết web |

### 4.5 Hộp thoại còn thiếu tuỳ chọn

- Split by Delimiter: chỉ nhập dấu và số cột. Thiếu: danh sách dấu có sẵn, trái nhất/phải nhất/mỗi lần, tách thành dòng.
- Group By: thiếu All Rows.
- Merge, Append: thiếu "as New"; Merge thiếu fuzzy matching.
- Soạn M (thanh công thức, Advanced Editor, Custom Column): không tô màu, không gợi ý.
- Hồ sơ cột chỉ trên 1.000 dòng đầu.

### 4.6 M engine

Khoảng 125 hàm thư viện (`Table.*` 46, `Text.*` 19, `List.*` 17, `Date.*` 12, `Number.*` 7). Không có `Time.*`, `Duration.*`; `Number.*` chỉ có đổi kiểu, trị tuyệt đối, chia và làm tròn cơ bản, thiếu toán, lượng giác, thông tin. M viết tay hoặc M do Desktop sinh dùng hàm khác sẽ báo "Chưa hỗ trợ". G1 phụ thuộc trực tiếp vào độ phủ này.

## 5. Lát việc

Chạy theo 4 đợt (K0+K2, K3+K4, K1+K5, K6+K7). Mỗi đợt chốt hợp đồng trước, rồi hai worker làm song song trên hai tầng không giao tệp: Codex (engine, trạng thái, PBIX) và Antigravity (giao diện). Task chi tiết ở [PHASE_K_TASKS.md](PHASE_K_TASKS.md). Phase đã chi tiết tới task trong `docs/` nên theo quy trình `docs/tasks/`, không tạo `specs/`. Cỡ: S/M/L.

| Lát | Nội dung | Nút bật | Cần trước | Cỡ |
|---|---|---|---|---|
| **K0 Nền** | G1–G5. Đánh giá từ M thật; nguồn không đọc được thì xem trước bằng dữ liệu đã lưu và nêu lý do; bước dùng hàm chưa hỗ trợ giữ khoá kèm tên hàm. Kiểm kê hàm M trong các PBIX mẫu và bổ sung phần thiếu. Đưa tham số vào môi trường đánh giá. | 0 | | L |
| **K1 Truy vấn và bước** | Mục 4.2. Đọc ngược biểu thức M của bước thành lệnh để bánh răng mở lại hộp thoại; không nhận ra thì sửa ở thanh công thức. | Properties, Manage (2) | K0 | L |
| **K2 Lưới** | Mục 4.3. | Go to Column (1) | K0 | L |
| **K3 Biến đổi bảng, cột, văn bản** | Transpose, Count Rows, Detect Type, Rename, Convert to List, Merge Columns, Parse (JSON, XML), Format (gồm Add Prefix/Suffix); Split đủ tuỳ chọn; Group By All Rows; Index tuỳ chỉnh. | 10 | K0 | L |
| **K4 Số, ngày, giờ, khoảng thời gian** | 6 nhóm số, Time, Duration, phần Date còn thiếu, ở cả Transform và Add Column; hàm M tương ứng; kiểu Time và Duration đi suốt tới mô hình và lưu `.pbix`. | 16 | K3 | L |
| **K5 Cột nâng cao và hàm tuỳ chỉnh** | Conditional Column, Create Function, Invoke Custom Function, Merge/Append as New, fuzzy matching; Column From Examples làm sau cùng với tập mẫu biến đổi hữu hạn. | 3 | K1, K3 | L |
| **K6 Tham số và nguồn** | Manage Parameters, Always allow, Data source settings, New Source, Recent Sources, Enter Data trong editor, nguồn Folder và Combine Files, Export query results (CSV). | 8 | K1, K5 | L |
| **K7 Soạn M, hồ sơ, chẩn đoán** | Tô màu và gợi ý M; hồ sơ cột toàn bộ dữ liệu; Tools: đo thời gian và số dòng từng bước (không có query plan hay folding). | 4 | K0 | M |

Tổng nút bật: 44. Còn xám: Help (11), Run R, Run Python.

### Điều kiện xong của mỗi lát

1. Quan sát Power BI Desktop trước khi viết code, ghi ở `docs/phase-k-evidence/vm-k<n>/QUAN-SAT.md`: tên bước, mã M nguyên văn, giá trị xem trước, lỗi từng ô, tuỳ chọn hộp thoại.
2. Test Swift: mã M sinh ra khớp nguyên văn; kết quả đánh giá khớp giá trị Desktop. Quy tắc chưa quan sát ghi `[SUY ĐOÁN]`.
3. PBIX do BI Pro lưu mở được trong Desktop, bộ phép kiểm kiểu `pq-editor-transform-checks.m` đạt hết.
4. UI test cho phần sửa; cập nhật `docs/ui-test/COVERAGE.tsv`, `python3 scripts/ui_coverage.py check` qua.
5. `swift build`, test liên quan qua. Chỉ test phần thay đổi.

Riêng K0: với mỗi PBIX mẫu đọc được nguồn trên máy, chạy lại M cho bảng trùng dữ liệu đã lưu; nguồn thiếu thì dữ liệu mô hình giữ nguyên sau Apply và lưu.

## 6. Ngoài phạm vi (đề xuất)

- Help: liên kết web của Microsoft (quyết định Phase J).
- Chạy mã R, Python: cần runtime ngoài.
- Nút AI, cloud (hiến pháp).
- Nguồn SQL Server, web, đám mây; query folding, View Native Query, DirectQuery, dataflow, gateway, mức riêng tư (đã loại ở `specs/010`, `specs/011`).

## 7. Rủi ro

| Rủi ro | Giảm thiểu |
|---|---|
| Gỡ khoá bước làm chạy lại M cho kết quả khác dữ liệu Desktop đã lưu, Apply ghi đè dữ liệu đúng | Chỉ truy vấn người dùng đã sửa mới thay bảng; chạy lỗi hoặc nguồn thiếu thì giữ dữ liệu cũ; golden K0 so từng bảng |
| Đường dẫn nguồn kiểu Windows không đọc được trên macOS | Giữ cách xem trước bằng dữ liệu đã lưu; K6 cho đổi đường dẫn trong Data source settings (K0 vẫn sửa được ở Advanced Editor) |
| Fuzzy matching, Column From Examples không khớp được thuật toán Desktop | Làm cuối K5; ghi rõ phạm vi khớp trong spec |
| Phạm vi lớn | Mỗi lát một `specs/NNN-…/`, ra bản dùng được; dừng duyệt sau spec, plan, tasks |

## 8. Quyết định

Tạm chốt theo đề xuất khi người dùng yêu cầu chia task (2026-11-28), đổi được trước khi giao worker:

1. Phạm vi và phần loại như mục 5 và 6.
2. Fuzzy matching và Column From Examples: làm, thuộc K5.
3. Máy ảo: **người dùng cho phép ngày 2026-11-28**, agent (lead và worker) được điều khiển máy ảo trong Phase K, theo luật ở [tasks/k-vm.md](tasks/k-vm.md). W0 quan sát trước khi viết code; `[SUY ĐOÁN]` chỉ dùng cho điều không quan sát được.
4. Người dùng tự chạy và trò chuyện với Codex, Antigravity; không chạy worker không tương tác.
