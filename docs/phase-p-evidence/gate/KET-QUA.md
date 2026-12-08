# Kết quả cổng đợt 022 (T057–T059, 2026-12-08)

Bộ tệp sinh bằng `BIPRO_P_GATE=1 swift test --filter PhasePGateTests` (`build/p-out/gate/`). Desktop 2.160 trên VM Windows 11; PowerPoint Mac 16.115.3.

| Tệp | Kết quả | Ghi chú |
|---|---|---|
| `cv-bipro.pbix` | Đạt | Mở không lỗi; trang D1 có visual biproProbe vẽ "Total_Credit_Inflow by region", Update count 1 ([ảnh](cv-bipro-desktop.png)) |
| `pbip/cvproj.pbip` | Đạt | Mở không lỗi; trang "BI Pro đã lưu", custom visual còn. So với dự án gốc chỉ `page.json` đổi. Hai dải "refresh / incomplete data" giống hệt khi mở dự án gốc của Desktop |
| `pbip-nocache/cvproj.pbip` | Đạt | Mở không lỗi; trang "BI Pro không cache"; Desktop mở thư mục có `cache.abf` do BI Pro ghi (dựng từ TMDL rồi lưu) mà không báo lỗi. Dữ liệu Financials BLANK như dự án gốc |
| `dot4-loaded.pbix` | Đạt | 3 bảng khớp golden; tham số `200 meta […]`, `"North" meta […]` giữ List/DefaultValue |
| `dot4-bipro.pbit` | Đạt sau sửa | Lần đầu thiếu (i) mô tả tham số; sửa (`setQuery` mang `description`), mở lại thấy (i) ([ảnh](pbit-bipro-prompt.png)). Load 200/North ra đúng golden |
| `Nhom6_work.pptx` | Đạt | PowerPoint Mac mở không hộp Repair, 3 slide, có ghi chú ([ảnh](pptx.png)) |

Chưa kiểm trên Desktop (cần thêm thao tác tay): nhập lại cùng guid không nhân đôi gói, gỡ gói khi xoá visual cuối, tiêu đề cửa sổ dự án.

Build release: `zsh scripts/build-app.sh release` sạch, `codesign --verify --deep --strict` đạt. UI test nhóm `phasep` 5/5.
