# Quan sát REA — Phase L Đợt 3 (Power BI Desktop 2.160.1151.0)

**Nguồn REA**: Schema PBIR chính thức trích từ `Microsoft.PowerBI.ClientResources.dll` (`build/l-out/rea/schemas/visualConfiguration_2.10.0__ExplorationV2Schema_.json`, `visualContainer_2.15.0__ExplorationV2Schema_.json`) và bằng chứng `docs/phase-v11-evidence/vm-v11a/QUAN-SAT.md`.

## 1. `VisualSyncGroup` (Sync Slicers)
- Nằm ở `visual.syncGroup` trong `visual.json`:
  - `groupName: String` *(bắt buộc)*
  - `fieldChanges: Bool`
  - `filterChanges: Bool`

## 2. `VisualLink` & `ActionButton` (10 nút preset)
- `visual.visualContainerObjects.visualLink[0].properties` gồm: `show`, `type`, `bookmark`, `drillthroughSection`, `navigationSection`, `webUrl`, `enabledTooltip`, `disabledTooltip`.
- `visual.objects.icon[0].properties.shapeType` (selector `id: "default"`):
  - `blank`, `rightArrow`, `reset`, `back`, `information`, `help`, `bookmark`, `applyAllSlicers`, `clearAllSlicers` (cùng `pageNavigator` / `bookmarkNavigator` là visual riêng).
- `visualLink.type` mặc định tương ứng: `Back` → `'Back'`, `Bookmark` → `'Bookmark'`, `Apply all slicers` → `'ApplyAllSlicers'`, `Clear all slicers` → `'ClearAllSlicers'`, `Reset` → `'Bookmark'` / reset trang [SUY ĐOÁN].

## 3. `Shape` (`tileShape` — 23 hình khối)
- `visual.objects.shape[0].properties.tileShape` (chuỗi M literal `'...'`) và `rotation[0].shapeAngle = "0L"`:
  - Nhóm chữ nhật (6): `rectangle`, `roundedRectangle`, `snipSingleCorner`, `snipTopCorners`, `roundSingleCorner`, `roundTopCorners`.
  - Nhóm cơ bản (11): `oval`, `pill`, `triangle`, `rightTriangle`, `parallelogram`, `trapezoid`, `pentagon`, `hexagon`, `octagon`, `heart`, `speechBubble`, `line`.
  - Nhóm mũi tên khối (6): `arrowRight`, `arrowLeft`, `arrowUp`, `arrowDown`, `pentagonArrow`, `chevronArrow`.
  *(Các tên `tileShape` chuẩn khớp ID trong `RibbonMenus.shapeSections` + kiểm chứng khi mở Desktop 2.160 ở Đợt 6; tên nào khác chuẩn Desktop ghi nhận kiểm chứng ở cổng Desktop.)*
