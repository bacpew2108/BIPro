# Đối chiếu các mục còn lại của Power Query Editor

Ngày 2026-11-28. Power BI Desktop 2.160.1151.0 trên VM Windows 11. Dùng bản sao PBIX và CSV mẫu trong thư mục tạm của VM. BI Pro được kiểm trên macOS và đóng gói 0.3 Beta, build 131.

## Apply

- Chọn Apply trong menu Close & Apply của Desktop. Hai truy vấn được nạp và cửa sổ Power Query Editor giữ mở sau khi hộp Load đóng.
- Đóng editor khi có bước mới thì Desktop hỏi Yes, Not now hoặc Cancel. Cancel giữ editor và bước vừa sửa. Not now quay về report và giữ bản nháp, với hai nút Apply changes và Discard changes. Mở lại editor vẫn thấy bước mới và giá trị xem trước.
- Trong BI Pro, ca `testApplyKeepsEditorOpen` kiểm Apply, hộp thay đổi chờ áp dụng và Cancel. `testNotNowKeepsDraftAndAppliesFromReport` kiểm mở lại và áp dụng bản nháp. `QueryApplyTests` kiểm giữ nguyên mô hình khi Apply gặp lỗi.

## Refresh Preview

- Thêm dòng ID 4 vào CSV rồi bấm Refresh Preview. Preview tăng từ 3 lên 4 dòng, các bước Replace vẫn chạy trên dữ liệu mới.
- Dời CSV khỏi nguồn rồi làm mới. Desktop báo `DataSource.NotFound` với đường dẫn bị thiếu. Đưa CSV về chỗ cũ rồi làm mới trả lại 4 dòng.
- BI Pro kiểm ba tình huống này trong `RefreshSourceTests`, gồm giữ dữ liệu mô hình đã lưu khi nguồn bị thiếu và sửa đường dẫn trong Advanced Editor.

## Replace Values theo kiểu cột

Thao tác trên Ribbon Desktop cho kết quả sau. Cột Date giữ kiểu Date sau khi thay giá trị.

| Kiểu cột | Thay đổi | Đối số M quan sát được |
|---|---|---|
| Date | 2025-01-01 thành 2025-02-01 | `#date(2025, 1, 1),#date(2025, 2, 1),Replacer.ReplaceValue` |
| Decimal Number | 10.5 thành 0.25 | `10.5,0.25,Replacer.ReplaceValue` |
| True/False | true thành false | `true,false,Replacer.ReplaceValue` |

Desktop so Date và DateTime như hai kiểu riêng, đã ghi ở [VM-F3](vm-f3/SUY-DOAN-M.md). BI Pro giữ thông tin kiểu Date qua đổi kiểu, thay giá trị và các thao tác cắt dòng. Replace Values, Replace Errors và lọc trên cột Date sinh `#date`. Các cột thời gian của PBIX dùng định dạng ngày chuẩn được khôi phục kiểu Date trong preview.

## Truy vấn trung gian tắt Enable load

Ca `sourceChangesReachLoadedQueriesThroughASavedHiddenQuery` lưu PBIX, mở lại, chỉnh truy vấn nguồn, Apply rồi lưu tệp thứ hai. Desktop mở được cả hai tệp. Bảng `PQOutput` đổi từ ID 3 sang 2 sau khi giữ hai dòng đầu của `PQInput`. Cột ID giữ kiểu Int64. `PQIntermediate` nằm trong Expressions, không nạp thành bảng. M của truy vấn trung gian và đầu ra khớp nguyên văn giữa hai tệp.

- Trước Apply, REA `ev_8f303812fa0946c2fc977cfc94a3aeaa565bf303364f94bafbb62b981f565d2f`.
- Sau Apply, REA `ev_1ceb92374cc3fe497a047ec10442b3782806f2d11ffc24b235e177b2effd63ad`.

## Đối chiếu các biến đổi

Power BI Desktop chạy 17 phép kiểm trên truy vấn `PQChecks`. Lượt đầu cho lỗi ở Keep Duplicates và Remove Blank Rows, còn Split Non-Digit to Digit trả sai khi dòng đầu có một phần và dòng sau có bốn phần. Ảnh `matrix-results.png` ghi lại ba sai lệch.

M sinh từ Keep Duplicates ghép theo nhóm trùng bằng NestedJoin rồi bỏ cột kết quả tạm. Remove Blank Rows đọc từng trường trong `try` để giữ dòng có lỗi. Split theo chuyển tiếp đo số phần trên cả cột rồi truyền danh sách tên cột tường minh cho Table.SplitColumn. Bộ kiểm thử cùng dữ liệu nằm ở [pq-editor-transform-checks.m](pq-editor-transform-checks.m).

Lượt cuối trên Desktop đạt 17/17. Preview của PBIX đã sửa hiển thị 17 dòng `TRUE`, gồm ca trùng tên cột tạm của Keep Duplicates và ca cột `Code.1` đã tồn tại. BI Pro cũng Apply, lưu và mở lại PBIX này với cùng 17 kết quả. Ảnh `matrix-complete.png` ghi lại kết quả Desktop.

Các ảnh và log của lượt kiểm nằm trong `build/pq-closeout/`. Bằng chứng trước đó cho Merge/Expand, Append và Group By nằm ở [VM-F8](vm-f8/QUAN-SAT.md).
