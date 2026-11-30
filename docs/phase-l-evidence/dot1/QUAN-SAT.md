# Quan sát REA — Phase L Đợt 1 (Power BI Desktop 2.160.1151.0)

**Nguồn REA**: Trích từ `C:\Program Files\WindowsApps\Microsoft.MicrosoftPowerBIDesktop_2.160.1151.0_x64__8wekyb3d8bbwe\bin\` sang `build/l-out/rea/` (`Microsoft.PowerBI.ClientResources.dll`, `Microsoft.PowerBI.Client.Windows.dll`, `Microsoft.PowerBI.Tabular.dll`).

## 1. Dọn thanh Ribbon (L1-01)
- Theo quyết định đã duyệt của người dùng (Hiến pháp v1.4.0): gỡ tab `Help` khỏi cả 5 workspace (giữ **About BI Pro** và **Guided learning** trong menu ứng dụng macOS `AppHelpCommands` ở `Sources/BIPro/App.swift`), và gỡ 15 mục đám mây/link web ngoài (`oneLakeCatalog`, `dataverse`, `sensitivity`, `publish`, `prepDataForAI`, `copilot`, `paginatedReport`, `powerApps`, `powerAutomate`, `changeDetection`, `qnaSetup`, `language`, `linguisticSchema`, `howToCreateTheme`), cùng `cut`/`paste` khỏi `tableHome` (lưới Table chỉ đọc).

## 2. Drill — `Switch to next level` vs `Expand next level` (L1-04)
- Trên Desktop:
  - **Expand all down one level (`expandNextLevel`)**: giữ các cấp cha và nối thêm cấp con (vd. `2024 Q1`, `2024 Q2`).
  - **Go to the next level in the hierarchy (`switchToNextLevel`)**: thay toàn bộ trục hiển thị sang chỉ riêng cấp kế tiếp (vd. `Q1`, `Q2`, `Q3`, `Q4` cộng dồn các năm).

## 3. Column tools — `Decimal places` & `Data type` (L1-05)
- `Decimal places` nhận `Auto` hoặc số nguyên `0…9`, điều chỉnh phần thập phân sau dấu `.` trong `formatString` của cột số (giữ tiền tố tiền tệ / dấu ngăn cách hàng nghìn / hậu tố `%`).
- `Data type`: hỗ trợ đổi kiểu metadata cột hợp lệ (`Whole number`, `Decimal number`, `Fixed decimal`, `Text`, `True/false`, `Date/time`, `Date`) có hoàn tác (`⌘Z`).

## 4. TMDL Formatter (L1-06)
- Chuẩn TMDL của `Microsoft.AnalysisServices.Tabular`: thụt lề bằng ký tự tab (`\t`), bỏ khoảng trắng cuối dòng, tách tối đa 1 dòng trống giữa các khai báo cấp đối tượng (`table`, `measure`, `column`, `partition`, `relationship`), giữ nguyên văn nội dung trong khối dấu nháy ba ```` ``` ```` và biểu thức DAX nhiều dòng.
