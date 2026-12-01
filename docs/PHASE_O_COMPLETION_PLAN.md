# Phase O: Hoàn thiện Toàn diện Ứng dụng — Đích `0.4 Beta`

Đối chiếu chuẩn Power BI Desktop `2.160.1151.0` bằng **REA** (`C:\ProgramFiles\WindowsApps\Microsoft.MicrosoftPowerBIDesktop_2.160.1151.0_x64__8wekyb3d8bbwe` và bộ cache REA cục bộ tại `build/l-out/rea/`, `build/visuals-rea/`), port trực tiếp sang native macOS (Swift 6 / SwiftUI / AppKit / Swift Charts / MapKit).

**Trạng thái:** Đã chốt kế hoạch & bộ đặc tả Spec Kit `specs/020-o-hoan-thien-04-beta/` (2026-11-30, chưa bắt đầu triển khai).

**Phạm vi phiên bản đã chốt:**
- Bản phát hành mục tiêu sau khi xong cả 4 nhóm là **`0.4 Beta`** (`0.4.0`), đóng gói ứng dụng `build/BI Pro.app` qua `zsh scripts/build-app.sh release` và kiểm `codesign --verify --deep --strict`.
- **Không làm đóng gói `.dmg`** (`scripts/build-dmg.sh` loại khỏi phạm vi).

---

## 1. Mục tiêu

Hoàn thiện toàn bộ các điểm còn khóa cục bộ, các thuộc tính định dạng chưa vẽ, độ sâu hiển thị của visual mới, định dạng tệp chuyên nghiệp (`.pbip` / `.pbit` / `.xlsx`), kết nối OData và chất lượng kỹ thuật nền để đạt mốc **`BI Pro 0.4 Beta`**:

1. **Mở khoá 100% tính năng cục bộ đã có backend nhưng UI còn bị khoá hoặc thiếu nối dây** (Phone tab, SQL Server tile, 4 callback lưu/chuyển đổi visual, bộ dữ liệu mẫu `Financials`, 2 nút Power Query `Run R/Python script`).
2. **Mở khoá các khu vực UI cục bộ quan trọng cần bổ sung logic** (`OptionsDialog` 4/22 → 13/22 mục, TMDL Preview Diff & New Script tab, Bookmark khôi phục bộ lọc/slicer khi `suppressData == false`, `Value.NativeQuery` có tham số, đổi tên bảng tính toán từ thanh công thức).
3. **Nâng độ sâu hiển thị & vệ sinh kỹ thuật** (vẽ thật 31 thuộc tính Format Pane `rendered: false`, Report Page Tooltip chạy DAX sống, nền Apple `MapKit` tuỳ chọn cho `AzureMapVisual`, Reference Labels & Mini Sparkline cho `CardVisual` v2, nâng cấp `.pbix` legacy `Report/Layout` → PBIR, dọn tệp chết & cảnh báo SwiftPM).
4. **Bổ sung định dạng & kết nối giá trị cao + Cổng kiểm thử toàn diện `0.4 Beta`** (`.pbip` folder, `.pbit` template, `OData.Feed`, `List.Generate`, xuất Excel `.xlsx` thuần Swift, chạy đủ toàn bộ ~3.000+ unit test, benchmark nặng, XCUITest và cổng Power BI Desktop `2.160.1151.0`).

---

## 2. Kiểm kê hiện trạng codebase & đối chiếu REA (2026-11-30)

Rà soát toàn bộ `Sources/`, `Tests/`, `docs/ui-test/COVERAGE.tsv` tại commit `92b1f0d`:

### 2.1. Hạng mục đã có sẵn (không làm trùng)
- **`DAXEngine`:** Đã có đủ Window functions (`WINDOW`, `OFFSET`, `INDEX` tại `Sources/DAXEngine/Functions/WindowFns.swift`) và Time Intelligence (`SAMEPERIODLASTYEAR`, `DATEADD`, `TOTALYTD`/`QTD`/`MTD`, `DATESBETWEEN` tại `Sources/DAXEngine/Functions/TimeIntel.swift`).
- **Visuals Catalog:** Đã hỗ trợ **58 loại visual** / lưới **42 ô** Visualizations + cổng Power BI Desktop `2.160.1151.0` đạt 0 lỗi (`92b1f0d`).
- **Connectors:** Đã có CSV, Excel, JSON, Parquet, SQLite, PostgreSQL, Folder, Web/REST, MySQL Protocol v10, SQL Server TDS 7.4 (`SourceKind.allCases.count == 10`).

### 2.2. Khoảng trống thực tế còn lại cần xử lý trong Phase O

| Nhóm | Hạng mục | Tệp hiện tại trong codebase | Ghi chú REA / Hiện trạng |
|---|---|---|---|
| **O1** | Nút Phone ở `PageTabs` | `Sources/BIPro/Report/ReportWorkspace.swift:217-226` | Đang `.disabled(true)` dù `MobileLayoutCanvas` đã chạy từ Phase L |
| **O1** | Thẻ SQL Server ở `AddDataPanel` | `Sources/BIPro/Report/AddDataPanel.swift:23-24, 45` | Đang có `disabledReason` dù `SQLServerSource` (TDS 7.4) đã hoàn chỉnh |
| **O1** | 4 callback lưu/đổi loại visual mới | `Sources/BIPro/Report/ReportCanvas.swift:390-416`, `LiveVisual.swift` | `Narrative` truyền `onSaveSpec: nil`; `Scorecard` & `ScriptVisual` chưa truyền `onSaveSpec`; `QnA` chưa truyền `onConvertToVisual` |
| **O1** | Bộ dữ liệu mẫu (`Financials`) | `AddDataPanel.swift:26-27`, `StartScreen.swift:62-71` | Đang khoá; REA xác nhận Desktop `2.160` ship `SampleData\Financial Sample.xlsx` (16 cột chuẩn) |
| **O1** | PQ `Run R script` & `Run Python script` | `Sources/BIPro/Query/Editor/PQRibbonCatalog.swift`, `COVERAGE.tsv:453-454` | 2 nút `disabled-by-design` cuối cùng của PQ Ribbon; chưa có hàm M `Python.Execute` / `R.Execute` |
| **O2** | `OptionsDialog` | `Sources/BIPro/Shell/OptionsDialog.swift:12-38` | Mới bật 4/22 mục; REA trích được bộ template cấu hình từ `Microsoft.PowerBI.Client.Windows.dll` → mở lên 13/22 |
| **O2** | TMDL `Preview Diff` & `New script` | `CodeActionBar.swift:234`, `QueryWorkspaces.swift:523` | Cả 2 nút đang `.disabled(true)` |
| **O2** | Bookmark khôi phục bộ lọc/slicer | `ReportInteraction.swift:296`, `ViewState.swift:34` | `suppressData == false` chưa lưu/khôi phục trạng thái `slicers` và `userFilters` |
| **O2** | `Value.NativeQuery` params & đổi tên bảng tính toán | `SourceFunctions.swift:248-258`, `CalculatedEditor.swift:123` | Đang báo lỗi khi có tham số / khi đổi vế trái công thức bảng tính toán |
| **O3** | 31 thuộc tính Format Pane `rendered: false` | `Sources/BIPro/Report/Edit/FormatCatalog.swift:118-351` | Đã đọc/ghi PBIR nhưng chưa vẽ thực trên `VisualFrame`, `CartesianChart`, `MatrixVisual`; `actionButton` đang `addable: false` |
| **O3** | Chiều sâu 3 visual mới | `ReportPageTooltip.swift`, `AzureMapVisual.swift`, `CardVisual.swift` | Tooltip đang hiển thị bản tóm tắt chưa chạy DAX lọc sống; Azure Map chưa có nền `MapKit` tuỳ chọn; Card v2 chưa có Reference Labels & Mini Sparkline |
| **O3** | Nâng cấp `.pbix` legacy → PBIR | `Sources/BIPro/DocumentState.swift`, `Sources/PBIXKit/Writing/` | Tệp có `Report/Layout` cũ đang chỉ xem/giới hạn chỉnh sửa, chưa có luồng nâng cấp sang `Report/definition/**` |
| **O3** | Dọn kỹ thuật cuối | `Sources/BIPro/Query/QueryToolbar.swift`, `Package.swift`, `COVERAGE.tsv` | Mã chết `QueryToolbar.swift` (+ 2 dòng exempt) và cảnh báo SwiftPM chưa khai báo `usa.states.topo.json` |
| **O4** | Định dạng `.pbip` & `.pbit` | `Sources/PBIXKit/`, `BackstageView.swift`, `DocumentState.swift` | Backstage Import `.pbit` đang khoá; chưa có reader/writer thư mục `.pbip` |
| **O4** | `OData.Feed`, `List.Generate`, Xuất `.xlsx` | `Sources/Connectors/`, `Sources/MEngine/`, `Sources/BIPro/Export/` | Chưa hỗ trợ OData v3/v4, phân trang vòng lặp `List.Generate` và xuất OOXML `.xlsx` |

---

## 3. Lộ trình 4 Nhóm

Chi tiết đầu việc ở [PHASE_O_TASKS.md](PHASE_O_TASKS.md) và đặc tả kỹ thuật ở `specs/020-o-hoan-thien-04-beta/`.

| Nhóm | Trọng tâm | Khối lượng | Rủi ro |
|---|---|---|---|
| **Nhóm 1 (O1)** | Mở khoá Quick Wins & Nối dây Backend (Phone tab, SQL Server tile, 4 callback visual, Financials Sample, PQ `Run R/Python script`) | 5 hạng mục | Thấp |
| **Nhóm 2 (O2)** | Mở khoá UI & Logic (`OptionsDialog` 13/22 + AutoRecovery, TMDL Diff & Script tab, Bookmark Filter/Slicer Restore, `Value.NativeQuery` params + đổi tên bảng tính toán) | 4 hạng mục | Trung bình |
| **Nhóm 3 (O3)** | Độ sâu Hiển thị & Vệ sinh Kỹ thuật (31 Format Props vẽ thật, Live DAX Report Page Tooltip, Apple `MapKit` cho Azure Map, Card v2 Reference Labels & Mini Sparkline, Legacy → PBIR, dọn mã chết/warning) | 4 hạng mục | Trung bình |
| **Nhóm 4 (O4)** | Định dạng & Kết nối Mới + Cổng `0.4 Beta` (`.pbip`, `.pbit`, `OData.Feed`, `List.Generate`, `.xlsx` export, full test + benchmark + XCUITest + VM Gate + `BI Pro.app` **`0.4 Beta`**) | 3 hạng mục | Trung bình |

---

## 4. Phần cố ý giữ ngoài phạm vi

- **Dịch vụ đám mây / Microsoft Fabric / Windows-only:** `OneLake`, `Publish`, `Share`, `Copilot`, `Power Apps`, `Power Automate`, `Cross-report drillthrough`, `Shared files from Service`, `DirectQuery cloud/updates/usageData` trong `OptionsDialog` (giữ trạng thái vô hiệu kèm tooltip giải thích rõ).
- **Đóng gói phát hành `.dmg` & nâng bản `1.0.0`:** Người dùng chốt **bỏ phần `.dmg`** và giữ bản **`0.4 Beta`** (`0.4.0`) để kiểm thử thực tế trước khi lên `1.0.0`.

---

## 5. Luật kỹ thuật xuyên suốt

- **100% Native macOS** (Swift 6 / SwiftUI / AppKit / Swift Charts / MapKit / CryptoKit / Foundation XMLParser), **0 thư viện ngoài**.
- **Quan sát Power BI Desktop `2.160.1151.0` trước qua REA:** Mọi chi tiết chưa quan sát ghi `[SUY ĐOÁN]` và xác minh trước khi code từng nhóm; lưu bằng chứng vào `docs/phase-o-evidence/nhom<1..4>/QUAN-SAT.md`.
- **Bảo mật & an toàn cục bộ:**
  - `Python.Execute`, `R.Execute` và `ScriptVisualRunner` bắt buộc **opt-in tin cậy rõ ràng**, chạy trong thư mục tạm cô lập với timeout cứng 15 giây, không bao giờ tự chạy mã nhúng khi vừa mở tệp `.pbix`/`.pbip`.
  - Không ghi mật khẩu/token/CryptKey vào `AppPreferences`, `AutoRecovery`, `.pbit` hay `.pbip`.
- **Giao diện & kiểm chuẩn:** Song ngữ Việt/Anh (`bi()`/`biN()`), Light/Dark Mode, màu nhấn chàm BI Pro `#5B4BDB` (Dark `#9A8EFF`), 0 vi phạm `HoverCoverageTests`, 0 mục `pending` trong `docs/ui-test/COVERAGE.tsv`, 0 cảnh báo Swift 6 và 0 cảnh báo SwiftPM, mọi điều khiển mới gắn `AXID` chuẩn `bipro.*`.
- **An toàn mã nguồn:** Không `try!`, không `fatalError`, không truy cập chỉ mục chưa kiểm biên; không commit/push khi chưa có yêu cầu trực tiếp; không tự ý chạy XCUITest khi chưa được người dùng cho phép.
