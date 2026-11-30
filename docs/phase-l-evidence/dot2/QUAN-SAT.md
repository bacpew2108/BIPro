# Quan sát REA — Phase L Đợt 2 (Power BI Desktop 2.160.1151.0)

**Nguồn REA**: Schema PBIR chính thức trích từ `Microsoft.PowerBI.ClientResources.dll` (`build/l-out/rea/schemas/page_2.1.0__ExplorationV2Schema_.json`, `report_3.4.0__ExplorationV2Schema_.json`).

## 1. Page size (`page_2.1.0`)
- Thuộc tính gốc trên `page.json`: `width` (Int), `height` (Int), `displayOption` (`"FitToPage"` | `"FitToWidth"` | `"ActualSize"`).
- Preset chuẩn Desktop:
  - `16:9` → `1280 × 720`
  - `4:3` → `960 × 720`
  - `Letter` → `816 × 1056`
  - `Tooltip` → `320 × 240`
  - `Custom` → nhập tự do `W × H` (giới hạn an toàn `120…4096`).

## 2. Page background & Wallpaper (`PageFormattingObjects` + `Background`)
- Trích nguyên văn từ `page_2.1.0__ExplorationV2Schema_.json`:
  - `objects.background[0].properties`: `color`, `image`, `transparency` (`0D`…`100D`)
  - `objects.outspace[0].properties` (**Wallpaper**): dùng chung schema `Background` (`color`, `image`, `transparency`).

## 3. Theme Collection (`report_3.4.0`)
- `themeCollection`: gồm `baseTheme` và `customTheme` (`ThemeMetadata`), file JSON chủ đề nằm trong `StaticResources/RegisteredResources/` và khai báo các khoá: `name`, `dataColors` (8 hex), `background`, `foreground`, `tableAccent`, `textClasses` (`callout`, `title`, `header`, `label`), `visualStyles`.
