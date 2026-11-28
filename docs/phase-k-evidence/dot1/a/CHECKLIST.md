# Probe bàn giao Đợt 1

- [ ] Chạy [probe.m](probe.m) trong truy vấn trống trên Desktop. Ghi từng dòng FALSE nếu có, giá trị thực tế, phiên bản và thiết đặt vùng. Dòng DateTimeZone thiếu offset cũng ghi offset Desktop chọn.
- [ ] Với tiêu đề chứa dấu ngoặc, nháy và chuỗi escape, áp bộ lọc và Drill Down từ menu, rồi so nguyên văn M với công thức trong probe. Với thao tác giữa truy vấn, thử cả Continue và Cancel.
- [ ] Đối chiếu M do Filter Rows, bỏ chọn một giá trị, Remove Empty và Drill Down sinh cho `Order Id`, `FY.Qty_1` và `Order-Id`. So cách viết tên trường với các ca thêm vào probe ở lượt sửa.
- [ ] Mở PBIX BI Pro lưu sau ca CSV và ca tham số nối tiếp ở cổng ghép. So dữ liệu nạp, mã M và trạng thái Apply theo [quan sát W0](../QUAN-SAT.md).

Các hành vi chính của A03–A08 đã lấy từ W0 và Phase F. Probe này ghi các biến thể chưa đo, gồm tên trường đặc biệt, chuỗi And/Or khác thứ tự W0, chuyển kiểu từ giá trị có kiểu sẵn, biên literal và Fixed decimal. Các quy tắc Undo, huỷ tác vụ và từ chối ghi mô hình khi truy vấn lỗi được kiểm bằng Swift.
