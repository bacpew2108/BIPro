# US10 — kiểm giữa chừng: không phá build và đóng gói (T046, T047) — 2026-11-25

| Hạng mục | Kết quả |
|---|---|
| `swift build` | đạt |
| `swift test --no-parallel` | **2575** qua (≥ 2553 ban đầu + test Phase I) |
| `zsh scripts/build-app.sh release` | dựng được `build/BI Pro.app` v1.3.0 |
| `codesign --verify --deep --strict` | thoát 0 |
| `Contents/PlugIns/` | `PBIXQuickLook.appex`, `PBIXThumbnail.appex` còn đủ |
| `Package.swift` | không đổi (`git diff main -- Package.swift` rỗng) |
| Phụ thuộc gói ngoài của project Xcode | `grep -c XCRemoteSwiftPackageReference` = 0 |
| `scripts/ui_coverage.py` | chỉ `import` thư viện chuẩn (csv, json, os, re, subprocess, sys, tempfile, collections) |
| Thay đổi `Sources/BIPro` so với commit `a006188` | 10 tệp, sửa nhỏ: mã định danh, sửa BUG-01/02/03, `UntitledRecentGuard`, tiền tố gieo `AppDefaults.seedPrefix`; không tệp nào bị xoá/đổi tên |
