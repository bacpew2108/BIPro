# Báo cáo sổ phủ UI test (Phase I, T107)

Ngày 2026-11-26. Nguồn: `docs/ui-test/COVERAGE.tsv`; sinh lại bằng `zsh scripts/ui-coverage.sh report`. `python3 scripts/ui_coverage.py check --final` đạt.

## Tổng (472 mục)

| Loại | covered | disabled-by-design | exempt | quarantined |
|---|---|---|---|---|
| area | 67 | 0 | 1 | 1 |
| connector | 4 | 0 | 1 | 1 |
| container | 5 | 0 | 0 | 4 |
| dialog | 21 | 0 | 0 | 0 |
| ribbon | 71 | 119 | 0 | 46 |
| shortcut | 69 | 0 | 5 | 0 |
| visual | 40 | 12 | 0 | 0 |
| workspace | 5 | 0 | 0 | 0 |
| **Cộng** | **282** | **131** | **7** | **52** |

Không còn mục `pending`.

## Đối chiếu tiêu chí

- **SC-009** đạt: 100% mục có trạng thái hợp lệ, `check --final` đạt; `exempt` 7/463 mục không tính container (1,5%, giới hạn 10%), mỗi mục có lý do.
- **SC-010** đạt: mọi mã trong `build/ui-test/catalog.json` (117 nút Ribbon + 5 container, theo từng workspace/tab) có dòng trong sổ; 40/40 loại visual vẽ được có ca (`VisualSweepTests`), 12 ô chưa hỗ trợ kiểm vô hiệu + tooltip; 5/5 workspace; mọi phím tắt trong mã có ca hoặc `exempt` có lý do. 119 nút vô hiệu có chủ ý kiểm `isEnabled == false` và tooltip ở `Sweeps/DisabledByDesignTests`. Nút "bấm mà không phản hồi" ghi `quarantined`, không giấu (`specs/017-i-ui-test-xcode/evidence/ribbon-noresponse.md`).

## Mục miễn (exempt) và cách kiểm tay

| Mục | Lý do | Cách kiểm tay |
|---|---|---|
| connector `postgres` | cần máy chủ PostgreSQL cục bộ | Get data ▸ PostgreSQL, nhập máy chủ/CSDL/tài khoản, thấy danh sách bảng |
| area `quick-look` | `qlmanage` không trả ảnh trong runner, treo ngoài runner | chọn `.pbix` trong Finder, bấm Space thấy xem trước; cột Preview hiện ảnh thu nhỏ |
| shortcut ⌘. và ⌘↩ ở `QueryToolbar.swift` | mã không được dùng ở đâu; phím cùng tác dụng có ca ở `CodeActionBar` | không có giao diện để kiểm |
| shortcut `cancelAction` hộp Refresh | mã không khai báo phím này | không áp dụng |
| shortcut `defaultAction` hộp Manage relationships, Power Query Editor | mã không khai báo phím này | không áp dụng |

## Mục cách ly (quarantined, 52)

| Nhóm | Số mục | Lý do |
|---|---|---|
| Ribbon bấm mà không thấy phản hồi | 24 | cần người xem tay là lỗi hay hiệu ứng vô hình (`evidence/ribbon-noresponse.md`) |
| Ribbon Table view còn từ đợt NB-004 | 13 | NB-004 đã sửa; các nút cần ca riêng (New measure/column/table ở tab này, định dạng số khi chọn cột số, tooltip `dataGroups`) |
| NB-011 Model view New measure/column/table | 3 | không có tác dụng nhìn thấy |
| NB-005 nút vô hiệu không hiện tooltip | 3 | `mobileLayout`, `gridlines`, `support` |
| Drill (nút, container, khu vực) | 6 | Nhom6 không có visual phân cấp; cần tệp mẫu có phân cấp |
| NB-010 connector JSON | 1 | kẹt ở bước đọc tệp |
| Container Table view | 2 | chưa kiểm lại sau NB-004 |

Danh sách đầy đủ từng mục: `zsh scripts/ui-coverage.sh report`.
