# Đối chiếu Desktop đợt 1 ở cổng ghép (phần chạy bằng dòng lệnh)

Ngày 2026-11-28, Power BI Desktop 2.160.1151.0, máy ảo Windows 11. Mã BI Pro: `main` tại `61f979f`. Không bấm giao diện Desktop: mở tệp bằng `prlctl exec … explorer.exe`, đọc và làm mới bằng [dot1.ps1](dot1.ps1) qua cổng phân tích cục bộ. Thư mục tạm trên máy ảo đã xoá sau buổi.

Tệp thử do BI Pro tạo bằng đúng lệnh của Query Editor, Close & Apply rồi lưu: [DesktopCasesTests.swift](DesktopCasesTests.swift) (chạy khi chép vào `Tests/BIProTests/` và đặt `BIPRO_DESKTOP_OUT`). Mã M BI Pro đã ghi: [cau-truy-van-bi-pro.md](cau-truy-van-bi-pro.md).

## Kết quả

| Kiểm | Kết quả |
|---|---|
| Mở tệp 19 bảng | **Không mở được**: `M Engine error: 'Microsoft.Data.Mashup.Preview; Invalid identifier.'`, mô hình rỗng ([ảnh](desktop-khong-mo-duoc.png)) |
| Nguyên nhân | Một truy vấn `F_ChamCuoi`: lọc cột tên `a.` sinh `[a.]`. Desktop đòi `[#"a."]`. Một truy vấn sai làm hỏng cả tệp |
| Tệp tối giản; tệp 18 bảng (bỏ `F_ChamCuoi`) | Mở được sau khoảng 24 giây |
| Làm mới từng bảng trong Desktop | 18/18 thành công; số dòng khớp BI Pro ở cả 18 bảng |
| Dữ liệu BI Pro lưu so với Desktop tự tính ([compare.py](compare.py)) | Khớp, trừ hai khác biệt dưới đây |
| Ô lỗi (`Loi_O`) | Khớp: Desktop cũng nạp bảng đủ 3 dòng, ô lỗi để trống (xác nhận A-F1) |

Hai khác biệt:

1. **Time có giây lẻ** (`13:00:00.125`): Desktop đọc cả giá trị BI Pro lưu lẫn giá trị tự tính là `46800126,6667 ms`, tức engine lưu theo bước 1/300 giây. Không phải lỗi BI Pro.
2. **DateTimeZone**: BI Pro khai cột kiểu chữ và lưu `2025-01-02T03:04:05+07:00`; sau khi làm mới, Desktop ghi `1/2/2025 3:04:05 AM +07:00`. Đã xếp vào K4-A04.

## Luật tên trường của Desktop

117 ca ở [ten-cot.tsv](ten-cot.tsv). `[tên]` (không `#"…"`) **được** với chữ của mọi hệ chữ, chữ số (kể cả đứng đầu: `[2024]`, `[1.5]`, `[1a]`), `_`, từ khoá, nhiều khoảng trắng liền, dấu chấm nằm giữa (`a.b`, `a . b`, `a. b`). **Bị từ chối** với: dấu chấm đầu hoặc cuối, hai dấu chấm liền, mọi dấu câu khác, khoảng trắng không ngắt, tab. Khoảng trắng đầu hoặc cuối bị bỏ nên trỏ sang trường khác. `[#"…"]` được ở mọi ca.

So với BI Pro:

| ID | Chỗ viết tên | Lỗi | Có từ |
|---|---|---|---|
| D-1 | `fieldSelector` (Filter Rows, bỏ chọn giá trị, Remove Empty, Drill Down, lọc theo giá trị) | Tên có dấu chấm đầu, cuối hoặc liền nhau viết trần: tệp không mở được trên Desktop | A-F4 (luật của lead); lọc theo giá trị có từ trước |
| D-2 | `GroupAggregate.m` (Group By ▸ Sum, Min…), Add Column ▸ Extract | Viết trần mọi tên: tên có dấu câu (`Amount (USD)`, `Order-Id`) làm BI Pro báo lỗi, lệnh không dùng được; tên `a.` thì BI Pro nhận nhưng Desktop không mở được tệp ([BareFieldProbeTests.swift](BareFieldProbeTests.swift)) | `1345741` (16/11), `4858ff1` (21/11) |
| D-3 | Hộp Custom Column ▸ chèn cột (đọc mã, chưa tái hiện) | Chèn `[tên]` trần | Có từ trước |

## Probe M của vai A

[probe-a.tsv](probe-a.tsv): 15/16 đúng. Sai: `#binary({256})` Desktop không báo lỗi, `Binary.ToList` trả nguyên `256, 257, -1, 511`; BI Pro báo lỗi. Hiếm gặp.

## Lượt 2: sau khi sửa D-1 đến D-3 (cùng ngày, mã tại `8f19738`)

Một luật chung `StepFactory.fieldSelector` cho Filter, Group By, Extract và hộp Custom Column: `[tên]` chỉ khi tên gồm chữ, chữ số, `_`, khoảng trắng ở giữa và dấu chấm nằm giữa hai phần tên, và bộ đọc M của BI Pro đọc ra đúng tên đó; còn lại `[#"…"]`. Test: `FieldSelectorDesktopTests`.

| Tệp (do [DesktopCasesTests.swift](DesktopCasesTests.swift) tạo) | Mở | Làm mới trong Desktop | Dữ liệu |
|---|---|---|---|
| 23 truy vấn, gồm lại `F_ChamCuoi` và 4 ca mới `G_NhomDau`, `E_ChuDau`, `E_NgayDau`, `C_CotTuyY` | Được | 23/23 | Khớp cả 23 trước và sau làm mới, trừ hai khác biệt đã biết (Time giây lẻ, DateTimeZone) |
| Tham số nối tiếp, sửa trong Query Editor rồi Apply | Được | Được | Khớp (ID 3, 4) |
| CSV, sửa bước trong Query Editor rồi Apply | Được, hiện dữ liệu đã lưu (ID 3) | Lỗi `DataFormat.Error: The supplied file path must be a valid absolute path` vì nguồn là đường dẫn máy Mac; dữ liệu cũ được giữ | Khớp |

## Chưa đối chiếu (cần bấm giao diện Desktop)

Tiêu đề menu và toán tử lọc của Time, Duration, DateTimeZone, định dạng nhập; thứ tự xếp danh sách giá trị chữ; gõ công thức rồi bấm ra ngoài; kéo tiêu đề cột có chọn cột không; giá trị điền sẵn của Replace Values từ ô lỗi; hộp Insert Step khi lọc qua ô Search ở bước giữa; các hộp Navigation Step còn lại; phần còn lại của [CHECKLIST.md](../../CHECKLIST.md).

## Lượt 3: các dạng M của V-1…V-15 (2026-11-29)

[DesktopCasesVTests.swift](DesktopCasesVTests.swift) tạo 16 truy vấn bằng lệnh của Query Editor (lọc gộp, `each true`, sớm nhất/muộn nhất, lọc ngày tương đối trên `date`, `datetime`, `datetimezone`, Replace Values khác kiểu, Sum, Product), Close & Apply rồi lưu. Desktop 2.160.1151.0 chạy cùng ngày.

| Kiểm | Kết quả |
|---|---|
| Mở PBIX | Được, 16/16 bảng đọc được |
| Dữ liệu BI Pro lưu so với Desktop đọc | Khớp 16/16 |
| Làm mới trong Desktop | 16/16 thành công |
| Sau làm mới | Khớp 16/16 khi bỏ cột `datetimezone` (khác biệt đã biết ở lượt 1, K4-A04) |
