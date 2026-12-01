# Bằng chứng REA — Phase O Nhóm 1 (`O1-04` Financials Sample & `O1-05` `Python.Execute` / `R.Execute`)

**Ngày trích xuất:** 2026-11-30  
**Nguồn:** Power BI Desktop `2.160.1151.0` (`build/k-out/dot2-rea/dlls/Microsoft.Mashup.Document.dll`, `build/l-out/rea/root-tree.txt`)

---

## 1. `Python.Execute` & `R.Execute` (trích trực tiếp từ `Microsoft.Mashup.Document.dll`)

Trích chuỗi UTF-16LE từ `build/k-out/dot2-rea/dlls/Microsoft.Mashup.Document.dll`:

```text
Python.Execute({0},{1})
R.Execute({0},{1})
```

- **Tham số đầu vào:**
  1. `{0}`: `script: text` — mã Python hoặc R (chuỗi văn bản).
  2. `{1}`: `arguments: nullable record` — bản ghi các biến/bảng đưa vào script; mặc định Power Query sinh key `dataset` trỏ tới bước trước: `[dataset = #"Previous Step"]`.
- **Tên bảng kết quả & chọn bảng:**
  - Cả `Python.Execute` và `R.Execute` đều trả về một bảng 2 cột `[Name, Value]` liệt kê các DataFrame (`pandas.DataFrame` với Python, `data.frame` với R) được tạo trong phạm vi thực thi.
  - Bước tiếp theo trong Power Query chọn bảng cụ thể bằng cú pháp: `{[Name="output"]}[Value]` (hoặc chọn trực tiếp 1 bảng từ danh sách kết quả).
- **Ghi chú cài đặt BI Pro (`MEngine`):**
  - Thực thi ngoại tuyến bằng `python3` / `Rscript` trong thư mục tạm cô lập dưới `FileManager.default.temporaryDirectory`, xuất bảng đầu vào ra CSV RFC-4180, bọc mã thực thi xuất các DataFrame kết quả ra CSV, timeout cứng **15 giây**, và **bắt buộc xác nhận tin cậy opt-in** (`ScriptTrustStore`) trước khi gọi tiến trình.

---

## 2. `SampleData\Financial Sample.xlsx` (Desktop `2.160.1151.0`)

Xác nhận từ cây tệp Desktop `2.160.1151.0` (`SampleData\Financial Sample.xlsx`), bảng `Financials` gồm đúng **16 cột**:
1. `Segment` (`Text`)
2. `Country` (`Text`)
3. `Product` (`Text`)
4. `Discount Band` (`Text`)
5. `Units Sold` (`Double`)
6. `Manufacturing Price` (`Double`)
7. `Sale Price` (`Double`)
8. `Gross Sales` (`Double`)
9. `Discounts` (`Double`)
10. `Sales` (`Double`)
11. `COGS` (`Double`)
12. `Profit` (`Double`)
13. `Date` (`Date`)
14. `Month Number` (`Int64`)
15. `Month Name` (`Text`)
16. `Year` (`Int64`)
