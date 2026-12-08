# Data Model: Hoàn thiện Phase P (022)

## PBIVizPackage (PBIXKit, mở rộng)

| Trường | Kiểu | Ghi chú |
|---|---|---|
| guid, name, displayName, version, author | String | từ `visual` / `author` |
| apiVersion | String | `resources/<guid>.pbiviz.json` |
| javascript, css, iconBase64 | String | `content` |
| capabilities | `PBIVizCapabilities` | mới |
| rawPbivizJSON | Data | byte gốc `resources/<guid>.pbiviz.json`, ghi lại nguyên byte (SC-004) |
| packageJSON | Data | `package.json` (ghi lại dạng gọn như Desktop) |

**Kiểm hợp lệ:** là ZIP; có đúng một `*.pbiviz.json`; `visual.guid` không rỗng, chỉ gồm chữ/số (dùng làm tên thư mục); `content.js` không rỗng.

## PBIVizCapabilities (mới)

- `dataRoles: [PBIVizDataRole]` — `name`, `displayName`, `kind` (`Grouping` | `Measure` | `GroupingOrMeasure`), `description?`.
- `dataViewMappings: [PBIVizMapping]` — `kind` (`categorical` | `single` | `table` | `matrix` | `unknown`), `categoryRoles: [String]` (từ `categories.for.in` / `bind.to`), `valueRoles: [String]` (từ `values.select[].bind.to` / `values.for.in` / `single.role` / `table.rows.select|for`), `conditions` (giới hạn `max` theo vai trò).
- `objects` giữ dạng JSON thô (chưa làm pane Format cho custom visual).

## CustomVisualRegistry (BIPro, trong `Workspace`)

- `packages: [guid: PBIVizPackage]` — gói nhúng đọc từ tệp + gói nhập trong phiên.
- `publicGUIDs: Set<String>` — `publicCustomVisuals` (AppSource) không có gói → khung giữ chỗ.
- Quan hệ: `ReportVisual.type == guid` ⇒ visual tuỳ biến.

## PBIVizTrustStore (mở rộng)

- Lưu `trustedGUIDs: Set<String>` trong `UserDefaults` (theo máy), không ghi vào tệp báo cáo.
- `AppPreferences.skipCustomVisualCaution: Bool` ("Không hiện lại hộp này").

## PBIPProject (PBIXKit, thay `PBIPDocument`)

| Trường | Ghi chú |
|---|---|
| name | tên `<X>` |
| rootURL, pbipURL | thư mục gốc, tệp `.pbip` |
| manifest | `PBIPManifest` (không `$schema`) |
| reportFiles: [relPath: Data] | trong `<X>.Report/` (gồm `CustomVisuals/**`, `StaticResources/**`), trừ `.pbi/`, `.platform`, `definition.pbir` |
| tmdlFiles: [relPath: String] | trong `<X>.SemanticModel/definition/` |
| cacheABF: Data? | `<X>.SemanticModel/.pbi/cache.abf` |
| reportPlatform, modelPlatform | `PlatformFile` (`displayName`, `logicalId`) |
| unmanaged: [relPath] | tệp giữ nguyên khi ghi (`.pbi/*`, `diagramLayout.json`, …) |

**Trạng thái gắn dự án (DocumentState):** `pbipProjectURL`, `pbipFingerprint` (đường dẫn → kích thước/mtime/hash sau lần ghi gần nhất), `pbipHasExternalChanges`.

Chuyển trạng thái: `Mở .pbip` → gắn → (`⌘S` → ghi + chụp vân tay) / (sự kiện FSEvents + vân tay khác → banner) → `Áp dụng` → (có thay đổi chưa lưu? hỏi) → tải lại tại chỗ → gắn lại.

## PBITParameterSpec (mở rộng)

| Trường | Kiểu | Nguồn |
|---|---|---|
| name, description | String | `expressions[].name`, `.description` |
| type | `MParamType` (`text`, `number`, `decimal`, `date`, `dateTime`, `dateTimeZone`, `time`, `duration`, `logical`, `binary`, `any`) | `meta Type=` |
| isRequired | Bool | `IsParameterQueryRequired` |
| defaultValue | String? | `DefaultValue` (không lấy `null` trước `meta`) |
| allowedValues | [String]? | `List={…}` |

**Kiểm hợp lệ khi Load:** bắt buộc mà trống → chặn; giá trị không đổi được sang `type` → chặn và chỉ ra tham số.

## ModelDefinition (BIPro, mới)

- `tables: [TableDef]` — `name`, `isHidden`, `columns: [ColumnDef(name, dataType, sourceColumn?, formatString?, isHidden, expression?)]`, `measures: [MeasureDef(name, expression, formatString?, displayFolder?)]`, `partition: .m(String) | .dax(String) | .none`, `isAutoDateTable`.
- `relationships: [RelDef(fromTable, fromColumn, toTable, toColumn, isActive, crossFilter, joinOnDateBehavior?)]`.
- `expressions: [ExprDef(name, expression, description?, isParameter)]`.
- `annotations: [name: value]` (gồm `__PBI_TimeIntelligenceEnabled`).
- Nguồn: `init(tomJSON:)` (DataModelSchema `.pbit`) và `init(tmdl:)` (`TMDLModel` + `otherDocuments` cho `expression`, `model`).
