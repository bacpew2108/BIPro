# Báo cáo sổ phủ UI test (Phase I, T107)

Cập nhật 2026-11-27 sau các chỉnh sửa Power Query Editor. Báo cáo lấy dữ liệu từ `docs/ui-test/COVERAGE.tsv` qua `zsh scripts/ui-coverage.sh report`. `python3 scripts/ui_coverage.py check --final` đạt.

## Tổng (579 mục)

| Loại | covered | disabled-by-design | exempt | quarantined |
|---|---|---|---|---|
| area | 75 | 0 | 1 | 0 |
| connector | 5 | 0 | 1 | 0 |
| container | 9 | 0 | 0 | 0 |
| dialog | 21 | 0 | 0 | 0 |
| pqribbon (Power Query, Phase J) | 43 | 57 | 0 | 0 |
| ribbon | 112 | 124 | 0 | 0 |
| shortcut | 69 | 0 | 5 | 0 |
| visual | 40 | 12 | 0 | 0 |
| workspace | 5 | 0 | 0 | 0 |
| **Cộng** | **379** | **193** | **7** | **0** |

Không còn mục `pending` hoặc `quarantined`.

## Đối chiếu tiêu chí

- **SC-009** đạt: 100% mục có trạng thái hợp lệ, `check --final` đạt; `exempt` 7/570 mục không tính container (1,2%, giới hạn 10%), mỗi mục có lý do.
- **SC-010** đạt. Mọi mã trong `build/ui-test/catalog.json`, gồm 117 nút Ribbon và 5 container theo workspace/tab, đều có dòng trong sổ. Có ca cho 40/40 loại visual và 5/5 workspace. `VisualSweepTests` kiểm trạng thái vô hiệu và tooltip của 12 ô visual chưa hỗ trợ. `DisabledByDesignTests` kiểm trạng thái vô hiệu và tooltip ở 124 mục Ribbon. Mỗi phím tắt trong mã có ca hoặc lý do miễn.

## Mục miễn (exempt) và cách kiểm tay

| Mục | Lý do | Cách kiểm tay |
|---|---|---|
| connector `postgres` | runner UI mặc định không dựng máy chủ | Get data ▸ PostgreSQL, nhập máy chủ/CSDL/tài khoản, thấy danh sách bảng |
| area `quick-look` | `qlmanage` không trả ảnh trong runner, treo ngoài runner | chọn `.pbix` trong Finder, bấm Space thấy xem trước; cột Preview hiện ảnh thu nhỏ |
| shortcut ⌘. và ⌘↩ ở `QueryToolbar.swift` | mã không được dùng ở đâu; phím cùng tác dụng có ca ở `CodeActionBar` | không có giao diện để kiểm |
| shortcut `cancelAction` hộp Refresh | mã không khai báo phím này | không áp dụng |
| shortcut `defaultAction` hộp Manage relationships, Power Query Editor | mã không khai báo phím này | không áp dụng |

## Kiểm tra thủ công và trên máy chủ thử

- PostgreSQL 16 trên loopback. 11 ca `PostgresSourceTests` qua, gồm liệt kê bảng và view, nạp bảng Sales 1.000 dòng và so từng ô với SQLite, chạy SQL và kiểm lỗi xác thực.
- Quick Look trong Finder. Bản sao `Nhom6_work.pbix` hiện 11 bảng, 110 cột, 168 measure, 14 quan hệ và sơ đồ bố cục. `QLThumbnailGenerator` sinh thumbnail 512×512. Ảnh ở `build/ui-test/quicklook-check/`.

Danh sách đầy đủ từng mục: `zsh scripts/ui-coverage.sh report`.
