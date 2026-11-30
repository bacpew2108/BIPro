# Đối chiếu Power BI Desktop `2.160.1151.0` — Phase K Đợt 4 (`K6 + K7`)

- **Ngày chạy:** 2026-11-29
- **Phiên bản Desktop trên VM:** `2.160.1151.0` (`Windows 11`, múi giờ `SE Asia Standard Time`)
- **Tệp sinh từ BI Pro:** `build/k-out/dot4/desktop/dot4.pbix` (bởi `Tests/BIProTests/PhaseK/PhaseKDot4DesktopPBIXTests.swift`)
- **Kịch bản đối chiếu:** `build/k-out/dot4/desktop/verify-dot4.ps1` + `docs/phase-k-evidence/dot1/lead/desktop/dot1.ps1` + `compare.py`

## Phạm vi 3 bảng kiểm chứng

| Bảng | Tính năng Đợt 4 kiểm chứng | Trước làm mới | Làm mới Desktop | Sau làm mới |
|---|---|---|---|---|
| `T_ParamFiltered` | **K6-01:** Lọc & tính cột dùng 2 tham số `pMinAmount` (Number, List + Default) và `pRegion` (Text) | Khớp | OK | Khớp |
| `T_EnteredData` | **K6-03:** Tạo bảng qua `addEnteredData` trong Power Query Editor (M nén Base64/Deflate) | Khớp | OK | Khớp |
| `T_ParamScaled` | **K6-01 + phụ thuộc chéo:** Tham chiếu `T_EnteredData` và cộng thêm tham số `pMinAmount` | Khớp | OK | Khớp |

**Tổng kết `compare.py`:** `bảng lệch: 0` trước làm mới, `bảng lệch: 0` sau làm mới (3/3 bảng khớp 100%).

## Đối chiếu DMV `TMSCHEMA_EXPRESSIONS` cho `K6-01`

Khớp nguyên văn trong Power BI Desktop `2.160.1151.0`:

| `Name` | `Description` | `Expression` |
|---|---|---|
| `pMinAmount` | `Minimum order threshold` | `100 meta [IsParameterQuery=true, List={50, 100, 200}, DefaultValue=100, Type="Number", IsParameterQueryRequired=true]` |
| `pRegion` | `Target region filter` | `"North" meta [IsParameterQuery=true, Type="Text", IsParameterQueryRequired=true]` |
