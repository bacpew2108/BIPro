# Phase K: công việc chi tiết và phân công

Phạm vi và lý do ở [PHASE_K_PQ_PLAN.md](PHASE_K_PQ_PLAN.md). Quy tắc chung cho worker ở [tasks/k-common.md](tasks/k-common.md). Quyền sửa tệp ở [phase-k-ownership.tsv](phase-k-ownership.tsv). Prompt ở [tasks/k-prompts.md](tasks/k-prompts.md).

## Cách chia

| Vai | Ai | Phần |
|---|---|---|
| W0 | Codex, chạy một mình đầu mỗi đợt | Quan sát Desktop cho cả đợt; hợp đồng: kiểu, case, chữ ký, stub |
| A | Codex | Engine M, trạng thái editor, ghi PBIX |
| B | Antigravity | Giao diện editor, hộp thoại, sổ phủ UI |

Mỗi đợt: W0 → ghép vào `main` → A song song B → lead review, ghép, chạy UI test → đối chiếu trên Power BI Desktop → sửa sai lệch → đợt sau. Người dùng tự chạy và trò chuyện với worker. Máy ảo dùng theo [tasks/k-vm.md](tasks/k-vm.md).

| Đợt | Lát | Nút Ribbon bật |
|---|---|---|
| 1 | K0 Nền + K2 Lưới | 1 |
| 2 | K3 Bảng, cột, văn bản + K4 Số, ngày, giờ | 26 |
| 3 | K1 Truy vấn và bước + K5 Cột nâng cao, hàm | 5 |
| 4 | K6 Tham số, nguồn + K7 Soạn M, hồ sơ, chẩn đoán | 12 |

Tên mã dưới đây (hàm M, tên bước) là gợi ý theo tài liệu công khai, **[SUY ĐOÁN]** tới khi quan sát trên Desktop xác nhận.

---

## Đợt 1: K0 + K2

### Hợp đồng W0

```swift
// Sources/MEngine/StepFactory.swift
public enum FilterOperator: String, Sendable, Equatable, CaseIterable {
    case equals, notEquals, greaterThan, greaterThanOrEqual, lessThan, lessThanOrEqual
    case beginsWith, notBeginsWith, endsWith, notEndsWith, contains, notContains
}
public enum FilterJoin: Sendable, Equatable { case and, or }
public struct FilterClause: Sendable, Equatable {
    public var op: FilterOperator
    public var value: MLiteral
    public var column: String?
    public var join: FilterJoin?
    public init(op: FilterOperator, value: MLiteral, column: String? = nil, join: FilterJoin? = nil)
}
// case mới của StepCommand
case filterRows(column: String, clauses: [FilterClause], join: FilterJoin)
case excludeValues(column: String, values: [MLiteral])
case removeEmpty(column: String)
case drillDown(column: String, row: Int?)   // row từ 0, nil lấy cả cột

// Sources/BIPro/Query/QueryEditorState.swift
// case mới của StepCommandOutcome, chỉ phát sinh sau khi A cài Drill Down
case needsNavigationConfirmation
// B dùng confirmNavigation khi người dùng bấm Continue ở hộp Navigation Step.
@discardableResult public func perform(_ command: StepCommand, confirmInsert: Bool = false,
                                       confirmNavigation: Bool = false) -> StepCommandOutcome

// Sources/BIPro/Query/QueryEditorState+PhaseK.swift
public enum StepEditability: Equatable, Sendable { case editable, locked(reason: String) }
public struct DistinctValues: Sendable, Equatable {
    public let values: [StoredValue]
    public let isComplete: Bool
    public init(values: [StoredValue], isComplete: Bool)
}
extension QueryEditorState {
    public func stepEditability(at index: Int) -> StepEditability   // stub: khoá và báo lý do như hiện nay
    @discardableResult public func addQueryFromDrillDown(column: String, row: Int?) -> String?   // stub: trả lý do
    public func distinctValues(column: String, limit: Int) async -> DistinctValues?   // stub: nil
}
```

- **Filter Rows.** Basic dùng `column` và `join` cấp lệnh. Advanced cho đổi cột và And/Or ở từng dòng, nên `FilterClause.column` và `FilterClause.join` ghi đè giá trị cấp lệnh khi có. Bỏ qua join ở dòng đầu. Giữ thứ tự dòng và toán tử trong biểu thức M. Desktop sinh `each [Qty] >= 0 and [Qty] <= 3 or [Label] = "beta"`. [Quan sát Advanced](phase-k-evidence/dot1/QUAN-SAT.md#k2--lọc-nhanh-danh-sách-giá-trị-và-hộp-filter-rows)
- **Drill Down.** Desktop mở `Navigation Step` khi còn bước sau. A trả `.needsNavigationConfirmation` và chỉ thay các bước sau khi `confirmNavigation: true`. B dùng Continue/Cancel cho hộp này. `addQueryFromDrillDown` trả nil khi tạo được truy vấn từ bản sao các bước tới bước chọn, hoặc lý do nếu thất bại. Bước điều hướng ô lấy tên binding từ cột, nhãn UI `Navigation`. [Quan sát Drill Down](phase-k-evidence/dot1/QUAN-SAT.md#k2--drill-down-và-add-as-new-query)
- **Stub.** `StepFactory.steps(for:after:existingNames:currentQuery:)` trả `[]` cho lệnh mới. `perform` trả lý do “chưa cài” khi bộ sinh không có bước, giữ nguyên truy vấn và lịch sử. `stepEditability` báo khoá nếu không có bước; với chỉ số hợp lệ, dùng lý do khoá hiện hành. `distinctValues` đọc cột ở bước được chọn, `limit` là số giá trị phân biệt tối đa, `isComplete` cho biết đã đọc đủ danh sách. A chịu trách nhiệm bỏ kết quả đã lỗi thời khi huỷ hoặc đổi bước.

### A (Codex)

| ID | Việc | Xong khi |
|---|---|---|
| K1R-A01 | Kiểm kê hàm M dùng trong `partitionQueries` và `expressionBodies` của mọi PBIX mẫu (`docs/**/*.pbix`, Nhom6 chỉ đọc). Ghi `docs/phase-k-evidence/dot1/a/m-functions.md`: hàm đã có, còn thiếu | Danh sách do test sinh ra, chạy lại được |
| K1R-A02 | Cài các hàm thiếu ở A01 | Mỗi hàm có test giá trị viết tay và ca lỗi; `observed: false` kèm `[SUY ĐOÁN]` |
| K1R-A03 | Tham số truy vấn (`IsParameterQuery`) có trong môi trường xem trước và Apply, vẫn ẩn khỏi danh sách, M giữ nguyên byte khi lưu | Test đỏ trước: truy vấn dùng tham số chạy lại được; tham số tham chiếu tham số khác cũng chạy |
| K1R-A04 | Gỡ khoá bước. Đổi tên bước và thêm sau bước cuối: vẫn dùng bảng đã lưu. Sửa, xoá, đổi chỗ, chèn trong phần đọc từ file: truy vấn chuyển sang chạy từ M. Nguồn không đọc được: xem trước báo lý do, Apply bị từ chối, mô hình giữ nguyên, Undo trả lại bảng đã lưu. Phần đầu dùng hàm chưa hỗ trợ (kiểm tĩnh trên AST): `.locked` nêu tên hàm | Test: tạo PBIX nguồn CSV trong thư mục tạm, lưu, mở lại, sửa và xoá bước, Apply, lưu, mở lại; ca thiếu tệp nguồn; ca hàm lạ. Test cũ về khoá được sửa theo luật mới và liệt kê trong báo cáo |
| K1R-A05 | `filterRows`, `excludeValues`, `removeEmpty` sinh M theo quan sát. Advanced dùng cột và And/Or theo từng mệnh đề. Exclude qua danh sách dùng `each ([c] <> v1 and [c] <> v2)`. Remove Empty so cả `null` và chuỗi rỗng trên Text, Number, Date. | Test M nguyên văn và kết quả cho từng toán tử, kiểu text, số, ngày, null, ô lỗi và Advanced nhiều cột |
| K1R-A06 | `drillDown` và `addQueryFromDrillDown` sinh `Prev[c]`, `Prev{row}[c]`. Drill Down ở bước giữa thay phần sau khi xác nhận Navigation Step. Add as New Query sao chép phần đến bước chọn. Xem trước giá trị đơn và danh sách. | Test state cho xác nhận, truy vấn mới giữ nguyên truy vấn gốc, Undo được |
| K1R-A07 | `distinctValues` trên dữ liệu đầy đủ, ngoài luồng chính, huỷ được, giới hạn `limit` | Test bảng 100.000 dòng; `isComplete` đúng |
| K1R-A08 | `Table.TransformColumnTypes` và `StepFactory` đủ mọi `MColumnType` (fixed decimal, percentage, time, datetimezone, duration, binary) | Test chuyển đổi và lỗi từng ô cho mỗi kiểu |

### B (Antigravity)

| ID | Việc | Xong khi |
|---|---|---|
| K1R-B01 | Advanced Editor kiểm cú pháp khi đang gõ (trễ ngắn), báo dòng và cột; chỉ hiện "Không có lỗi cú pháp" khi đúng | Test model: đúng, sai, rỗng |
| K1R-B02 | Cột đang chọn: đổi truy vấn, bước, tên cột thì bỏ cột không còn; không còn cột nào thì chọn cột đầu | Test đỏ trước cho logic chọn tách khỏi View |
| K1R-B03 | ⌘Z, ⇧⌘Z chạy khi khung Query Settings đóng; không cướp undo của ô nhập | Ca XCUITest viết sẵn |
| K1R-B04 | Applied Steps và thanh công thức dùng `stepEditability`; tooltip nêu lý do | Không còn đọc `lockedStepCount` trong `Editor/` |
| K2-B01 | Menu chuột phải tiêu đề cột (một và nhiều cột): Copy, Remove, Remove Other Columns, Duplicate, Remove Duplicates, Remove Errors, Change Type, Transform, Replace Values, Replace Errors, Split, Group By, Fill, Unpivot (3), Rename, Move, Drill Down, Add as New Query | Menu khai báo bằng dữ liệu, test từng mục ra đúng lệnh |
| K2-B02 | Menu ô: Copy, bộ lọc Text/Number/Date theo giá trị ô, Replace Values, Drill Down, Add as New Query. Ô lỗi dùng cùng năm mục như Desktop; Remove/Replace Errors nằm ở menu tiêu đề cột (K2-B01) | Như trên |
| K2-B03 | Nút góc bảng: Promote Headers, Custom Column, Index, Choose Columns, Keep/Remove Rows, Merge, Append, Copy bảng | Như trên |
| K2-B04 | Bấm biểu tượng kiểu mở menu; Data Type đủ mọi kiểu ở Home, Transform và menu cột; Using Locale đủ kiểu | Test lệnh → `MColumnType` |
| K2-B05 | Chọn cột: bấm, ⌘ bật tắt, ⇧ chọn khoảng; phím Delete xoá cột; ⌘C chép TSV | Test model chọn; ca XCUITest |
| K2-B06 | Kéo đổi thứ tự cột (`reorderColumns`), kéo mép đổi rộng, bấm đúp tự khít | Cuộn bảng 1.000 dòng × 30 cột không chậm hơn (đo bằng `QueryEditorPerformanceTests`) |
| K2-B07 | View ▸ Go to Column: hộp tìm cột, cuộn tới và chọn | Nút bật, vào sổ phủ |
| K2-B08 | Hộp lọc ở mũi tên cột: sắp xếp, xoá lọc, ô tìm, Remove Empty, báo danh sách chưa đủ và Load more (`distinctValues`). Desktop phân biệt preview chưa đủ hàng với giới hạn 1.000 giá trị phân biệt. | Test model: tìm, chọn hết, bỏ ít giá trị sinh `excludeValues`, Load more đọc giá trị ngoài preview |
| K2-B09 | Hộp Text/Number/Date Filters cơ bản và nâng cao → `filterRows`. Advanced có cột và And/Or theo từng dòng. | Test model; ảnh PNG |

---

## Đợt 2: K3 + K4

### Hợp đồng W0

`StepCommand` thêm: transpose, countRows, detectType, convertToList, mergeColumns (dấu, tên, thêm cột hay thay), parse (JSON, XML), addPrefix, addSuffix, splitByDelimiter có vị trí (trái nhất, phải nhất, mỗi lần), kiểu nháy và tách thành dòng, `GroupOperation.allRows`, phép số (một cột với hằng, nhiều cột, thống kê cả cột), trích xuất date/time/duration; mỗi lệnh có biến thể Add Column. W0 ghi chữ ký vào `docs/phase-k-contracts/dot-2.md`.

### A (Codex)

| ID | Việc | Xong khi |
|---|---|---|
| K3-A01 | Transpose, Count Rows, Convert to List, Detect Data Type (sinh `TransformColumnTypes` theo kiểu dò được) | M và giá trị đúng; kết quả không phải bảng vẫn xem trước được |
| K3-A02 | Merge Columns; Parse JSON, XML (`XMLParser` của Foundation) | Gồm null, ô lỗi, JSON hỏng |
| K3-A03 | Add Prefix/Suffix; Split đủ tuỳ chọn; Group By All Rows; Index tuỳ chỉnh | Cột lồng của All Rows mở rộng được |
| K3-A04 | Hàm M cho A01–A03 | Test từng hàm |
| K4-A01 | Statistics (sum, min, max, median, average, standard deviation, count, count distinct); Standard (cộng, trừ, nhân, chia, chia nguyên, modulo, percentage, percent of); Scientific; Trigonometry; Rounding; Information | Mỗi phép: M ở Transform và Add Column, giá trị biên (0, âm, null, lỗi, chia 0) |
| K4-A02 | Date còn thiếu (age, date only, đầu/cuối năm và quý, tuần, ngày trong năm, ngày sớm/muộn nhất); Time; Duration | Như trên, theo en-US |
| K4-A03 | `Number.*`, `Date.*`, `DateTime.*`, `Time.*`, `Duration.*`, `List.*` cần cho K4 | Test từng hàm; không trùng tên trong registry |
| K4-A04 | Time, Duration, DateTimeZone đi từ preview tới mô hình và lưu PBIX, mở lại giữ giá trị và định dạng | Test lưu, mở lại; file mẫu cho Desktop |

### B (Antigravity)

| ID | Việc | Xong khi |
|---|---|---|
| K3-B01 | Bật 10 nút K3 (7 ở Transform, 3 ở Add Column), lệnh và menu | `PQRibbonCatalogTests`, `QueryRibbonCommandTests` cập nhật |
| K3-B02 | Hộp Merge Columns, Parse, Prefix/Suffix, Index tuỳ chỉnh | Test model, ảnh PNG |
| K3-B03 | Hộp Split by Delimiter đủ tuỳ chọn; Group By thêm All Rows | Như trên |
| K4-B01 | Bật 16 nút K4: menu 6 nhóm số, Time, Duration ở cả hai tab; mở rộng menu Date | Mọi mục ra đúng lệnh |
| K4-B02 | Mục chỉ bật khi kiểu cột và số cột chọn hợp lệ, kèm lý do | Test bảng khả dụng |
| K4-B03 | Hộp nhập: giá trị hằng, số chữ số, luỹ thừa | Test model, ảnh PNG |

---

## Đợt 3: K1 + K5

### Hợp đồng W0

`QueryEditorState`: newBlankQuery, deleteQuery (kèm danh sách phụ thuộc), duplicateQuery, referenceQuery, moveQuery, nhóm (tạo, đổi tên, xoá, chuyển truy vấn), thuộc tính truy vấn (mô tả, enable load, include in refresh), đổi tên truy vấn đã nạp, deleteSteps(from:), insertStep(after:), extractPrevious, mô tả bước, `command(ofStep:)`, `replaceStep(at:with:)`, createFunction, invokeFunction, merge/append thành truy vấn mới, suggestFromExamples. `StepCommand` thêm conditionalColumn, invokeFunction, tuỳ chọn fuzzy của merge. W0 ghi `docs/phase-k-contracts/dot-3.md`.

### A (Codex)

| ID | Việc | Xong khi |
|---|---|---|
| K1-A01 | Truy vấn: trống, xoá, nhân bản, tham chiếu, thứ tự, đổi tên truy vấn đã nạp (đổi tên bảng, dùng cơ chế Cascade Rename) | Apply và Undo đúng; xoá truy vấn còn được dùng bị từ chối kèm nơi dùng |
| K1-A02 | Nhóm truy vấn và thuộc tính, đọc ghi PBIX (`QueryGroup`, mô tả) | Lưu, mở lại giữ nguyên; round-trip không đổi byte khi không sửa |
| K1-A03 | Delete Until End, Insert Step After, Extract Previous, mô tả bước (chú thích M, không làm mất chú thích sẵn có) | Test parse → ghi giữ chú thích |
| K1-A04 | Đọc ngược bước M thành `StepCommand` | Với mọi case: `recognize(steps(for: c)) == c`; dạng không nhận ra trả nil |
| K5-A01 | Conditional Column sinh và đọc ngược `if … then … else if …` | Nhiều nhánh, so với cột hoặc giá trị |
| K5-A02 | Create Function, Invoke Custom Function; truy vấn hàm trong danh sách | Gọi hàm trên mọi dòng, lỗi theo ô |
| K5-A03 | Merge/Append as New; fuzzy matching (ngưỡng, không phân biệt hoa thường, ghép phần) | Phạm vi khớp ghi rõ, `[SUY ĐOÁN]` |
| K5-A04 | Column From Examples trên tập hữu hạn: ghép cột, cắt, tách theo dấu, đổi chữ, phần của ngày | Trả công thức M hoặc không đoán được; không đoán bừa khi mơ hồ |

### B (Antigravity)

| ID | Việc | Xong khi |
|---|---|---|
| K1-B01 | Menu khung Queries, nhóm thư mục, tìm; nút Manage | Ca XCUITest viết sẵn |
| K1-B02 | Hộp Query Properties; "All Properties"; nút Properties | Test model |
| K1-B03 | Menu Applied Steps; bánh răng mọi bước nhận ra mở đúng hộp, điền sẵn; hỏi khi xoá ảnh hưởng bước sau | Mọi hộp thoại nhận giá trị đầu; test từng loại |
| K5-B01 | Hộp Conditional Column | Test model, ảnh PNG |
| K5-B02 | Hộp Create Function, Invoke Custom Function | Như trên |
| K5-B03 | Merge/Append as New, tuỳ chọn fuzzy | Như trên |
| K5-B04 | Giao diện Column From Examples (cả cột đã chọn và mọi cột); bật nút | Như trên |

---

## Đợt 4: K6 + K7

### Hợp đồng W0

Mô hình tham số (tên, mô tả, bắt buộc, kiểu, danh sách gợi ý, giá trị hiện tại) và thêm/sửa/xoá; danh sách nguồn và đổi nguồn; nguồn Folder và Combine Files; xuất CSV; thêm truy vấn từ Get Data, nguồn gần đây, Enter Data trong editor; token M kèm khoảng ký tự; danh mục gợi ý; hồ sơ toàn bộ dữ liệu; chẩn đoán bước (thời gian, số dòng). W0 ghi `docs/phase-k-contracts/dot-4.md`.

### A (Codex)

| ID | Việc | Xong khi |
|---|---|---|
| K6-A01 | Tham số: đọc, tạo, sửa, xoá, ghi PBIX | Đổi giá trị thì truy vấn dùng nó tính lại |
| K6-A02 | Liệt kê nguồn, đổi đường dẫn hoặc máy chủ trên mọi truy vấn; mật khẩu chỉ qua `CredentialVault` | Không ghi mật khẩu vào PBIX, log, test |
| K6-A03 | `Folder.Files` và Combine Files (truy vấn mẫu, hàm biến đổi, bảng gộp) | Gộp CSV và Excel trong thư mục tạm |
| K6-A04 | Xuất kết quả truy vấn đầy đủ ra CSV (RFC 4180, UTF-8 BOM) | Tái dùng bộ ghi CSV sẵn có |
| K6-A05 | Thêm truy vấn từ Get Data, nguồn gần đây, Enter Data khi editor đang mở | Apply tạo đúng bảng |
| K7-A01 | API token M và danh mục gợi ý (hàm, tham số, bước, cột) | Token không mất ký tự, chuỗi dở dang không sập |
| K7-A02 | Hồ sơ cột trên toàn bộ dữ liệu, huỷ được | Bảng 1 triệu dòng, đo thời gian |
| K7-A03 | Chẩn đoán: thời gian và số dòng mỗi bước, cho một bước hoặc cả phiên | Kết quả là bảng xem được |

### B (Antigravity)

| ID | Việc | Xong khi |
|---|---|---|
| K6-B01 | Hộp Manage Parameters; Always allow; chọn tham số trong hộp thoại | Bật 2 nút |
| K6-B02 | Hộp Data source settings | Bật nút |
| K6-B03 | New Source, Recent Sources, Enter Data trong editor; hộp Combine Files | Bật 4 nút |
| K6-B04 | Export query results với hộp lưu tệp | Bật nút |
| K7-B01 | Tô màu và gợi ý M ở thanh công thức, Advanced Editor, Custom Column | Giữ quy tắc không đổi nháy cong (`PlainCodeEditor`) |
| K7-B02 | Chuyển hồ sơ 1.000 dòng / toàn bộ ở thanh trạng thái | Test model |
| K7-B03 | Tab Tools: Diagnose Step, Start, Stop, Options | Bật 4 nút |

---

## Cổng ghép mỗi đợt (lead và người dùng)

1. Lead kiểm `git diff --stat` đúng bảng sở hữu, đọc diff và báo cáo, chạy `/code-review`.
2. Ghép A rồi B; `swift build`, `swift test --no-parallel`, golden nặng, `zsh scripts/build-app.sh`.
3. Lead chạy UI test của phần sửa (hỏi người dùng trước vì chiếm chuột và bàn phím).
4. Lead (hoặc người dùng) chạy trên Desktop: probe còn lại ở `docs/phase-k-evidence/dot<N>/*/` và mở PBIX do BI Pro lưu; kết quả ghi `QUAN-SAT.md`.
5. Sai lệch giao lại đúng worker một lần. Lát chỉ xong khi đối chiếu khớp và Desktop mở được PBIX.
