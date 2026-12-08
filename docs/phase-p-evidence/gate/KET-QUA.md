# Kết quả cổng đợt 022 (T057–T059, 2026-12-08)

Bộ tệp sinh bằng `BIPRO_P_GATE=1 swift test --filter PhasePGateTests` (`build/p-out/gate/`). Desktop 2.160 trên VM Windows 11; PowerPoint Mac 16.115.3.

| Tệp | Kết quả | Ghi chú |
|---|---|---|
| `cv-bipro.pbix` | Đạt | Mở không lỗi; trang D1 có visual biproProbe vẽ "Total_Credit_Inflow by region", Update count 1 ([ảnh](cv-bipro-desktop.png)) |
| `pbip/cvproj.pbip` | Đạt | Mở không lỗi; trang "BI Pro đã lưu", custom visual còn, Financials 480 dòng, không dải cảnh báo ([ảnh](pbip-desktop-reopen.png)). Lần đầu thấy dải "refresh / incomplete data" là do chép thiếu `/H` (bỏ `.pbi/`), xem QUAN-SAT §3b |
| `pbip-nocache/cvproj.pbip` | Đạt (T065, T066) | Truy vấn Financials rỗng như Desktop, BI Pro dựng bảng 0 dòng và ghi `cache.abf`. Desktop dùng thẳng cache đó: không dải cảnh báo, `COUNTROWS` BLANK như bảng rỗng ([ảnh](pbip-nocache-desktop.png)). Trước khi sửa bộ đọc TMDL (giữ dấu cách trong M) và tên bảng ngày, Desktop bỏ cache BI Pro ghi |
| `dot4-loaded.pbix` | Đạt | 3 bảng khớp golden; tham số `200 meta […]`, `"North" meta […]` giữ List/DefaultValue |
| `dot4-bipro.pbit` | Đạt sau sửa | Lần đầu thiếu (i) mô tả tham số; sửa (`setQuery` mang `description`), mở lại thấy (i) ([ảnh](pbit-bipro-prompt.png)). Load 200/North ra đúng golden |
| `Nhom6_work.pptx` | Đạt | PowerPoint Mac mở không hộp Repair, 3 slide, có ghi chú ([ảnh](pptx.png)) |

Chưa kiểm trên Desktop (cần thêm thao tác tay): nhập lại cùng guid không nhân đôi gói, gỡ gói khi xoá visual cuối, tiêu đề cửa sổ dự án.

Build release: `zsh scripts/build-app.sh release` sạch, `codesign --verify --deep --strict` đạt. UI test nhóm `phasep` 5/5.
