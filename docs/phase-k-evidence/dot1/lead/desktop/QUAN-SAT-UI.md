# Đối chiếu Desktop đợt 1, phần bấm giao diện

Ngày 2026-11-29, Power BI Desktop trên máy ảo Windows 11 (bản 2.160.1151.0 theo lượt 2026-11-28, lượt này không đọc lại). Mã BI Pro: `main` tại `39ebfd1`. Bấm chuột Mac thật vào cửa sổ máy ảo, khoảng 15 phút. Mở một PBIX thử rồi thay truy vấn `Orders` bằng [ui/probe-ui.m](ui/probe-ui.m); đóng Desktop không lưu, thư mục tạm đã xoá.

Phía BI Pro: đọc mã, và một test tạm chạy cùng truy vấn (thứ tự danh sách chữ, chữ ô thời lượng, lọc cột có ô lỗi, chữ `1:05 PM`). Không bấm app BI Pro trong lượt này.

## Kết luận: chưa khớp

## Khác Desktop

| ID | Desktop | BI Pro | Ảnh |
|---|---|---|---|
| V-1 | Đang đứng ở bước lọc, lọc thêm từ danh sách giá trị thì **sửa chính bước đó** (`each ([S] <> "Beta" and [S] <> "Zed")`; với bước `each true` thì thay điều kiện). Mở lại danh sách vẫn thấy giá trị đã bỏ, Clear Filter bật | Thêm bước mới. Danh sách chỉ có giá trị còn lại | [gộp](ui/gop-dieu-kien-vao-buoc-loc.png), [mở lại](ui/mo-lai-bo-loc-tren-buoc-loc.png), [bước `each true`](ui/loc-tren-buoc-loc-gop-vao-buoc.png) |
| V-2 | Lọc từ danh sách giá trị ở bước giữa (qua Search hoặc chỉ bỏ tích) chèn `Filtered Rows` **không hỏi** | Hỏi Insert Step | [Search](ui/loc-o-search-chen-khong-hoi.png), [bỏ tích](ui/bo-tich-buoc-giua-khong-hoi.png) |
| V-3 | Công thức sai cú pháp rồi bấm ra ngoài: **ghi vào bước**, bước có dấu đỏ, preview báo `Expression.SyntaxError`. Đổi bước rồi quay lại chữ còn nguyên | Từ chối, đổi bước thì mất chữ | [sai](ui/cong-thuc-sai-cu-phap.png) |
| V-4 | Thời lượng dưới một ngày hiện `0.01:00:00` | Hiện `01:00:00` | [lưới](ui/luoi-kieu.png) |
| V-5 | Thứ tự danh sách chữ: `(blank)`, ` lead`, `10`, `9`, `Alpha`, `alpha`, `beta`, `Beta`, `Zed`, `_x`, `Ánh` (khớp so mã ký tự không phân biệt hoa thường, bằng nhau thì theo thứ tự gặp; luật này `[SUY ĐOÁN]` từ một mẫu) | `(blank)`, ` lead`, `_x`, `10`, `9`, `Alpha`, `alpha`, `Ánh`, `Beta`, `beta`, `Zed` | [danh sách](ui/loc-chu-thu-tu.png) |
| V-6 | Cột Time: Equals, Does Not Equal, Greater Than, Greater Than Or Equal To, Less Than, Less Than Or Equal To, Between, Is Earliest, Is Latest, Is Not Earliest, Is Not Latest. Hộp Filter Rows ghi `is greater than`, `is less than` | Before, Before Or Equal To, After, After Or Equal To; hộp ghi `is after`, `is before`; không có Earliest/Latest | [menu](ui/menu-loc-time.png), [toán tử](ui/filter-rows-time-toan-tu.png) |
| V-7 | Cột DateTimeZone: menu `Date/Time/Timezone Filters`, có thêm In the Next, In the Previous, Earliest/Latest, Year…Second, Custom Filter | Menu `Date Filters`, 7 mục | [menu](ui/menu-loc-datetimezone.png) |
| V-8 | Chọn hai cột khác kiểu (Time và Text): có Replace Values, hộp kiểu Any, M `Table.ReplaceValue(prev,"alpha","beta",Replacer.ReplaceValue,{"T", "S"})` | Mục bị tắt | [menu](ui/menu-hai-cot-khac-kieu.png), [M](ui/replace-values-hai-kieu-m.png) |
| V-9 | Cột Binary: menu tiêu đề không có Replace Values (có Replace Errors); menu ô chỉ có Copy, Drill Down, Add as New Query. Nút Ribbon vẫn mở hộp Replace Values kiểu Any | Menu ô có Filters và Replace Values; menu tiêu đề có Replace Values | [ô](ui/menu-o-binary.png), [tiêu đề](ui/menu-cot-binary.png), [Ribbon](ui/replace-values-binary-ribbon.png) |
| V-10 | Hộp Replace Values nhận `1:05 PM` | Chỉ nhận giờ dạng 24 giờ | [hộp](ui/replace-values-time.png), [kết quả](ui/replace-values-time-ket-qua.png) |
| V-11 | Insert Step: `…may affect subsequent steps, which could cause your query to break.`; với Replace Values thì hỏi **trước** khi mở hộp | `…may affect subsequent steps and break the query.`; hỏi sau khi bấm OK trong hộp | [hộp](ui/insert-step.png) |
| V-12 | Đang sửa công thức thì các nút Ribbon mờ | Nút vẫn bấm được: ghi chữ rồi chạy lệnh | [đang sửa](ui/cong-thuc-dang-sua.png) |

Khác nhỏ về cách hiện: lưới Desktop ghi giờ theo vùng (`1:00:00 PM`), giá trị lẻ giây trong danh sách và hộp là `14:30:15.5000000`; BI Pro ghi `13:00:00` và `14:30:15.5`.

Khác có chủ ý, đã chốt ở [K1R-B01](../../QUAN-SAT.md): Advanced Editor của Desktop cho bấm Done khi mã sai và biến cả truy vấn thành một bước lỗi ([sau Done](ui/advanced-editor-ma-sai-sau-done.png)); BI Pro chặn.

## Khớp

| Việc | Ghi chú |
|---|---|
| Lọc Time | `Table.SelectRows(Sorted, each [T] = #time(14, 30, 15.5))`; cột có ô lỗi thì cả bước báo lỗi ở cả hai ([ảnh](ui/filter-time-loi-o.png)) |
| Replace Values trên Time (G-5) | `Table.ReplaceValue(Sorted,#time(14, 30, 15.5),#time(13, 5, 0),Replacer.ReplaceValue,{"T"})` |
| Replace Values từ ô lỗi | Hộp để trống ([ảnh](ui/replace-values-o-loi.png)); xác nhận mục `[SUY ĐOÁN]` của BI Pro |
| Menu lọc Duration | Bảy mục như BI Pro ([ảnh](ui/menu-loc-duration.png)) |
| Gõ công thức đúng rồi bấm ra ngoài | Ghi vào bước ([ảnh](ui/cong-thuc-bam-ra-ngoai-da-ghi.png)) |
| Kéo tiêu đề cột | Chọn cột được kéo; `Table.ReorderColumns(Kept,{"ID", "S", "T", "D", "Z", "B"})` ([ảnh](ui/keo-tieu-de-cot-ket-qua.png)) |
| Drill Down cột ở bước giữa | Hộp Navigation Step đúng chữ; Cancel không đổi gì ([ảnh](ui/navigation-step-cot.png)) |

## Chưa đối chiếu

Go to Column khi không có kết quả và khi cột khuất; fit cột chữ dài; kéo nhiều cột; Undo/Redo trong ô nhập; Drill Down ô null/lỗi và tên truy vấn mới trùng; M của lệnh Data Type từ ba điểm vào; menu lọc và Replace Values trên Duration, DateTimeZone (mới xem menu); lệnh bấm khi bản xem trước đang tính; công cụ trợ năng. Probe theo từng hàm (K1R-A02) và lưu mở lại PBIX tham số (K1R-A03) không thuộc phần bấm giao diện.
