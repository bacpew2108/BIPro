# Đối chiếu Power BI Desktop — Phase K Đợt 3 (K1 + K5)

Ngày: 2026-11-29  
Phiên bản đối chiếu: **Power BI Desktop `2.160.1151.0`** trên máy ảo Parallels `Windows 11`.  
Cách làm: dòng lệnh thuần (`prlctl exec` + ADOMD/TMSL qua `msmdsrv` cục bộ, không bấm chuột trên VM). Tệp thử sinh từ `PhaseKDot3DesktopPBIXTests.swift` qua đúng chuỗi lệnh `QueryEditorState` → `closeAndApply` → `DocumentSaver.saveUntitled`.

## 1. Lỗi phát hiện và sửa ở cổng Desktop

| Phát hiện | Nguyên nhân | Sửa |
|---|---|---|
| Lượt 1 Desktop báo: *"A reference was found to a ColumnPermission object with ID 940 but that object cannot be found."* | `Annotation.ObjectType` cho `QueryGroup` ban đầu ghi `42`. Kiểm bằng reflection trên `Microsoft.AnalysisServices.Server.Tabular.dll` (`Microsoft.AnalysisServices.Tabular.ObjectType`) cho thấy **`42 = ColumnPermission`**, còn **`51 = QueryGroup`**. | Sửa `ObjectType = 51` ở `Sources/PBIXKit/ModelMetadata.swift` và `Sources/PBIXKit/Writing/MetadataWriter.swift`, kèm `ModelID` đọc từ `SELECT ID FROM Model ORDER BY ID LIMIT 1`. |
| Lượt 2 `T_FuzzyMerge` báo lỗi khi `refresh`: *"We only support text columns for fuzzy join operations. The column 'Vendor' is not of type text."* | Nguồn thử `#table({"Vendor", ...}, ...)` chưa có bước đổi kiểu `Vendor` sang `type text`. | Thêm bước `Changed Type` (`Vendor` → `text`) cho `Orders` và `Lookup` trong bài sinh `dot3.pbix`. |

## 2. Kết quả lượt 3 (chốt)

| Hạng mục kiểm | Kết quả |
|---|---|
| Mở `dot3.pbix` trong Power BI Desktop `2.160.1151.0` | **Đạt (0 lỗi)** |
| DMV `$SYSTEM.TMSCHEMA_QUERY_GROUPS` | Khớp 3/3 nhóm: `Staging` (`Description = "Main staging folder"`), `Staging\Raw`, `Functions` |
| DMV `$SYSTEM.TMSCHEMA_TABLES` | Khớp 7/7 bảng: `Orders` có `Description = "Bảng đơn hàng chính"`, `ExcludeFromModelRefresh = True`; 6 bảng còn lại `ExcludeFromModelRefresh = False` |
| DMV `$SYSTEM.TMSCHEMA_EXPRESSIONS` | Khớp 3/3: `fnBonus` (`QueryGroupID = Functions`), `PartA`, `PartB` |
| DMV `$SYSTEM.TMSCHEMA_PARTITIONS` | Khớp `QueryGroupID` (`Orders`/`RefOrders`/`T_FuzzyMerge` → `Staging\Raw`, `Lookup` → `Staging`) |
| So dữ liệu trước làm mới (`compare.py`) | **7/7 bảng khớp (`bảng lệch: 0`)** |
| Làm mới (`refresh`) từng bảng trong Desktop | **7/7 `OK`**: `Orders`, `RefOrders`, `Lookup`, `T_InvokeFn`, `T_FuzzyMerge`, `T_AppendNew`, `T_Examples` |
| So dữ liệu sau làm mới (`compare.py`) | **7/7 bảng khớp (`bảng lệch: 0`)** |

## 3. XCUITest trên macOS (`BI Pro.app` release, `codesign --verify --deep --strict` đạt)

- `UI-K3-001` (`PowerQueryTests.testQueryPropertiesAndManageDuplicateDelete`): **qua (1/1, 36 s)**
- `UI-K3-002` (`PowerQueryTests.testConditionalColumnAndGearReopen`): **qua (1/1, 37 s)**
- `UI-K3-003` (`PowerQueryTests.testColumnFromExamplesOpensAndCancels`): **qua (1/1, 28 s)**
- `PhaseJPowerQueryTests`: **4/5 qua** (`UI-J-010`, `UI-J-011` 6 tab vừa khít không cuộn ngang, `UI-J-013`). Ca `testDisabledItemsHaveTooltips` phát hiện nút vô hiệu lớn một dòng (`add.format`) bị hụt vùng hover tooltip ở giữa ô — đã vá `.background(Color.black.opacity(0.0001)).contentShape(Rectangle())` trong `Sources/BIPro/Query/Editor/QueryRibbonView.swift` (chờ rebuild lại sau khi phiên song song làm Đợt 2 biên dịch xong `Sources/MEngine/`).
