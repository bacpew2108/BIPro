# Quickstart: kiểm đợt 023

## Test thường

```
swift build
swift test --no-parallel --filter "TMDLTextMerge|PBIPKeepTMDL|PBIPExternalModel|PBIP"
```

Mong đợi:
- Bất biến gộp (contracts) qua.
- Bản chép `pbip-desktop`: thêm, sửa, xoá measure, đổi định dạng cột, thêm quan hệ, đổi tên measure. Mỗi lần chỉ các dòng của đối tượng đó đổi; tệp khác trùng byte (SC-001).
- Lưu không sửa: 0 tệp đổi (SC-002).
- Mô hình ngoài sửa từ tiến trình khác: `checkPBIPFolder()` bật cờ thay đổi. 10 lần tự lưu không bật (SC-004). Tệp lạ cạnh mô hình không bật.

## Cổng Desktop (VM, agent được phép)

```
BIPRO_P3_GATE=1 swift test --filter PhaseP3GateTests
```

Lệnh sinh `build/p3-out/gate/` (dự án đã sửa bằng BI Pro, kèm `CHECKLIST.md`). Chép sang VM, mở bằng Desktop 2.160:
- không lỗi, không dải "cần làm mới";
- Financials có dữ liệu, cột Date có phân cấp ngày;
- measure mới cho cùng số như BI Pro (SC-003).

Ghi kết quả vào `docs/phase-p-evidence/gate/KET-QUA.md`.

## Thử tay trong app

Mở `.pbip` có mô hình ngoài, sửa một `.tmdl` của mô hình bằng trình soạn thảo: banner hiện trong ≤ 10 giây; ⌘S hỏi Ghi đè / Áp dụng / Huỷ.
