# Phase K: dùng máy ảo Power BI

Người dùng cho phép agent (lead và worker) điều khiển máy ảo Parallels "Windows 11" trong Phase K (2026-11-28), gồm bấm chuột Mac thật và gõ phím.

## Luật

- Một lúc chỉ một agent dùng máy ảo. W0 chạy một mình nên dùng thẳng. Khi A và B song song, xin người dùng lượt trước khi dùng.
- Chỉ quan sát hành vi (thao tác, đọc mã M, chạy truy vấn, mở PBIX). Không dịch ngược Power BI.
- Dữ liệu thử tự tạo (`#table`, CSV mẫu). Làm trong thư mục tạm trên máy ảo, xoá sau mỗi buổi. Không đụng tệp khác của người dùng, không đọc hay ghi mật khẩu.
- Ảnh lưu vào `docs/phase-k-evidence/` phải cắt hoặc che tên tài khoản ở thanh tiêu đề; ảnh gốc xoá ngay. Không chụp toàn màn hình Mac.
- Không cài phần mềm trên máy ảo, không đổi cài đặt Windows.
- Chụp kiểm sau mỗi cú bấm. Hai lần liền không tới đích thì dừng và báo người dùng.

## Công cụ

Script có sẵn, ngoài git, ở `/Users/macprom114/Desktop/PowerBINative/build/vm-tools/` (đọc trước khi chạy; một số ghi cứng đường dẫn ra của phase cũ, đổi sang thư mục bằng chứng của bạn).

- Chụp: `prlctl capture "Windows 11" --file <png>`. Khung đen thì gửi `prlctl send-key-event "Windows 11" -k 50` rồi chụp lại.
- Chuột: `vm.sh` (cliclick; Parallels phải ở trên cùng). Không bấm bằng PowerShell trong máy ảo. Lần bấm đầu vào cửa sổ hay hộp thoại thường chỉ lấy tiêu điểm.
- Phím: `prlctl send-key-event "Windows 11" -k <mã X11>`; Ctrl+A, Ctrl+V dùng `ck.sh 38`, `ck.sh 55`. Phím Cmd và Ctrl từ `cliclick` không tới Desktop.
- Nhập văn bản dài: chép tệp vào máy ảo, `type <tệp> | clip`, rồi dán. Gõ phím hay rớt ký tự. Chữ có dấu dùng `pcu.sh` (UTF-16LE).
- Mã M: Transform data ▸ New Source ▸ Blank Query ▸ Advanced Editor ▸ dán ▸ Done. Bước sinh từ menu: đọc lại ở Advanced Editor.
- Lấy bảng kết quả ra Mac: DAX query view ▸ Copy ▸ Entire table ▸ `pbpaste`; hoặc `daxq.ps1`.
- Mở PBIX: `prlctl exec "Windows 11" --current-user explorer.exe 'C:\…\x.pbix'`. Chép tệp qua `\\Mac\Home\…` bằng `cmd /c copy`; lần đầu hay lỗi, thử lại và kiểm bằng `dir`.

## Ghi quan sát

`QUAN-SAT.md`: ngày, phiên bản Desktop, từng thao tác, tên bước, mã M **nguyên văn**, giá trị và lỗi từng ô, menu và hộp thoại (tên mục, mặc định, lúc bị mờ). Truy vấn kiểm tự đủ dữ liệu lưu tệp `.m` cạnh đó.
