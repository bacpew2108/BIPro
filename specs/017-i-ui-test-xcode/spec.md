# Đặc tả tính năng: Phase I — Hạ tầng và bộ test giao diện bằng Xcode (UI test), phủ toàn bộ chức năng

**Thư mục spec:** `specs/017-i-ui-test-xcode/`
**Nhánh:** `main` (không tạo nhánh riêng)
**Ngày lập:** 2026-11-24 · **Sửa phạm vi:** 2026-11-24 (mở rộng từ "6 luồng" sang "tất cả chức năng và phím bấm", theo yêu cầu người dùng)
**Trạng thái:** Đã duyệt (phạm vi "tất cả") · đã qua `/speckit-analyze` và sửa (I1, I2, U1–U4, G1–G5, F1–F3, R1) · sẵn sàng `implement` khi người dùng cho phép
**Đầu vào:** Phase I — dùng Xcode 26.3 để test giao diện BI Pro tự động và **phủ tất cả chức năng, phím bấm**, thay hẳn cách test GUI bằng `cliclick`/`osascript` đã thử ngày 2026-11-24 (kết quả ở `build/gui-test/results.tsv`, không commit).
**Tài liệu cấp trên:** chưa có tài liệu `docs/` riêng cho Phase I. Nếu plan cần tài liệu cấp trên thì lập `docs/PHASE_I_UI_TEST.md` trước, mâu thuẫn thì sửa `docs/` trước.

## Quan sát Power BI *(bắt buộc theo hiến pháp, nguyên tắc I)*

**Không áp dụng.** Phase này là hạ tầng test, không thêm hay đổi hành vi nào của Power BI. Tiêu chí khớp golden thay bằng các tiêu chí ở mục "Tiêu chí thành công": test chạy ổn định, lặp lại được, mỗi lỗi đã biết có test đỏ trước khi sửa, và **mọi chức năng/phím trong sổ phủ đều có ca test hoặc lý do miễn được ghi rõ**. Số liệu mà các test đọc (ví dụ KPI trên báo cáo mẫu) lấy từ kết quả đã khớp Power BI ở các phase trước, không tính lại.

## Bối cảnh và lý do

Đợt test GUI thủ công ngày 2026-11-24 tìm được nhiều lỗi thật nhưng cũng lộ ra giới hạn của cách bấm bằng toạ độ:

- Vị trí cửa sổ app đổi theo mỗi lần mở (màn phụ, màn chính, các toạ độ khác nhau) nên script phải tính lại toạ độ liên tục.
- Không tự kiểm được việc tích ô chọn trường trong Data pane.
- Liệt kê phần tử trên báo cáo lớn mất khoảng 60 giây mỗi lần.
- Kết quả chỉ nằm trong thư mục tạm, không phải test nằm trong repo để chạy lại.

Lỗi đã biết: kéo di chuyển visual không chạy (BUG-05), resize không đổi nội dung trực tiếp (BUG-06), Light → System không đổi ngay (BUG-04) — ba lỗi này đã sửa ở commit `123d28a` nhưng chưa có test tự động nào giữ nó khỏi tái phát. Còn tồn: BUG-01 (`Untitled.pbix` tạm xuất hiện trong danh sách Recent), BUG-02 và BUG-03 (chuỗi Việt/Anh lẫn nhau).

**Quy mô app cần phủ** (đếm trong mã ngày 2026-11-24): 122 mã trong `RibbonCommandID`, gồm **117 nút bấm được** và 5 mã container (`clipboardStack`, `themeActionsStack`, `drillActionsStackLeft`, `drillActionsStackRight`, `formattingQuickRow`; không phải nút) trên 15 Ribbon (19 khe view × tab), khoảng 20 tổ hợp phím riêng (`⌘Z`, `⇧⌘Z`, `⌘E`, `⌘X/C/V`, `⌘S`, `⇧⌘S`, `⇧⌘R`, `⌘O`, `⌘N`, `⌘K`, `⌘G`, `⇧⌘G`, `⌘D`, `⌘W`, `⌘↩`, `⌘.`, `⌘,`…) cộng Enter/Esc của các hộp thoại và phím mũi tên nhích visual, 40 loại visual, 5 workspace (Report, Table, Model, DAX query, TMDL), 6 connector Get Data cùng Enter Data, Power Query, Format/Analytics/Filters pane, Bookmark, RLS, xuất tệp, Quick Look.

## Kịch bản người dùng & kiểm thử *(bắt buộc)*

Người dùng chính ở phase này là **người phát triển BI Pro** (bạn và agent): cần một lệnh duy nhất để biết giao diện còn hoạt động đúng sau mỗi thay đổi, và biết chắc **chức năng nào đã được test, chức năng nào chưa và vì sao**.

### User Story 1 — Chạy bộ UI test bằng một lệnh, kết quả ổn định (Ưu tiên: P1)

Người phát triển chạy một lệnh, app tự mở, test bấm thật vào giao diện và báo qua/trượt từng ca, rồi app tự đóng. Test tìm phần tử theo mã định danh ổn định, không theo toạ độ pixel, nên không phụ thuộc vị trí hay kích thước cửa sổ.

**Vì sao P1:** mọi story sau đều đứng trên nền này.

**Kiểm thử độc lập:** chạy lệnh trên máy sạch (chưa có app đang chạy); có ít nhất một ca mở file và kiểm thấy báo cáo hiện ra; chạy lại 5 lần liên tiếp cho cùng kết quả.

**Kịch bản chấp nhận:**

1. **Cho** app chưa chạy, **Khi** chạy lệnh test giao diện, **Thì** app được mở bởi chính bộ test, ca mở file mẫu qua, app được đóng khi test xong.
2. **Cho** cửa sổ app mở ở vị trí hoặc màn hình khác nhau giữa hai lần chạy, **Khi** chạy lại, **Thì** kết quả không đổi.
3. **Cho** một phần tử giao diện không tìm thấy, **Khi** test trượt, **Thì** báo cáo nêu tên phần tử và kèm ảnh chụp cửa sổ lúc trượt.
4. **Cho** test đã chạy, **Khi** xem cài đặt app của người dùng (ngôn ngữ, giao diện, danh sách gần đây), **Thì** không có gì bị đổi: test chạy trên vùng cài đặt cô lập.

---

### User Story 2 — Khoá lỗi đã biết bằng test, đỏ trước rồi mới sửa (Ưu tiên: P1)

Mỗi lỗi đã tìm thấy có một test tái hiện đúng triệu chứng. Với lỗi còn tồn, test phải **đỏ** trên mã hiện tại rồi mới sửa. Với lỗi đã sửa, test **xanh** và đóng vai trò chống tái phát.

**Vì sao P1:** đây là lý do chính của việc chuyển sang Xcode; các lỗi này (đặc biệt BUG-05) từng lọt qua 2553 unit test vì nằm ở tầng giao diện.

**Kiểm thử độc lập:** với từng lỗi, thấy test đỏ trên mã trước sửa (hoặc trên bản cố ý hoàn nguyên) và xanh sau sửa.

**Kịch bản chấp nhận:**

1. **Cho** BUG-05, **Khi** kéo một visual sang chỗ khác, **Thì** vị trí đổi và hoàn tác được trong một bước; test đỏ nếu visual không dời.
2. **Cho** BUG-06, **Khi** đang giữ chuột kéo tay nắm một biểu đồ, **Thì** nội dung biểu đồ đã co giãn theo ngay trong lúc kéo (không phải sau khi thả).
3. **Cho** BUG-04, **Khi** đang ở Light rồi chọn System lúc hệ thống ở Dark, **Thì** giao diện chuyển Dark ngay khi hộp Cài đặt còn mở.
4. **Cho** BUG-01, **Khi** mở Blank report chưa lưu rồi xem danh sách Recent, **Thì** không có tệp `Untitled.pbix` tạm trong danh sách; test đỏ trên mã hiện tại, rồi sửa.
5. **Cho** BUG-02 và BUG-03, **Khi** chọn Tiếng Việt (hoặc English) rồi duyệt các màn hình đã liệt kê, **Thì** không còn chuỗi nào thuộc ngôn ngữ còn lại (kể cả nhãn "DỮ LIỆU" ở bảng Fields khi chọn English, và các thẻ "Import data from Excel…" khi chọn Tiếng Việt); test đỏ trước, rồi sửa.

---

### User Story 3 — Sổ phủ: biết chính xác chức năng nào đã test (Ưu tiên: P1)

Có một **sổ phủ** liệt kê mọi chức năng, lệnh và phím bấm của app, mỗi mục gắn với ca test đang phủ nó, hoặc với lý do miễn nếu không test tự động được. Một lệnh kiểm tự động so sổ phủ với mã nguồn: thêm một lệnh Ribbon, loại visual hay phím tắt mới mà chưa có mục trong sổ thì kiểm **trượt**.

**Vì sao P1:** "tất cả" chỉ có nghĩa khi đo được. Không có sổ thì không ai biết đã phủ hết chưa.

**Kiểm thử độc lập:** chạy lệnh kiểm sổ phủ trên mã hiện tại (đạt), rồi thêm tạm một mã lệnh Ribbon giả vào mã nguồn (trượt, nêu tên mã thiếu).

**Kịch bản chấp nhận:**

1. **Cho** sổ phủ đầy đủ, **Khi** chạy lệnh kiểm, **Thì** báo mọi mã lệnh Ribbon, loại visual, tổ hợp phím và workspace trong mã nguồn đều có mục, và in số mục phủ/miễn.
2. **Cho** một mã lệnh mới chưa có trong sổ, **Khi** chạy kiểm, **Thì** trượt và nêu rõ tên mã.
3. **Cho** một mục "miễn", **Khi** đọc sổ, **Thì** thấy lý do cụ thể (ví dụ cần Windows hoặc VM, hộp chọn tệp của hệ thống không điều khiển được, cần máy chủ ngoài), không có mục "miễn" trống lý do.
4. **Cho** một chức năng bị vô hiệu có chủ ý (Windows/cloud/AI), **Khi** test, **Thì** ca kiểm nút ở trạng thái vô hiệu kèm tooltip nêu lý do, và được tính là đã phủ.

---

### User Story 4 — Phủ các luồng chính của giao diện (Ưu tiên: P2)

Bộ test bao các luồng người dùng hay đi nhất, kể cả những chỗ cách bấm bằng toạ độ không kiểm được.

**Vì sao P2:** có giá trị sau khi nền (story 1) và sổ phủ (story 3) ổn.

**Kiểm thử độc lập:** từng luồng chạy riêng và qua trên báo cáo mẫu.

**Kịch bản chấp nhận:**

1. **Cho** màn Khởi động, **Khi** chọn Blank report hoặc mở file mẫu, **Thì** vào đúng workspace với trạng thái đúng (trống hoặc đủ trang và visual).
2. **Cho** menu File (Backstage), Options, Cài đặt `⌘,`, **Khi** mở và thao tác từng mục đang bật, **Thì** hộp thoại hiện đúng nội dung; mục vô hiệu hiện kèm tooltip giải thích.
3. **Cho** báo cáo mẫu, **Khi** bấm một điểm dữ liệu rồi bỏ chọn, **Thì** các visual khác lọc chéo rồi trở lại số liệu ban đầu.
4. **Cho** pane Dữ liệu, **Khi** tích ô chọn của một trường với một visual đang chọn, **Thì** trường được thêm vào visual (và bỏ tích thì được gỡ).
5. **Cho** Appearance Light/Dark/System và ngôn ngữ Việt/Anh, **Khi** đổi trong Cài đặt, **Thì** giao diện đổi ngay, và đổi bền qua lần mở sau.
6. **Cho** DAX Query View, **Khi** gõ một truy vấn mẫu và chạy, **Thì** bảng kết quả hiện đúng số hàng và giá trị đã biết.

---

### User Story 5 — Quét toàn bộ lệnh Ribbon (Ưu tiên: P2)

Mỗi lệnh trong 117 nút Ribbon (122 mã trừ 5 container) trên mọi tab và mọi workspace được bấm và phân loại: chạy đúng (có hiệu ứng thấy được, hoặc mở đúng hộp thoại), vô hiệu có chủ ý (kèm tooltip), hoặc lỗi (bấm mà không phản hồi, hoặc app sập).

**Vì sao P2:** Ribbon là cửa vào của hầu hết chức năng; quét theo danh mục phủ rộng nhanh và bắt được nút "chết".

**Kiểm thử độc lập:** quét riêng từng tab; mỗi lệnh cho ra một dòng kết quả trong báo cáo.

**Kịch bản chấp nhận:**

1. **Cho** từng workspace và từng tab của nó, **Khi** bấm lần lượt mọi nút đang bật, **Thì** mỗi nút có hiệu ứng mong đợi ghi trong sổ phủ (hộp thoại mở, trạng thái đổi, hoặc nội dung xuất hiện) và app không sập.
2. **Cho** nút đang vô hiệu, **Khi** rê chuột, **Thì** có tooltip nêu lý do, và nút không thể bấm.
3. **Cho** lệnh mở hộp thoại, **Khi** test xong, **Thì** hộp thoại được đóng và trạng thái trở về như trước, để lệnh kế tiếp không bị ảnh hưởng.
4. **Cho** lệnh làm đổi báo cáo, **Khi** test xong, **Thì** hoàn tác được và kiểm Undo hoạt động đúng một bước.
5. **Cho** nút không phản hồi dù đang bật, **Khi** quét, **Thì** ca trượt và nêu mã lệnh, tab, workspace.

---

### User Story 6 — Phủ toàn bộ phím bấm (Ưu tiên: P2)

Mọi tổ hợp phím và phím điều hướng của app được gõ thật và kiểm tác dụng thấy được: phím menu (`⌘N`, `⌘O`, `⌘S`, `⇧⌘S`, `⌘W`), chỉnh sửa (`⌘Z`, `⇧⌘Z`, `⌘X/C/V`, `⌘D`), chế độ (`⌘E`), nhóm (`⌘G`, `⇧⌘G`), làm mới (`⇧⌘R`), tìm kiếm (`⌘K`), cài đặt (`⌘,`), chạy truy vấn (`⌘↩`), phím nhích visual bằng mũi tên (có và không giữ Shift), Enter/Esc của từng hộp thoại.

**Vì sao P2:** phím tắt thường hỏng im lặng khi giao diện đổi; chỉ test gõ thật mới bắt được.

**Kiểm thử độc lập:** mỗi phím một ca, chạy riêng được; sổ phủ liệt kê từng phím.

**Kịch bản chấp nhận:**

1. **Cho** từng tổ hợp phím trong sổ, **Khi** gõ ở ngữ cảnh đúng, **Thì** thấy tác dụng mong đợi (hộp mở, trạng thái đổi, nội dung đổi).
2. **Cho** cùng tổ hợp phím ở ngữ cảnh không hợp lệ (ví dụ `⌘G` khi chưa chọn gì), **Khi** gõ, **Thì** không có tác dụng phụ và app không sập.
3. **Cho** hộp thoại có nút mặc định và nút huỷ, **Khi** gõ Enter hoặc Esc, **Thì** nút tương ứng chạy.
4. **Cho** phím mũi tên khi một visual đang chọn, **Khi** gõ, **Thì** visual nhích đúng một bước (lớn hơn khi giữ Shift) và hoàn tác được.
5. **Cho** phím tắt khi ô nhập chữ đang giữ focus, **Khi** gõ `⌘Z`, **Thì** hoàn tác văn bản trước, đúng như hành vi đã ghi nhận.

---

### User Story 7 — Quét 40 loại visual (Ưu tiên: P2)

Mỗi loại trong 40 loại visual được thêm vào trang, gán trường theo quy tắc của loại đó, vẽ ra, đổi sang loại khác, hoàn tác và xoá, không sập.

**Vì sao P2:** số loại lớn và mỗi loại có đường vẽ riêng; lỗi vẽ hay nằm ở loại ít dùng.

**Kiểm thử độc lập:** mỗi loại một ca; thêm bằng bấm ô trong Visualizations.

**Kịch bản chấp nhận:**

1. **Cho** từng loại visual, **Khi** thêm vào trang và gán trường hợp lệ, **Thì** visual vẽ ra có nội dung (không placeholder, không báo lỗi).
2. **Cho** loại visual chưa hỗ trợ (R/Python/Key influencers/Q&A…), **Khi** xem, **Thì** ô vô hiệu kèm tooltip nêu lý do.
3. **Cho** một visual đã có, **Khi** đổi sang loại khác tương thích, **Thì** trường được giữ theo quy tắc chuyển đổi và vẽ lại đúng.
4. **Cho** từng loại, **Khi** xoá rồi hoàn tác, **Thì** visual trở lại đúng vị trí và nội dung.

---

### User Story 8 — Phủ các khu vực còn lại của app (Ưu tiên: P2)

Các khu vực ngoài canvas cũng được test bấm thật theo từng chức năng chính: Table view, Model view (Measure, cột tính toán, bảng tính toán, Quick Measure, quan hệ và Manage relationships, Mark as Date Table, Manage Roles và View As), TMDL view, Get Data (CSV, Excel, JSON, SQLite, Parquet, PostgreSQL nếu có máy chủ) và Enter Data, Power Query (bước biến đổi, Advanced Editor, Close & Apply), Refresh, Format pane, Analytics pane, Filters pane (cơ bản, nâng cao, ngày), Bookmark và Edit interactions, trang (thêm, đổi tên, nhân đôi, xoá), Chèn (hộp chữ, hình khối, nút, ảnh), Theme, Conditional Formatting, Export (PDF, PNG, CSV), Lưu/Lưu thành/Mở lại, Quick Look.

**Vì sao P2:** đây là phần lớn chức năng của app; sổ phủ đòi mọi mục có ca hoặc có lý do miễn.

**Kiểm thử độc lập:** từng khu vực chạy riêng trên bản sao báo cáo mẫu hoặc tài liệu trống.

**Kịch bản chấp nhận:**

1. **Cho** từng khu vực, **Khi** thao tác chức năng chính của nó, **Thì** thấy kết quả đúng (số liệu đã biết, trạng thái đổi, tệp được tạo).
2. **Cho** thao tác ghi tệp (Lưu, Xuất), **Khi** xong, **Thì** tệp ra đúng nơi ở thư mục làm việc của test, đọc lại được, và tệp gốc không bị ghi.
3. **Cho** thao tác lỗi (nguồn dữ liệu sai, truy vấn M hỏng), **Khi** chạy, **Thì** app báo lỗi rõ và giữ nguyên dữ liệu cũ.
4. **Cho** nguồn cần máy chủ ngoài (PostgreSQL) mà máy không có, **Khi** chạy, **Thì** ca bị bỏ qua kèm lý do, không báo trượt.
5. **Cho** khu vực thấy trong sổ là "miễn" (ví dụ xem trước Quick Look, hộp chọn tệp của hệ thống), **Khi** đọc sổ, **Thì** có lý do và cách người dùng kiểm tay.

---

### User Story 9 — Đo hiệu năng kéo/resize bằng công cụ chuyên dụng (Ưu tiên: P2)

Người phát triển có quy trình đo được thời gian dựng mỗi khung hình khi kéo di chuyển và kéo resize một visual (đặc biệt biểu đồ combo), cùng số đo nền để so sau mỗi thay đổi.

**Vì sao P2:** lag là phản hồi của người dùng; chỉ đo gián tiếp (độ trễ sau khi thả chuột) chưa đủ để tối ưu.

**Kiểm thử độc lập:** làm theo tài liệu quy trình, ra được số đo cho cả hai kịch bản trên báo cáo mẫu và ghi vào tài liệu.

**Kịch bản chấp nhận:**

1. **Cho** báo cáo mẫu với một biểu đồ combo, **Khi** chạy kịch bản kéo di chuyển, **Thì** có số liệu thời gian mỗi khung hình (trung bình và khung chậm nhất).
2. **Cho** cùng báo cáo, **Khi** chạy kịch bản kéo resize, **Thì** có số liệu tương tự.
3. **Cho** số đo nền đã ghi, **Khi** sau này đo lại, **Thì** so sánh được cùng điều kiện (cùng file mẫu, cùng cỡ cửa sổ).

---

### User Story 10 — Không phá quy trình build và đóng gói hiện có (Ưu tiên: P1)

Thêm hạ tầng test không làm đổi cách build, test và đóng gói đang dùng.

**Vì sao P1:** đây là ràng buộc chặn: hơn 2500 unit test và bước đóng gói là nền của mọi phase.

**Kiểm thử độc lập:** chạy `swift build`, `swift test`, `zsh scripts/build-app.sh release` trước và sau, so kết quả.

**Kịch bản chấp nhận:**

1. **Cho** repo sau khi thêm hạ tầng, **Khi** chạy `swift build` và `swift test --no-parallel`, **Thì** vẫn qua đủ như trước (không giảm số test, không thêm lỗi).
2. **Cho** repo sau khi thêm hạ tầng, **Khi** chạy `zsh scripts/build-app.sh release`, **Thì** tạo ra `build/BI Pro.app` v1.3.0 với hai extension Quick Look, và `codesign --verify --deep --strict` đạt.
3. **Cho** các thay đổi, **Khi** xem danh sách tệp đổi, **Thì** chỉ là thêm mới (dự án test, mã định danh, tài liệu) hoặc sửa nhỏ không đổi hành vi, không xoá hay đổi cấu trúc thư mục `Sources/`.

## Trường hợp biên

- App đã chạy sẵn khi bắt đầu test (do người dùng mở): bộ test phải dùng được hoặc đóng và mở lại có kiểm soát, không treo.
- Lần đầu chạy, macOS hỏi quyền Accessibility/Automation cho trình chạy test: test phải dừng với thông báo rõ nếu thiếu quyền, không im lặng "qua".
- Báo cáo mẫu lớn (Nhom6, 54 MB) nạp chậm: test chờ đến khi giao diện sẵn sàng (có điều kiện chờ, không `sleep` cố định) và có giới hạn thời gian.
- Tệp mẫu gốc ở `~/Downloads/bipro-golden/` thiếu: các test cần nó báo "bỏ qua" kèm lý do, không báo trượt; luôn làm việc trên bản sao, không ghi đè gốc.
- Test làm đổi cài đặt người dùng (ngôn ngữ, giao diện): phải cô lập, khôi phục khi kết thúc ngay cả khi test trượt giữa chừng.
- Máy ở chế độ Dark hay Light: kết quả test không phụ thuộc, trừ ca Appearance, ca này tự đọc trạng thái hệ thống.
- Con trỏ chuột: bộ test không đọc được hình dạng con trỏ; các ca về con trỏ (mũi tên resize trên tay nắm) ghi rõ là không tự động kiểm được và nằm trong danh sách miễn của sổ phủ.
- Hộp mở/lưu tệp của hệ thống (NSOpenPanel/NSSavePanel) chạy trong tiến trình riêng: ca cần chọn tệp dùng đường truyền khác (mở bằng tham số dòng lệnh, hoặc điền đường dẫn qua phím); nếu không được thì ghi miễn kèm lý do.
- Lệnh làm hỏng trạng thái (Refresh với nguồn lỗi, xoá, Close & Apply): chạy trên bản sao và khởi động lại app sạch cho nhóm kế tiếp, để một ca hỏng không kéo theo hàng loạt ca trượt giả.
- Lệnh mở hộp thoại hoặc cửa sổ phụ: ca phải đóng nó trước khi kết thúc; nếu không đóng được thì app được khởi động lại thay vì để ca sau chạy trên trạng thái bẩn.
- Nhiều cửa sổ app (macOS khôi phục cửa sổ cũ sau khi thoát đột ngột): test không bị nhầm cửa sổ.
- Ca trượt thất thường (không lặp lại): bị đánh dấu và loại ra khỏi bộ chạy mặc định cho tới khi ổn định, kèm nguyên nhân, và vẫn được liệt kê trong sổ phủ là "cách ly".
- Một mã lệnh Ribbon bị vô hiệu ở workspace này nhưng bật ở workspace khác (ví dụ khác trạng thái có dữ liệu hay không): sổ phủ ghi điều kiện bật, ca chuẩn bị đúng điều kiện trước khi kiểm.
- Thời gian chạy toàn bộ: bộ chạy đủ rất dài nên có bộ con "khói" chạy nhanh cho vòng lặp phát triển, và bộ đủ dùng trước mỗi lần phát hành.

## Yêu cầu *(bắt buộc)*

### Yêu cầu chức năng

- **FR-001**: Có một lệnh duy nhất chạy toàn bộ bộ test giao diện từ dòng lệnh, in kết quả qua/trượt từng ca và trả mã thoát khác 0 khi có ca trượt.
- **FR-002**: Mọi test tìm phần tử bằng mã định danh ổn định gắn trên giao diện, không bằng toạ độ pixel hay vị trí cửa sổ. Ngoại lệ có lý do ghi trong sổ phủ (ví dụ ô tích trong hàng gộp của Data pane).
- **FR-003**: Mã định danh được thêm vào giao diện chỉ để test và trợ năng, không đổi hành vi, bố cục hay dữ liệu `.pbix`.
- **FR-004**: Bộ test tự mở app, chọn file mẫu (bản sao) và tự đóng app khi xong; không để lại tiến trình hay tệp tạm.
- **FR-005**: Test chạy trên vùng cài đặt cô lập: không đổi ngôn ngữ, giao diện, danh sách gần đây hay bất kỳ cài đặt nào của người dùng.
- **FR-006**: Ca trượt phải kèm ảnh chụp cửa sổ app tại thời điểm trượt và tên phần tử không tìm thấy.
- **FR-007**: Có test tái hiện đúng triệu chứng cho từng lỗi: BUG-01, BUG-02, BUG-03, BUG-04, BUG-05, BUG-06. Với lỗi còn tồn, test phải được chạy và thấy **đỏ** trước khi sửa lỗi.
- **FR-008**: Có test cho các luồng ở Story 4: màn Khởi động, Backstage/Options/Cài đặt, lọc chéo và bỏ lọc, tích trường trong Data pane, Appearance và ngôn ngữ, DAX Query View.
- **FR-009**: Có tài liệu quy trình đo hiệu năng kéo di chuyển và kéo resize, kèm số đo nền cho báo cáo mẫu có biểu đồ combo.
- **FR-010**: Lệnh build và test hiện có (`swift build`, `swift test`, `zsh scripts/build-app.sh`) không đổi kết quả sau khi thêm hạ tầng.
- **FR-011**: Không thêm thư viện hay gói bên ngoài; chỉ dùng framework của Apple đi kèm Xcode.
- **FR-012**: Các lỗi BUG-01, BUG-02, BUG-03 sau khi có test đỏ được sửa trong phase này, và test chuyển xanh.
- **FR-013**: Danh sách các ca của đợt test GUI 2026-11-24 (`build/gui-test/results.tsv`) được đối chiếu: mỗi ca đã qua hoặc đã nằm trong bộ test mới, hoặc ghi rõ lý do chưa chuyển.
- **FR-014**: Có **sổ phủ** (tệp dữ liệu đọc được bằng máy, nằm trong repo) liệt kê mọi nút Ribbon (kèm 5 mã container ở kind riêng), mọi loại visual, mọi tổ hợp phím và phím điều hướng, mọi workspace, mọi connector Get Data và mọi khu vực chức năng; mỗi mục có trạng thái `phủ` (kèm mã ca), `vô hiệu có chủ ý` (kèm tooltip kỳ vọng bằng tiếng Anh), `cách ly` (kèm nguyên nhân), `miễn` (kèm lý do), hoặc `tạm` (mới sinh khung, chỉ hợp lệ trong lúc làm). Khoá một mục là `(loại, mã, ngữ cảnh)`.
- **FR-015**: Có lệnh kiểm sổ phủ so với mã nguồn: trượt khi một nút Ribbon, loại visual hoặc tổ hợp phím trong mã nguồn không có mục trong sổ, hoặc khi một mục "phủ" trỏ tới ca không tồn tại, hoặc khi mục "miễn" không có lý do. Ở chế độ chốt (`--final`) kiểm còn cấm mục "tạm", để chế độ thường không làm đỏ `swift test` trong lúc đang làm.
- **FR-016**: Có ca quét cho **mọi** nút Ribbon (117; 5 mã container không phải nút và được kiểm gián tiếp qua các nút con) ở mọi workspace và tab nơi nó xuất hiện: bấm nút bật và kiểm hiệu ứng ghi trong sổ; nút vô hiệu kiểm tooltip.
- **FR-017**: Có ca cho **mọi** tổ hợp phím trong sổ (kể cả trường hợp ngữ cảnh không hợp lệ) và cho phím mũi tên nhích visual.
- **FR-018**: Có ca cho **mọi** loại visual trong 40 loại: thêm, gán trường, vẽ, đổi loại, xoá và hoàn tác.
- **FR-019**: Có ca cho các khu vực ở Story 8; mỗi khu vực ít nhất một ca đường chính (đúng) và, khi có, một ca đường lỗi.
- **FR-020**: Mỗi ca làm hỏng trạng thái chạy trên bản sao và hoàn trả hoặc khởi động lại app sạch trước ca kế tiếp; một ca trượt không kéo theo ca khác trượt giả.
- **FR-021**: Có ba tầng chạy: **bộ khói** (nhanh, cho vòng lặp phát triển: nền, lỗi đã biết, vài luồng chính), **bộ đủ** (mọi ca trong sổ phủ trừ ca cách ly và tầng kiểm toàn bộ) và **tầng kiểm toàn bộ** (quét mọi nút Ribbon, mọi loại visual, nút vô hiệu có chủ ý; chạy khi đổi Ribbon hoặc visual; người dùng chốt 2026-11-26).
- **FR-022**: Báo cáo cuối mỗi lần chạy đủ in tóm tắt sổ phủ: số mục phủ/vô hiệu/cách ly/miễn, và danh sách mục chưa có ca.

### Thực thể chính

- **Ca test giao diện**: một kịch bản bấm thật gồm bước, phần tử cần tìm và kết quả mong đợi, có mã ca (ví dụ UI-xxx) để đối chiếu với lỗi hoặc yêu cầu.
- **Báo cáo mẫu**: bản sao của file `.pbix` dùng chung cho các ca, dựng lại sạch mỗi lần chạy.
- **Mã định danh phần tử**: nhãn ổn định gắn lên nút, hộp, bảng trong giao diện để test tìm đúng thứ cần bấm.
- **Mục sổ phủ**: một chức năng, lệnh hoặc phím của app, với loại, mã, trạng thái phủ và ca hoặc lý do kèm theo.
- **Số đo nền hiệu năng**: bộ số (thời gian mỗi khung hình) ghi lại một lần cho mỗi kịch bản, làm mốc so sánh.

## Tiêu chí thành công *(bắt buộc)*

### Kết quả đo được

- **SC-001**: Chạy một lệnh duy nhất ở máy sạch, bộ test giao diện hoàn tất và báo kết quả mà không cần người can thiệp.
- **SC-002**: Chạy lặp 5 lần liên tiếp cho cùng kết quả qua/trượt ở mọi ca trong bộ chạy mặc định (không ca nào lúc qua lúc trượt).
- **SC-003**: 6/6 lỗi đã biết (BUG-01 đến BUG-06) có test tái hiện; BUG-01, 02, 03 được ghi nhận đã thấy đỏ trước khi sửa, và cả 6 xanh sau cùng.
- **SC-004**: Mọi luồng ở Story 4 có ít nhất một ca qua.
- **SC-005**: Sau khi thêm hạ tầng, bộ kiểm thử đơn vị hiện có (≥ 2553 test như trước) vẫn qua toàn bộ, và gói ứng dụng phát hành vẫn dựng được và vượt kiểm tra chữ ký.
- **SC-006**: Có số đo hiệu năng nền cho cả hai kịch bản (kéo di chuyển và kéo resize) trên báo cáo mẫu; đo lại cho kết quả cùng bậc độ lớn (không lệch quá gấp đôi) khi không đổi gì.
- **SC-007**: Không có cài đặt nào của người dùng bị đổi sau một lần chạy bộ test (so cài đặt trước và sau).
- **SC-008**: Một ca trượt cho thấy trong báo cáo ảnh chụp và tên phần tử, đủ để người đọc biết chỗ hỏng mà không cần chạy lại.
- **SC-009**: **100% mục trong sổ phủ** có trạng thái hợp lệ: không còn mục `tạm` hay trống; lệnh kiểm sổ phủ ở chế độ chốt đạt; số mục `miễn` không quá 10% tổng số mục (không tính container), mỗi mục có lý do.
- **SC-010**: **117/117** nút Ribbon (cộng 5 mã container được kiểm gián tiếp), **40/40** loại visual, **5/5** workspace và **mọi tổ hợp phím** trong mã nguồn có ca (hoặc nằm trong danh sách vô hiệu/miễn/cách ly có lý do); số lệnh Ribbon bị phát hiện là "bấm mà không phản hồi" được báo cáo thành lỗi, không giấu.
- **SC-011**: Bộ khói chạy hết trong dưới 5 phút; bộ đủ chạy hết trong dưới 45 phút trên máy phát triển. Bộ đủ không gồm tầng kiểm toàn bộ (quét Ribbon, quét đủ visual, nút vô hiệu, ~75 phút), tầng này chạy riêng khi đổi Ribbon hoặc visual (người dùng chốt 2026-11-26).
- **SC-012**: Thêm một lệnh Ribbon, loại visual hay phím tắt mới mà không cập nhật sổ phủ làm lệnh kiểm sổ phủ trượt (đã thử bằng một mã giả).

## Giả định

- Xcode 26.3 đã cài và đang là bộ công cụ hiện hành trên máy (`xcodebuild -version` chạy được). Bước này đã xong ngày 2026-11-24.
- Bộ test được chạy lúc người dùng không dùng chuột/bàn phím, vì test bấm thật trên màn hình; cách tách riêng (ví dụ cửa sổ riêng, máy ảo) nằm ngoài phạm vi.
- **"Tất cả chức năng và phím bấm"** nghĩa là: mọi mục trong sổ phủ (Ribbon, phím, visual, workspace, connector, khu vực ở Story 8) có ca test hoặc lý do miễn; không nghĩa là mọi tổ hợp giá trị đầu vào của mỗi chức năng. Độ sâu của từng ca là đường chính cộng đường lỗi quan trọng; kiểm số liệu sâu vẫn thuộc golden và unit test.
- Chức năng bị vô hiệu có chủ ý (Windows, cloud, AI, Copilot…) được tính là phủ khi ca kiểm nút ở trạng thái vô hiệu kèm tooltip đúng.
- Việc **miễn** chỉ áp dụng cho thứ công cụ không điều khiển được (hình dạng con trỏ, hộp chọn tệp hệ thống nếu không có đường vòng, xem trước Quick Look, cần máy chủ ngoài hoặc VM Windows); mỗi mục có lý do và cách kiểm tay; không quá 10% (SC-009).
- Sửa BUG-01, BUG-02, BUG-03 nằm trong phạm vi phase này (FR-012). Các lỗi mới lộ ra khi quét (ví dụ nút không phản hồi, ô tích Data pane) được **ghi lại thành lỗi** và báo người dùng, **không tự sửa** ngoài phạm vi; ca đó ở trạng thái "đỏ-chờ-sửa" hoặc "cách ly" kèm tham chiếu lỗi cho tới khi người dùng quyết định.
- Con trỏ chuột không đọc được bằng công cụ test; ca về con trỏ vẫn do người dùng nhìn tay (UX-01).
- Mã định danh được đặt bằng tiếng Anh không dấu, ổn định giữa hai ngôn ngữ giao diện, để test không phụ thuộc chuỗi hiển thị.
- Báo cáo mẫu là Nhom6 (bản sao, chỉ đọc bản gốc ở `~/Downloads/bipro-golden/`), vì đã có golden và đủ biểu đồ (gồm combo). Ca cần tài liệu trống dùng Blank report. Các tệp nguồn dữ liệu mẫu (CSV, Excel, JSON, SQLite, Parquet) dùng bản sao từ `build/f-out/samples/`; thiếu thì ca bị bỏ qua có thông báo. PostgreSQL chỉ chạy khi có máy chủ cục bộ.
- Cách bọc dự án để Xcode chạy được UI test (cấu trúc project, scheme), cách sinh ca quét từ danh mục, và cách kiểm sổ phủ là quyết định của bước plan, không nêu ở spec này; ràng buộc duy nhất là FR-010, FR-011 và FR-015.
- Phạm vi mở rộng làm Phase I lớn hơn nhiều; việc giao theo đợt, mỗi đợt kết thúc bằng build và test liên quan qua, và người dùng duyệt `tasks.md` trước khi bắt đầu.
