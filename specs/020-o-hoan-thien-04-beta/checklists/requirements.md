# Danh sách kiểm chất lượng đặc tả: Phase O — Hoàn thiện Toàn diện (`0.4 Beta`)

**Mục đích**: Kiểm tra đặc tả đủ, rõ ràng, nhất quán giữa `docs/` và `specs/` trước khi triển khai.
**Ngày tạo**: 2026-11-30
**Đặc tả**: [spec.md](../spec.md)

## Chất lượng nội dung

- [x] Tập trung vào giá trị người dùng qua 8 User Stories phân mức ưu tiên (P1/P2)
- [x] Phản ánh đầy đủ quyết định người dùng ngày 2026-11-30: **giữ `0.4 Beta`**, **bỏ phần đóng gói `.dmg`**
- [x] Đủ các mục bắt buộc (Làm rõ, Quan sát Power BI & REA, Kịch bản chấp nhận, Trường hợp biên, FR, SC, Ngoài phạm vi)
- [x] Khớp 100% với kế hoạch cấp trên `docs/PHASE_O_COMPLETION_PLAN.md` và `docs/PHASE_O_TASKS.md`

## Độ đầy đủ của yêu cầu

- [x] Không còn `[NEEDS CLARIFICATION]` — mọi điểm mở đều đã chốt hoặc gắn rõ `[SUY ĐOÁN]` kèm bước trích REA ở W0 từng nhóm
- [x] Đã loại trừ các hạng mục đã tồn tại trong codebase (`DAXEngine` Window functions & Time Intelligence) để không làm trùng
- [x] Yêu cầu chức năng FR-001..FR-024 kiểm chứng được, không mơ hồ
- [x] Tiêu chí thành công SC-001..SC-008 đo đạc được rõ ràng
- [x] Có kịch bản chấp nhận Given/When/Then cho mọi User Story (US1–US8)
- [x] Có trường hợp biên cho script cục bộ, AutoRecovery, TMDL Diff, Bookmark, Live Tooltip, Legacy Upgrade, `.pbip`/`.pbit`/`.xlsx`/OData
- [x] Ghi rõ phạm vi ngoài cuộc chơi (Cloud/Fabric, `.dmg`, `1.0.0`)

## Tuân thủ Hiến pháp (`constitution.md` v1.4.0)

- [x] Nguyên tắc I (Quan sát Power BI trước): tận dụng cache REA Desktop `2.160.1151.0` + 3 bước W0 REA cho điểm `[SUY ĐOÁN]`
- [x] Nguyên tắc II (Golden): không tạo đường tính DAX thứ hai; kiểm cổng mở `.pbix`/`.pbit`/`.pbip` trên Desktop `2.160`
- [x] Nguyên tắc III (Native macOS): 0 thư viện ngoài
- [x] Nguyên tắc IV (Ranh giới dữ liệu & mạng): opt-in script trust, không ghi mật khẩu vào AutoRecovery/PBIT/PBIP, unit test ngoại tuyến 100%
- [x] Nguyên tắc V (Hợp đồng trước, mỗi file một chủ): có `contracts/phase-o-contracts.md` và `docs/phase-o-ownership.tsv`
