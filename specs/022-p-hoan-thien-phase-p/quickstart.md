# Quickstart — kiểm chứng đợt 022

Tệp mẫu: `docs/phase-p-evidence/` (xem `QUAN-SAT.md`). Hợp đồng: [contracts/phase-p2-contracts.md](contracts/phase-p2-contracts.md). Mô hình dữ liệu: [data-model.md](data-model.md).

## 1. Test tự động

```bash
swift build                                   # 0 cảnh báo
swift test --filter "PBIViz|CustomVisual|PBIP|PBIT|ModelDefinition|ModelBuilder|SaveAsFormat|PPTX"
BIPRO_HEAVY=1 swift test --filter PBITLoadGoldenTests      # golden SC-005
BIPRO_HEAVY=1 swift test -c release -Xswiftc -enable-testing --scratch-path .build-1a-rel --filter "Nhom6|ORA|VIS"
python3 scripts/ui_coverage.py check
```

Kỳ vọng:
- `cv_file.pbix` (Desktop) mở được, nhận gói `biproProbe…`, `visualType` = guid, DataView JSON có `roles.category`/`roles.measure`.
- Nhập `biproProbe.pbiviz` + chèn + lưu: `resources/<guid>.pbiviz.json` trùng byte gói gốc; `report.json` có gói `CustomVisual` như `cv_file.pbix` (SC-004).
- Mở `pbip-desktop/cvproj.pbip`: đủ bảng/cột/measure/quan hệ so với TMDL (SC-003); xoá `.pbi/` rồi mở lại vẫn đủ mô hình (đường dựng từ TMDL).
- Lưu dự án: có `.gitignore`, `.platform`, pbism `4.2`, không `$schema`; tệp `.pbi/*` giữ nguyên.
- Watcher: sửa `page.json` từ ngoài → banner ≤ 10 s; 10 lần tự lưu → 0 banner (SC-006).
- `dot4-desktop.pbit`: tham số `pMinAmount` mặc định `100`, danh sách `50/100/200`; `pRegion` không có mặc định (không phải "null") (SC-007); Load 200/North khớp `vm/dot4-golden/*.tsv` (SC-005).

## 2. Sinh tệp cổng

```bash
BIPRO_P_GATE=1 swift test --filter PhasePGateTests      # ghi build/p-out/gate/ + CHECKLIST.md
zsh scripts/build-app.sh release && codesign --verify --deep --strict "build/BI Pro.app"
zsh scripts/ui-test.sh --group phasep
```

## 3. Cổng thật

- PowerPoint (Mac): mở `build/p-out/gate/Nhom6_work.pptx` → không hộp Repair (SC-008).
- Desktop 2.160 (VM, agent được phép lái cho đợt này): mở từng tệp theo `build/p-out/gate/CHECKLIST.md` → 0 lỗi (SC-002); chụp ảnh cắt vào `docs/phase-p-evidence/gate/`; dọn thư mục VM.
- Tay trong BI Pro (app thật): Home ▸ More visuals ▸ From my files ▸ visual mẫu vẽ trong < 1 phút (SC-001).
