# Research: `.pbip` giữ trọn TMDL của Desktop, theo dõi mô hình dùng chung

Ngày 2026-12-08. Đầu vào: [spec.md](spec.md), QUAN-SAT §2 và §3b, mã hiện có của 0.5.1.

## Hiện trạng (đo trên mã 0.5.1)

- `DocumentState.mergedTMDL(project:baseline:generated:protected:)` gộp **theo tệp**. Tệp mà bản BI Pro dựng (`generated`) khác mốc (`baseline`, dựng lúc mở hoặc lần lưu trước) thì bị thay cả tệp bằng `generated`.
- `generated` lấy từ `Workspace(data:)` của chính các byte `.pbix` vừa lưu (`projectForWriting`). Vì vậy nó khớp mô hình trong `cache.abf` cùng lần lưu.
- `MetadataWriter` cấp `LineageTag` GUID mới khi thêm measure (`MetadataWriter.swift:110`), nên `generated` có `lineageTag` cho measure mới. Cột và bảng mới thì chưa kiểm (xem R2).
- `TMDLWriter` dựng tệp theo cây: `table` → `lineageTag` → measure → column → hierarchy → partition, xuống dòng LF, mỗi khối cách một dòng trống. Thứ tự này giống Desktop ở golden.
- `PBIPFileWatcher` theo dõi FSEvents trên một thư mục gốc. `PBIPFingerprint.take(root:scope:)` băm tệp trong thư mục gốc theo phạm vi tương đối. Mô hình ngoài gốc (`externalModelReference`, đợt 022) nằm ngoài cả hai.

## R1. Gộp ba chiều theo cây mục TMDL

**Quyết định:** thêm `TMDLTextMerge` (PBIXKit) để gộp ba chiều:
- O: chữ của dự án;
- B: bản BI Pro dựng ở mốc;
- N: bản BI Pro dựng bây giờ.

Thay đổi từ B sang N được áp lên O. Mọi phần O có mà B không có thì giữ nguyên.

Cây mục được tách theo thụt lề, dùng chung cho mọi loại tệp TMDL:
- Mỗi dòng không trống ở cấp `d` mở một **mục**. Khoá của mục là phần chữ trước `:` hoặc `=` đầu tiên, đã bỏ khoảng trắng. Ví dụ `measure 'Total Sales'`, `lineageTag`, `annotation PBI_QueryOrder`, `isHidden`, `source`, `variation Variation`, `ref table Financials`.
- Dòng sâu hơn `d + 1` đứng ngay sau dòng mở (trước mục con đầu tiên) là **phần nối của đầu mục**, ví dụ biểu thức nhiều dòng của measure hay của `source =`.
- Dòng ở cấp `d + 1` là **mục con**.
- Dòng `///` và dòng trống đứng trước một mục thuộc về mục đó (phần dẫn).

Luật gộp một danh sách mục con (O, B, N cùng cha):
1. Mục có ở B và N, B == N từng chữ (cả cây con): lấy nguyên mục của O.
2. Mục có ở B và N nhưng khác nhau:
   - Đầu mục (dòng mở + phần nối): lấy của O nếu B == N, ngược lại lấy của N.
   - Mục con: gộp đệ quy.
3. Mục có ở N, không có ở B (mới): chèn chữ của N ngay sau mục O tương ứng với mục đứng trước nó trong N. Không có mục đứng trước thì chèn ngay sau đầu mục cha.
4. Mục có ở B, không có ở N (đã xoá): bỏ khỏi O, kèm phần dẫn.
5. Mục chỉ có ở O (`lineageTag` khi B không mang, `variation`, annotation, `ref`…): giữ nguyên chỗ.
6. Mục có ở B mà O không có, hoặc khoá trùng trong cùng cha: **không định vị được**. Ném lỗi để quay về ghi cả tệp (FR-005).

**Đổi tên:** khoá của B và N khác nhau nhưng cùng giá trị mục con `lineageTag` thì coi là một mục (sửa tại chỗ, giữ mục của O). Tệp bảng cũng ghép theo `lineageTag` của bảng: `tables/Cũ.tmdl` ở B/O và `tables/Mới.tmdl` ở N gộp thành `tables/Mới.tmdl`, tệp cũ bị xoá.

**Lý do:**
- `TMDLWriter` và Desktop cùng dựng một cây mục, cùng tên khoá. Ngoài các mục BI Pro không mang, bản BI Pro dựng trùng chữ Desktop (`Financials.tmdl` chỉ khác `variation` và dòng trống cuối tệp). Vì vậy B khớp O ở mọi mục B có.
- Gộp theo mục bảo đảm chỉ dòng của đối tượng bị sửa đổi (SC-001), và không cần biết từng loại thuộc tính.

**Phương án đã bỏ:**
- *diff3 theo dòng:* dễ đặt khối mới sai chỗ khi O có thêm dòng (`variation`), và không hiểu đổi tên.
- *Cho mô hình mang hết thuộc tính Desktop rồi dựng lại cả tệp:* phải mô hình hoá mọi thuộc tính TMDL (annotation, `dataAccessOptions`, `variation`, `ref`…), mất chú thích và thứ tự do người dùng viết tay, và vẫn đổi CRLF.

## R2. `lineageTag` cho đối tượng mới

**Quyết định:**
- Đối tượng mới lấy `lineageTag` từ N. N đọc từ metadata vừa lưu, nên khớp cache.
- Measure đã có sẵn `lineageTag` (`MetadataWriter`). Phải kiểm bằng test các loại còn lại (cột tính toán, bảng, phân cấp, cấp phân cấp). Loại nào thiếu thì cấp GUID chữ thường khi ghi metadata, như measure.
- Quan hệ không có `lineageTag` trong TMDL Desktop.

**Đã quan sát (T001, QUAN-SAT §5):**
- Measure mới nằm ngay sau measure cuối, khớp luật chèn ở R1.
- Desktop không tự cấp `lineageTag` cho đối tượng thiếu nó, và mở tệp đó bình thường. Vì vậy thiếu `lineageTag` không làm hỏng tệp.
- BI Pro vẫn cấp `lineageTag` khi ghi metadata, như measure tạo bằng giao diện Desktop.

**Phương án đã bỏ:** chèn `lineageTag` lúc gộp chữ. Cách này làm TMDL lệch metadata trong cache.

## R3. Kiểm lại sau khi gộp

**Quyết định:** sau khi gộp một tệp, so ngữ nghĩa bằng `TMDLParser.edits(old: N, new: merged, lenient: true)`.
- Kết quả phải không có thao tác nào, và không có issue nào ngoài loại `unrepresented` (đợt 022).
- Trái lại thì quay về N cho tệp đó và đưa tệp vào danh sách "ghi lại cả tệp" (FR-005).

**Lý do:** chặn mọi trường hợp gộp sai làm mô hình lệch cache (FR-006). Desktop bỏ dữ liệu bảng lệch (QUAN-SAT §3b).

## R4. Kiểu xuống dòng và cuối tệp

**Quyết định:**
- Xuống dòng: dòng chèn mới dùng kiểu của O (CRLF nếu O có `\r\n`, ngược lại LF).
- Khoảng cách: giữa các mục cùng cấp có một dòng trống, như Desktop.
- Cuối tệp: giữ y như O (có hay không có dòng trống cuối).
- Tệp mới hoàn toàn (bảng mới): dùng CRLF nếu đa số tệp `.tmdl` của dự án dùng CRLF.

## R5. Tệp được giữ (`protectedTMDL`, đợt 022)

**Quyết định:**
- Tệp có phần BI Pro chưa áp dụng được lúc mở cũng đi qua gộp ba chiều. B lúc đó là bản BI Pro dựng (không chứa phần chưa áp dụng), O là chữ dự án.
- Gộp lỗi thì **giữ nguyên chữ O** (không ghi N như tệp thường) và báo trong danh sách. Ghi N sẽ làm mất phần chưa áp dụng.

## R6. Báo tệp bị ghi lại cả tệp

**Quyết định:**
- Sau ⌘S, nếu có tệp quay về ghi cả tệp, hiện hộp `bipro.pbip.rewrittenFiles` (song ngữ, nút Đóng) liệt kê tên tệp, kèm lý do ngắn.
- Không chặn lưu: bản 0.5.1 vẫn lưu được, chỉ thêm thông báo.

## R7. Theo dõi mô hình ngoài thư mục

**Quyết định:**
- `PBIPFileWatcher` nhận nhiều thư mục (luồng FSEvents nhận mảng đường dẫn). Khi có `externalModelReference`, theo dõi thêm thư mục mô hình đó.
- `PBIPFingerprint.take` nhận danh sách `(gốc, phạm vi, nhãn)`, và gắn nhãn vào khoá của mục mô hình ngoài để không trùng khoá với tệp trong dự án.
- Phạm vi của mô hình ngoài: `definition/`, `definition.pbism` (FR-010). Tệp bắt đầu bằng `.` (`.platform`, `.pbi/`) bị bỏ như hiện nay (`isTracked`).
- Áp dụng thay đổi ngoài nạp lại cả dự án (`applyExternalPBIPChanges`). ⌘S dùng `checkPBIPFolder()`, nên tự phủ cả mô hình ngoài.

## R8. Quan sát trên VM trước khi code (T001, xong 2026-12-08, QUAN-SAT §5)

1. Desktop mở dự án có `definition.pbir` trỏ `byPath` ra ngoài thư mục gốc, ví dụ `../../Shared/Shared.SemanticModel`:
   - có mở được không;
   - tiêu đề cửa sổ;
   - lưu thì ghi vào đâu.
2. Sửa một `.tmdl` của mô hình ngoài từ bên ngoài khi Desktop đang mở: Desktop có hiện banner không.
3. Thêm measure trong Desktop rồi lưu: khối mới nằm ở đâu, có `lineageTag` không (R2).
4. Đổi `formatString` một measure trong Desktop: Desktop có ghi lại cả tệp không (để biết diff tối thiểu của Desktop).

Kết quả ghi QUAN-SAT §5. Điểm nào khác giả định thì sửa spec/plan trước khi code.

**Kết quả:**
1. Desktop mở được, ghi về thư mục ngoài, giữ `byPath`.
2. Có banner.
3. Measure mới nằm sau measure cuối, không tự cấp `lineageTag`.
4. Desktop đổi đúng một dòng.

Thêm một điểm ngoài dự kiến: Ctrl+S khi banner đang hiện thì Desktop ghi đè lặng lẽ (xem quyết định về FR-009).
