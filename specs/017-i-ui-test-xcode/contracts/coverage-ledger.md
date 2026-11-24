# Hợp đồng: Sổ phủ (coverage ledger) và lệnh kiểm

Định nghĩa "tất cả chức năng và phím bấm" của Phase I thành thứ đo được. Spec: FR-014, FR-015, SC-009, SC-010, SC-012.

## Tệp sổ

`docs/ui-test/COVERAGE.tsv` (UTF-8, phân tách bằng tab, một dòng một mục, dòng đầu là tiêu đề). Nằm trong repo, commit được.

| Cột | Ý nghĩa |
|---|---|
| `kind` | `ribbon`, `container`, `visual`, `shortcut`, `workspace`, `connector`, `area`, `dialog` |
| `id` | Mã ổn định của mục (xem bảng nguồn dưới) |
| `context` | Điều kiện/ngữ cảnh để mục bật (ví dụ `report/home`, `table/columnTools`, `visual-selected`, `model-has-data`). **Khoá của một mục là bộ ba `(kind, id, context)`**: một `RibbonCommandID` xuất hiện ở nhiều tab/workspace là nhiều mục khác nhau. |
| `status` | `pending` (mới sinh khung, chưa có ca; **chỉ hợp lệ trong lúc đang làm**), `covered`, `disabled-by-design`, `quarantined`, `exempt` |
| `source` | `code` (mục lấy từ mã nguồn, bị kiểm đối chiếu hai chiều) hoặc `manual` (lead thêm tay: `⌘,` do scene Settings tạo, Enter/Esc theo hộp, mục `area`, `dialog`; không bị coi là mồ côi) |
| `test` | Với `covered` và `disabled-by-design`: mã ca (`UI-RIB-014`) hoặc tên hàm test; bắt buộc |
| `expect` | Hiệu ứng thấy được mà ca kiểm: `opens:<mã hộp>`, `state:<mô tả>`, `content:<mô tả>`, `tooltip:<chuỗi tiếng Anh của disabledReason>` (cho nút vô hiệu; UI test chạy ở ngôn ngữ English; kiểm bằng nhận dạng chữ trên ảnh tooltip và so khớp mờ, xem `research.md` R14); bắt buộc với `covered` và `disabled-by-design` |
| `reason` | Với `quarantined` (nguyên nhân, mã lỗi) và `exempt` (lý do cụ thể + cách người dùng kiểm tay); bắt buộc |

## Nguồn thật của từng loại mục (kiểm đối chiếu với mã)

| `kind` | Nguồn trong mã | Cách lấy danh sách |
|---|---|---|
| `ribbon` | `RibbonCatalog.allRegisteredSpecs()` (tab × workspace × `RibbonItemSpec.id`), **117 nút bấm được** | Test Swift `RibbonCatalogDumpTests` ghi `build/ui-test/catalog.json`: mỗi dòng `(workspace, tab, commandID, availability, disabledReason.en)` (không có "khoá" lý do trong mã: `Availability.when(..., disabledReason: Bilingual)` chỉ có chuỗi vi/en) |
| `container` | 5 mã không phải nút (`clipboardStack`, `themeActionsStack`, `drillActionsStackLeft`, `drillActionsStackRight`, `formattingQuickRow`; mục "Stack containers" trong `RibbonCommandID.swift`) | JSON; xếp vào kind riêng, **không tính vào số lệnh Ribbon và không tính vào trần `exempt`**; trạng thái luôn là `covered` bằng ca kiểm các nút con của chúng |
| `visual` | `VisualTypes.supported` (40 loại) + ô vô hiệu trong `VisualCatalog` | Test Swift ghi cùng tệp JSON |
| `shortcut` | `keyboardShortcut(...)` và `onKeyPress` trong `Sources/BIPro` | Lệnh kiểm quét mã bằng `grep`, rút (phím, bộ bổ trợ); với `onKeyPress` thì tách từng nhánh `case .leftArrow/.rightArrow/.upArrow/.downArrow/.escape` thành mục riêng; Enter/Esc của hộp thoại gom thành mục theo hộp |
| `workspace` | `WorkspaceMode` (report, table, model, daxQuery, tmdl) | JSON |
| `connector` | Danh sách trong `GetDataDialog` | JSON |
| `area`, `dialog` | Danh sách do lead giữ trong sổ (Story 8 của spec); kiểm chỉ đòi mỗi mục có ca | — |

## Lệnh kiểm

```
zsh scripts/ui-coverage.sh check          # kiểm sổ so với mã nguồn (chế độ thường: cho phép `pending`)
zsh scripts/ui-coverage.sh check --final  # như trên nhưng cấm `pending` (dùng ở bước chốt và `--full`)
zsh scripts/ui-coverage.sh report         # in tóm tắt: số mục theo trạng thái, mục chưa có ca
zsh scripts/ui-coverage.sh skeleton       # sinh dòng mới cho mục thiếu với `status=pending` để lead điền
```

Cài đặt bằng `python3` chuẩn (không cài gói), đọc `build/ui-test/catalog.json` do `swift test --filter RibbonCatalogDumpTests` tạo.

### Quy tắc `check` (trượt, mã thoát 1, nếu một trong các điều sau)

1. Có mục trong mã nguồn mà sổ không có (nêu `kind`, `id`, `context`).
2. Có mục `source=code` trong sổ mà mã nguồn không còn (mục mồ côi); mục `source=manual` không bị kiểm chiều này.
3. `status=covered` hoặc `disabled-by-design` mà thiếu `test` hoặc `expect`, hoặc `test` trỏ tới ca không tồn tại trong `UITests/`. Mục `pending` được miễn quy tắc này ở chế độ thường.
4. `status=quarantined` hoặc `exempt` mà thiếu `reason`.
5. Số mục `exempt` vượt 10% tổng số mục (không tính `container`).
5b. Chỉ ở `check --final`: còn mục `pending`.
6. `disabled-by-design` mà nút trong mã không thực sự có `disabledReason` (hoặc ngược lại một mục `covered` lại luôn vô hiệu).

### Quy tắc `report`

In bảng: tổng số mục, theo `kind` × `status` (kể cả số `pending` còn lại), danh sách `quarantined` (kèm nguyên nhân) và `exempt` (kèm lý do). Dùng cho mục tóm tắt cuối lần chạy đủ (FR-022).

## Quy tắc thay đổi

Thêm lệnh/loại visual/phím mới vào mã nguồn → `check` trượt cho tới khi sổ có dòng tương ứng. Đây là cơ chế giữ "tất cả" luôn đúng theo thời gian (SC-012).
