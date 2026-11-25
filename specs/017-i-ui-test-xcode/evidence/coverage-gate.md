# SC-012: thêm lệnh mới mà quên sổ thì `check` trượt (T044, 2026-11-25)

1. Thêm tạm `case fakeCommandForCoverageTest` vào `RibbonCommandID` (kèm hai nhánh bắt buộc trong `RibbonActions`: `switch` ở đó là exhaustive nên mã mới phải được xử lý).
2. `python3 scripts/ui_coverage.py check` (tự sinh lại `catalog.json`) → **thoát 1**:
   ```
   ✗ Sổ phủ không khớp (1 lỗi):
     - Mã nguồn có mà sổ thiếu: ribbon:fakeCommandForCoverageTest [none/none]
   ```
   Test khoá số lượng `RibbonCatalogDumpTests.countsAreLocked` cũng trượt (123 ≠ 122): hai lớp bảo vệ.
3. Gỡ mã giả (đã khôi phục 2 tệp, `grep fakeCommandForCoverageTest` = 0 kết quả) → `check` **đạt**.

Lưu ý thiết kế: mã lệnh có trong enum nhưng chưa gắn vào tab nào được xuất vào catalog với `workspace/tab = none/none`, để không lọt khỏi sổ.
