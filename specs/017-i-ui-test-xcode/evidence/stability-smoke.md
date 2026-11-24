# Độ ổn định bộ khói (T027, SC-002), 2026-11-24

`zsh scripts/ui-test.sh --smoke --skip-build` chạy 5 lần liên tiếp (bộ khói: `SupportSmokeTests`, `BootTests` ×4, `IsolationTests`).

| Lần | Qua | Trượt | Bỏ qua | Thời gian | Mã thoát |
|---|---|---|---|---|---|
| 1 | 6 | 0 | 0 | 48 s | 0 |
| 2 | 6 | 0 | 0 | 43 s | 0 |
| 3 | 6 | 0 | 0 | 44 s | 0 |
| 4 | 6 | 0 | 0 | 43 s | 0 |
| 5 | 6 | 0 | 0 | 44 s | 0 |

- Mã thoát 0 nghĩa là cả ba kiểm sau chạy đều đạt: cài đặt thật (`local.bipro.app.plist`) không đổi (SC-007), không còn tiến trình `BIPro`, không ca trượt.
- Mỗi lần mở app là một cửa sổ mới (`-ApplePersistenceIgnoreState YES`); vị trí cửa sổ không nằm trong điều kiện kiểm nên kết quả không phụ thuộc vị trí.
- Một số ca (`testDisabledCardsExplainWhy`) cần tiện ích đọc tooltip riêng (Vision, R14) và rời cửa sổ giữa hai lần rê chuột; đã ổn định trong 5 lần.
