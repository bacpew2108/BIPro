# Quickstart: kiểm nhóm tính toán thật

## Test thường

```bash
swift build
swift test --no-parallel --filter "CalculationGroup|TMDLCalculationGroup|PBIPCalcGroup|PhaseLDot4|PBIPKeepTMDL"
swift test --no-parallel   # toàn bộ, trước khi xong đợt
```

Kết quả mong đợi:
- **SC-001:** tạo nhóm mặc định trên bản chép `03-query-add` thì TMDL trùng golden `pbip-calcgroup` (chỉ khác GUID mới). Mỗi cặp bước trong `calcgroup-steps/` cũng trùng như vậy.
- **SC-004:** mở rồi lưu golden (có và không có `cache.abf`) thì 0 tệp đổi.
- **SC-005:** tệp dạng cũ sau một lần lưu không còn `BIPro_CalculationGroups`, và số liệu không đổi.

## Golden DAX (SC-003)

```bash
BIPRO_HEAVY=1 swift test -c release -Xswiftc -enable-testing --scratch-path .build-1a-rel --filter "Nhom6|ORA|VIS|CalculationGroup"
```

100% dòng của `calcgroup-steps/dax-golden.tsv` khớp theo `docs/PHASE_B_PLAN.md` §5.3.

## Cổng Desktop (SC-002)

```bash
BIPRO_P3_GATE=1 swift test --no-parallel --filter PhaseP3GateTests
```

Lệnh này ghi `build/p3-out/gate/calcgroup/` gồm `.pbix` và `.pbip` do BI Pro tạo, kèm `CHECKLIST-025.md`. Chép sang VM và mở bằng Desktop 2.160. Kiểm:
- mở không lỗi;
- Model view thấy nhóm tính toán với đúng mục;
- visual theo cột nhóm cho cùng số như BI Pro.

Kết quả ghi vào `docs/phase-p-evidence/gate/KET-QUA.md`.
