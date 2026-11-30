# Đối chiếu Power BI Desktop `2.160.1151.0` — Phase K Đợt 2 (`K3 + K4`)

- **Ngày chạy:** 2026-11-29
- **Phiên bản Desktop trên VM:** `2.160.1151.0` (`Windows 11`, múi giờ `SE Asia Standard Time`)
- **Tệp sinh từ BI Pro:** `build/k-out/dot2/desktop/dot2.pbix` (bởi `Tests/BIProTests/PhaseK/PhaseKDot2DesktopPBIXTests.swift`)
- **Kịch bản đối chiếu:** `build/k-out/dot2/desktop/verify-dot2.ps1` + `docs/phase-k-evidence/dot1/lead/desktop/dot1.ps1` + `compare.py`

## Phạm vi 8 bảng kiểm chứng

| Bảng | Tính năng Đợt 2 kiểm chứng | Trước làm mới | Làm mới Desktop | Sau làm mới |
|---|---|---|---|---|
| `T_Temporal` | **K4-01:** `Time`, `Duration`, `DateTimeZone` (+07:00 & +00:00), `null` | Khớp | OK | Khớp |
| `T_K3_Text` | **K3-02, K3-04, K3-05, K3-07:** Add Prefix, Add Suffix, Add Format (`UPPERCASE`), Merge Columns (Add), Split by Delimiter (Columns), Index Custom (`10, 5`) | Khớp | OK | Khớp |
| `T_K3_SplitRows` | **K3-05:** Split by Delimiter into Rows (`Serialized.Text = true` + `ExpandListColumn` + `Changed Type`) | Khớp | OK | Khớp |
| `T_K3_GroupAllRows` | **K3-06:** Group By (`Count Rows` + `All Rows` mang schema nguồn) + `ExpandColumn` | Khớp | OK | Khớp |
| `T_K3_Transpose` | **K3-01:** `Table.Transpose` + `Promote Headers` | Khớp | OK | Khớp |
| `T_K3_Parse` | **K3-03:** `Json.Document` + `Xml.Tables` (cả lá đơn `<r><a>hello</a></r>` và thẻ lặp `<r><a>1</a><a>2</a></r>`) | Khớp | OK | Khớp |
| `T_K4_Numbers` | **K4-02, K4-03:** 27 cột Standard, Scientific, Trigonometry, Rounding, Information, Statistics (nhiều cột) | Khớp | OK | Khớp |
| `T_K4_TemporalOps` | **K4-04, K4-05, K4-06:** 17 cột Date (`DaysInMonth`, `StartOfYear`, `EndOfQuarter`, `WeekOfYear`, `DayOfYear`, `DayOfWeek`), Time (`Hour`, `Minute`, `Second`, `StartOfHour`), Duration (`Days`, `TotalHours`, `Multiply`) | Khớp | OK | Khớp |

**Tổng kết `compare.py`:** `bảng lệch: 0` trước làm mới, `bảng lệch: 0` sau làm mới (8/8 bảng khớp 100%).

## Đối chiếu DMV `TMSCHEMA_COLUMNS` cho `K4-01` (`T_Temporal`)

Khớp nguyên văn trước và sau khi làm mới trong Power BI Desktop `2.160.1151.0`:

| Cột | `ExplicitDataType` | `FormatString` |
|---|---|---|
| `ID` | `6` (`Int64`) | `0` |
| `T` | `9` (`DateTime`) | `Long Time` |
| `Span` | `8` (`Double`) | *(trống / null)* |
| `Z` | `9` (`DateTime`) | `General Date` |

## Lỗi thật phát hiện và đã vá nhờ chạy Desktop

1. **Stack overflow (SIGBUS) trên chuỗi nhiều bước khi `Close & Apply` (`Sources/MEngine/Preview.swift`):** `T_K4_Numbers` có 23 bước liên tiếp làm `StepCache.replay` đệ quy tràn ngăn xếp 512 KB của luồng cooperative. Đã sửa `replay` tính lặp O(1) cho tiền tố tuần tự sạch và giữ fallback lazy cho truy vấn phi tuần tự.
2. **Schema `Xml.Tables` cho phần tử lá đơn (`Sources/MEngine/Library/Xml.swift`):** Desktop làm phẳng `<r><a>hello</a></r>` thành bảng 1 dòng `table({"a"}) {{"hello"}}` (khác dạng `(Name, Table)` của thẻ lặp `<r><a>1</a><a>2</a></r>`). Đã cập nhật `MXml.tables` khớp cả hai dạng và kiểm chứng lại đạt 8/8 (`bảng lệch: 0`).
