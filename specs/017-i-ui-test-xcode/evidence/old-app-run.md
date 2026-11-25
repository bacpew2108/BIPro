# Chạy ca hồi quy trên bản cũ `94fb75b` (T028)

Bản cũ dựng bằng `git worktree add build/ui-test/old-app 94fb75b` + `zsh scripts/build-app.sh release`. Chạy: `TEST_RUNNER_BIPRO_APP_PATH="…/old-app/build/BI Pro.app" zsh scripts/ui-test.sh --only <Lớp> --skip-build --keep`.
Bản cũ chưa có `AppDefaults` nên ghi vào cài đặt thật: trước mỗi lần chạy sao lưu `local.bipro.app.plist` ra `build/ui-test/plist-backup.plist`, sau đó chép trả và `killall cfprefsd`. Băm sau khi khôi phục khớp bản gốc (`ff2cf85a…`). `ui-test.sh` báo mã 3 (SC-007) ở các lần chạy bản cũ là **đúng dự kiến**.

| Lỗi | Bản cũ | Bản hiện tại |
|---|---|---|
| BUG-05 kéo di chuyển | đỏ (`bug05-red.txt`) | xanh |
| BUG-06 resize live | đỏ (`bug06-red.txt`) | xanh |
| BUG-04 Light→System | đỏ (`bug04-red.txt`) | xanh |

Ghi chú: ca đo theo nhãn trợ năng (không theo mã) để chạy được trên bản cũ. Khung AX đổi sau khi chọn visual (trang co lại khi pane mở) nên đo sau `stableFrame`. Màn hình Khởi động luôn sáng nên BUG-04 đo trên cửa sổ báo cáo.
