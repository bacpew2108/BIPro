# Hợp đồng Kỹ thuật Phase P (`0.5 Beta`)

## 1. Mã Định danh Trợ năng (AXID — đồng bộ 3 nơi)
| AXID | Mô tả |
|---|---|
| `bipro.pq.step.folding.<n>` | Chỉ báo trạng thái SQL Folding trên bước Applied Steps |
| `bipro.pq.viewNativeQuery` | Hành động/sheet Xem truy vấn gốc SQL |
| `bipro.perf.copyQuery` | Nút Copy query trong Performance Analyzer |
| `bipro.perf.runInDax` | Nút Run in DAX query view trong Performance Analyzer |
| `bipro.perf.exportJson` | Nút Export JSON trong Performance Analyzer |
| `bipro.dax.format` | Nút Format DAX (`⇧⌥F`) trong DAX Query View / Formula Bar |
| `bipro.vis.importPbiviz` | Mục nhập tệp `.pbiviz` trong Visualizations pane |
| `bipro.export.pptx` | Lựa chọn xuất PowerPoint `.pptx` |
| `bipro.pbip.reloadBanner` | Thanh thông báo tải lại khi dự án `.pbip` thay đổi ngoài app |
| `bipro.pbit.parameterPrompt` | Hộp thoại nhập tham số khi mở tệp `.pbit` |

## 2. Hợp đồng SQL Folding (`SQLFoldingEngine`)
- Mọi định danh (bảng, cột) phải được escape đúng dialect (`"` nhân đôi cho PostgreSQL/SQLite, `` ` `` nhân đôi cho MySQL, `]` nhân đôi cho SQL Server).
- Mọi giá trị chuỗi phải nhân đôi dấu nháy đơn `'...'`; không bao giờ chèn thô chuỗi đầu vào không thoát ký tự.
- Khi gặp phép biến đổi không hỗ trợ folding, `SQLFoldingPlan.foldedStepCount` phải dừng chính xác tại bước cuối cùng fold được và `remainingSteps` giữ nguyên các bước chạy cục bộ.

## 3. Hợp đồng Custom Visual `.pbiviz`
- Không chạy bất kỳ JavaScript nào khi `PBIVizTrustStore` chưa ghi nhận người dùng xác nhận tin cậy cho `guid`.
- CSP bắt buộc chặn mọi kết nối mạng ngoài (`default-src 'none'`).

## 4. Hợp đồng OOXML `.pptx`
- Phải chứa tối thiểu: `[Content_Types].xml`, `_rels/.rels`, `ppt/presentation.xml`, `ppt/_rels/presentation.xml.rels`, `ppt/slideMasters/slideMaster1.xml`, `ppt/slideLayouts/slideLayout1.xml`, `ppt/theme/theme1.xml`, `ppt/slides/slide1..N.xml`, `ppt/slides/_rels/slide1..N.xml.rels`, `ppt/media/image1..N.png`.
