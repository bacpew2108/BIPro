# Data Model: `.pbip` giữ trọn TMDL, theo dõi mô hình dùng chung

## TMDLEntry (PBIXKit, mới)

Một mục trong cây TMDL tách theo thụt lề (research R1).

| Trường | Kiểu | Ý nghĩa |
|---|---|---|
| `key` | `String` | Chữ trước `:` hoặc `=` đầu tiên của dòng mở, bỏ thụt lề và khoảng trắng hai đầu (`measure 'Total Sales'`, `lineageTag`, `ref table Financials`). |
| `leading` | `[String]` | Dòng `///` và dòng trống ngay trước dòng mở, nguyên chữ. |
| `header` | `[String]` | Dòng mở cùng các dòng nối sâu hơn `d + 1` ngay sau nó (biểu thức nhiều dòng), nguyên chữ. |
| `children` | `[TMDLEntry]` | Mục ở cấp `d + 1`, theo thứ tự trong tệp. |
| `lineageTag` | `String?` | Giá trị của mục con `lineageTag`, nếu có (để nhận ra đổi tên). |

Ràng buộc:
- Khoá trong cùng một cha là duy nhất. Trùng khoá thì không gộp (`unlocatable`).
- Ghép cây lại thành chữ phải trả đúng từng byte của tệp đã tách (tách rồi ghép là phép đồng nhất), kể cả CRLF và dòng trống cuối.

## TMDLDocumentTree (PBIXKit, mới)

| Trường | Kiểu | Ý nghĩa |
|---|---|---|
| `entries` | `[TMDLEntry]` | Mục cấp 0. |
| `trailing` | `[String]` | Dòng trống cuối tệp. |
| `newline` | `"\r\n"` hoặc `"\n"` | Kiểu xuống dòng của tệp. |

## TMDLMergeOutcome (PBIXKit, mới)

| Trường | Kiểu | Ý nghĩa |
|---|---|---|
| `files` | `[String: String]` | Tệp TMDL để ghi (đường dẫn tương đối dưới `definition/`). |
| `rewritten` | `[RewrittenFile]` | Tệp quay về ghi cả tệp, hoặc giữ nguyên vì là tệp được giữ. |

`RewrittenFile`: `path`, `reason` (`unlocatable` / `semanticMismatch`), `keptProjectText: Bool` (tệp được giữ thì không ghi N).

## Thay đổi ở kiểu sẵn có

- `PBIPAttachment` (BIPro): thêm `lastRewritten: [RewrittenFile]` cho hộp báo sau khi lưu.
- `PBIPFingerprint` (BIPro): khoá mục có thể mang nhãn gốc (`<model>/…` cho mô hình ngoài). `take` nhận nhiều gốc.
- `PBIPFileWatcher` (BIPro): `init(rootURLs: [URL], …)`.

## Luồng trạng thái khi lưu `.pbip`

```
mở/lưu → baselineTMDL = N₀ (BI Pro dựng)
sửa mô hình trong phiên
⌘S → .pbix làm việc → N (đọc lại từ byte vừa lưu)
   → với mỗi tệp: O (dự án), B (baseline), N → TMDLTextMerge → kiểm ngữ nghĩa (R3)
       đạt → chữ gộp | không đạt → N (hoặc O nếu tệp được giữ) + ghi vào rewritten
   → PBIPWriter.write → baselineTMDL = N, vân tay mới (gồm mô hình ngoài)
   → rewritten khác rỗng → hộp bipro.pbip.rewrittenFiles
```
