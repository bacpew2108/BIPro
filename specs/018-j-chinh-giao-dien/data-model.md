# Data model: Phase J

Phase J chủ yếu là giao diện; dữ liệu mới nhỏ. Không đổi định dạng `.pbix` ngoài khối viền của visual mới.

## 1. Visual border (lưu trong tệp)

Khối trong `visual.json` (PBIR) của visual mới tạo, đường dẫn `visual.visualContainerObjects.border[0].properties`:

| Khoá | Giá trị | Ghi chú |
|---|---|---|
| `show` | `{"expr":{"Literal":{"Value":"true"}}}` | bật |
| `color` | `{"solid":{"color":{"expr":{"Literal":{"Value":"'#B3B3B3'"}}}}}` | xám; khớp Desktop (cổng VM 2026-11-26) |
| `radius` | `{"expr":{"Literal":{"Value":"8D"}}}` | bo 8 px; Desktop bo 8 px khi thiếu khoá này, BI Pro vẽ 0, nên ghi hẳn |

- Áp dụng: mọi `visualType` trong `VisualTypes.supported` trừ `textbox`, `shape`, `image`, `actionButton`, `pageNavigator`, `bookmarkNavigator`.
- Không áp dụng cho visual có sẵn khi mở tệp, visual dán/nhân bản (giữ nguyên khối của nguồn).
- Bộ đọc hiện có (`ReportCanvas` VisualContainerChrome) đọc `border.show/color/width/radius`; Format pane sửa được qua `LayoutEditor+Format`.

## 2. Trạng thái tạm trong `DocumentState` (không lưu tệp)

| Trường | Kiểu | Ý nghĩa |
|---|---|---|
| `needDataBannerDismissed` | `Bool` | người dùng đã bấm ✕ dải "Cần dữ liệu để dựng visual"; đặt lại khi mở tệp khác |
| `windowSize` | `CGSize` | cỡ nội dung cửa sổ chính, để tính cỡ Power Query Editor (90%) |

Điều kiện hiển thị:

- `AddDataPanel.isShown` = `getDataBlocker == nil && userTables.isEmpty && page.visuals.isEmpty`
- `NeedDataBanner.isShown` = `getDataBlocker == nil && userTables.isEmpty && !page.visuals.isEmpty && !needDataBannerDismissed`

## 3. Ribbon Power Query (khai báo)

```
PQRibbonTab   = home | transform | addColumn | view | tools | help
PQRibbonGroup = (tab, id, title vi/en, items: [PQRibbonItem])
PQRibbonItem  = (id: String, title vi/en, symbol, size: large | small,
                 hasMenu: Bool, command: QueryRibbonCommand? | ViewToggle? | SheetAction?,
                 disabledReason: Bilingual?)        // command == nil ⇒ disabledReason bắt buộc
```

Quy tắc:

- Thứ tự tab/nhóm/mục theo mục "Quan sát Power BI" của spec (6 ảnh). Mục có `command` = nút BI Pro đã có; menu `⌄` mở danh sách lệnh BI Pro cùng họ (ví dụ Split Column ⌄ → By Delimiter, By Number of Characters).
- Mọi `QueryRibbonCommand` hiện có PHẢI có ít nhất một chỗ trên Ribbon mới (test `PQRibbonCatalogTests`: tập lệnh trên Ribbon ⊇ `QueryRibbonCommand.allCases` trừ danh sách ngoại lệ có lý do).
- Lệnh BI Pro có mà Power BI không đặt ở Ribbon (ví dụ `removeDuplicates`, `filterEquals`) đặt vào menu của nút gần nghĩa nhất (Remove Rows ⌄, …) và ghi trong bảng ánh xạ ở tasks.
- `disabledReason` mẫu: "BI Pro chưa hỗ trợ chẩn đoán truy vấn" / "Query diagnostics are not yet supported in BI Pro"; nhóm Help/Community: "BI Pro không mở trang web Microsoft" / "BI Pro doesn't open Microsoft web pages".

## 4. Sơ đồ quan hệ

```
DiagramRoute(from: CGRect cardA, rowY: CGFloat, to: CGRect cardB, rowY: CGFloat,
             trunkX: CGFloat?) -> [CGPoint]         // hàm thuần, các điểm gấp khúc vuông góc
DiagramEndMarker = one (|) | many (o<)
DiagramLineState = normal | hovered | selected       // hovered/selected: màu nhấn 2 pt + nhãn "1"/"0..*"
```

- `cardinality` của quan hệ (`ManyToOne`, `OneToOne`, `ManyToMany`…) ánh xạ ra marker hai đầu; `crossFilteringBehavior == 2` ⇒ huy hiệu `⇄` giữa trục.
- Kiểu dữ liệu hiển thị: tên TMDL của cột (`int64`, `double`, `decimal`, `string`, `dateTime`, `boolean`, `binary`).
