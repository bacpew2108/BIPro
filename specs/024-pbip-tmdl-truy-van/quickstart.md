# Quickstart: kiểm đợt 024

## Test thường

```
swift build
swift test --no-parallel --filter "TMDLWriter|TMDLParser|TMDLTextMerge|PBIPKeepTMDL|PBIPQueryTMDL|PBIP|QueryApply"
```

Mong đợi:
- Bất biến W1–W5, P1–P3 (contracts) qua.
- Mỗi bước ở `pbip-params-steps/`: làm thao tác trên bản chép bước trước, kết quả trùng tệp Desktop sau khi thay GUID mới (SC-001, SC-002).
- Mở rồi lưu không sửa: 0 tệp TMDL đổi, có và không có `cache.abf` (SC-003).
- Sửa `expressions.tmdl` từ bên ngoài, rồi áp dụng: giá trị tham số mới có trong mô hình, không cảnh báo "chưa áp dụng được" (US3).

## Golden nặng (không giảm chất lượng)

Lệnh golden nặng trong `docs/STATE.md`.

## Cổng Desktop (VM, agent được phép)

```
BIPRO_P3_GATE=1 swift test --filter PhaseP3GateTests
```

Thêm vào `build/p3-out/gate/` dự án `pbip-params` (`pbip-params-steps/03-query-add`) đã sửa bằng BI Pro (đổi `Threshold`, thêm tham số, sửa `Countries`). Chép sang VM, mở bằng Desktop 2.160:
- không lỗi;
- Manage Parameters và Power Query Editor có đúng giá trị BI Pro lưu;
- Financials còn dữ liệu (SC-004).

Ghi kết quả vào `docs/phase-p-evidence/gate/KET-QUA.md`.
