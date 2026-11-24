# Mô hình dữ liệu: Phase I — Hạ tầng UI test

Không có dữ liệu `.pbix` mới. Các thực thể dưới đây là tài liệu hoặc tệp của hạ tầng test.

## Ca test giao diện (`UITestCase`)

| Trường | Ý nghĩa | Quy tắc |
|---|---|---|
| `id` | Mã ca, dạng `UI-<khu-vực>-<NNN>` (ví dụ `UI-REG-005`) | Duy nhất; ghi trong tên hàm test và trong `results` |
| `khu-vực` | `BOOT`, `SHELL`, `CANVAS`, `DATA`, `SETTINGS`, `DAX`, `RIB` (quét Ribbon), `KEY` (phím tắt), `VIS` (loại visual), `MODEL`, `TABLE`, `TMDL`, `GETDATA`, `PQ`, `FMT`, `FILTER`, `BOOKMARK`, `EXPORT`, `FILE`, `REG`, `PERF` | Khớp thư mục `Flows/`, `Sweeps/`, `Areas/`, `Regression/`, `Performance/` |
| `nguồn` | Lỗi hoặc yêu cầu sinh ra ca (`BUG-05`, `FR-008`…) | Ca trong `Regression/` bắt buộc có |
| `trạng thái mong đợi` | `xanh` hoặc `đỏ-chờ-sửa` | `đỏ-chờ-sửa` chỉ tồn tại giữa lúc viết test và lúc sửa lỗi |
| `ổn định` | `mặc định` hoặc `cách ly` | Ca không ổn định bị đưa sang `cách ly` kèm nguyên nhân (không chạy mặc định) |

## Mục sổ phủ (`CoverageItem`)

Đủ cột và quy tắc ở [`contracts/coverage-ledger.md`](contracts/coverage-ledger.md). Tóm tắt: `kind` (`ribbon`, `container`, `visual`, `shortcut`, `workspace`, `connector`, `area`, `dialog`), `id`, `context`, `status` (`pending`, `covered`, `disabled-by-design`, `quarantined`, `exempt`), `source` (`code`/`manual`), `test`, `expect`, `reason`; khoá là `(kind, id, context)`. Một mục `covered` luôn có ca; một mục `exempt` luôn có lý do và nằm dưới trần 10% tổng số mục.

## Fixture báo cáo mẫu (`Fixture`)

- Nguồn: `~/Downloads/bipro-golden/Nhom6_work.pbix` (**chỉ đọc**); thiếu thì ca phụ thuộc bị bỏ qua có thông báo.
- Bản dùng: bản sao tại `NSTemporaryDirectory()/bipro-uitest/<runID>/Nhom6_work.pbix` (runner là sandbox, chỉ ghi được vào đó; xem `research.md` R13), dựng mới mỗi lần chạy, xoá khi xong (hoặc giữ nếu có ca trượt).
- Trang dùng cho ca canvas/lọc chéo: `D3 · Chăm sóc KH` (đã quan sát: KPI 5,369 / 23,419, treemap, biểu đồ combo).

## Lần chạy (`TestRun`)

| Trường | Ý nghĩa |
|---|---|
| `runID` | Chuỗi thời gian + ngẫu nhiên ngắn |
| `suite` | Tên `UserDefaults` cô lập, `bipro.uitest.<runID>`; xoá khi xong |
| `thư mục làm việc` | `NSTemporaryDirectory()/bipro-uitest/<runID>/` (fixture, ảnh chụp, do test tạo); `build/ui-test/` do script giữ `xcresult`, log và ảnh trượt đã gom |
| `băm cài đặt thật` | SHA của `local.bipro.app.plist` trước/sau; khác nhau → lỗi (SC-007) |
| `kết quả` | Qua/trượt/bỏ qua từng ca, kèm đường dẫn ảnh cho ca trượt (SC-008) |

## Mã định danh phần tử (`IdentifierEntry`)

Danh mục đầy đủ ở [`contracts/accessibility-identifiers.md`](contracts/accessibility-identifiers.md). Mỗi mục: `mã`, `khu vực`, `loại phần tử` (button, checkbox, radio, tab, window…), `ổn định giữa vi/en` (luôn có), `màn hình`.

## Số đo nền hiệu năng (`PerfBaseline`)

| Trường | Ý nghĩa |
|---|---|
| `kịch bản` | `drag-move`, `drag-resize` |
| `điều kiện` | File mẫu, trang, cỡ cửa sổ, loại visual (combo), bản app, máy |
| `số đo` | Trung bình và lần chậm nhất (ms) của khoảng tín hiệu `UITestPerf` |
| `dung sai` | Đo lại không lệch quá gấp đôi (SC-006) |

Lưu ở `docs/ui-test/PERFORMANCE.md` (tài liệu, commit được); bản thô `xcresult` nằm ở `build/ui-test/`.

## Chuyển trạng thái của một lỗi được khoá

`phát hiện` → `có test đỏ` → `sửa` → `test xanh` → `chống tái phát (chạy mặc định)`.
Với lỗi đã sửa trước phase (BUG-04/05/06): `có test` → `đỏ trên bản cũ (94fb75b)` → `xanh trên bản hiện tại`.
