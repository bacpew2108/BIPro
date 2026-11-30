# Phase K: công việc chi tiết

Phạm vi và lý do ở [PHASE_K_PQ_PLAN.md](PHASE_K_PQ_PLAN.md). Dùng máy ảo theo [tasks/k-vm.md](tasks/k-vm.md).

## Cách làm

Từ đợt 2, một agent (Claude Code, phiên chính) làm cả đợt, không chia worker (người dùng quyết định 2026-11-29). Mỗi việc đi trọn một chức năng: hàm M, trạng thái editor, PBIX, giao diện và test.

| Đợt | Lát | Nút Ribbon bật | Trạng thái |
|---|---|---|---|
| 1 | K0 Nền + K2 Lưới | 1 | Xong |
| 2 | K3 Bảng, cột, văn bản + K4 Số, ngày, giờ | 26 | Đạt cổng Desktop 8/8 + 26 nút Ribbon + 5 hộp thoại (working tree chưa commit) |
| 3 | K1 Truy vấn và bước + K5 Cột nâng cao, hàm | 5 | Đạt cổng Desktop 7/7 + UI-K3 3/3 (chờ chạy lại 1 ca tooltip sau khi Đợt 2 build xanh) |
| 4 | K6 Tham số, nguồn + K7 Soạn M, hồ sơ, chẩn đoán | 12 | Đạt cổng Desktop 3/3 + 12 nút Ribbon + 5 hộp thoại (working tree chưa commit) |

Một đợt:

1. **W0, quan sát và thiết kế.** Quan sát Desktop mọi hành vi mà việc trong đợt cần, ghi `docs/phase-k-evidence/dot<N>/QUAN-SAT.md`. Sửa chữ ký dự kiến ở [phase-k-contracts/](phase-k-contracts/) và bảng việc theo điều thấy được. **Dừng cho người dùng duyệt** trước khi viết code.
2. **Làm từng việc theo thứ tự ID.** Test đỏ trước, cài cho xanh, xong cả chức năng rồi mới sang việc sau.
3. **Cổng của đợt** (mục cuối).

Quan sát W0 phải đủ để không đoán: mọi mục menu (một cột, nhiều cột, ô, góc bảng, Ribbon) kèm lúc bị mờ; mọi hộp thoại với từng tuỳ chọn, giá trị mặc định; tên bước, mã M nguyên văn, giá trị và lỗi từng ô; hành vi ở bước giữa và trên bước đã lưu. Đợt 1 phải sửa 15 khác biệt (V-1–V-15) vì quan sát ban đầu thiếu các chi tiết này. Chỉ điều không quan sát được mới ghi `[SUY ĐOÁN]`; hàm M chưa đối chiếu để `observed: false`.

### Luật khi làm

- Commit, push chỉ khi người dùng bảo. Không cài package, không tải từ mạng, không thêm thư viện ngoài khi chưa hỏi.
- Không ghi vào `~/Downloads`, không đọc hay in mật khẩu.
- Không hard-code kết quả; không sửa, tắt hay xoá test cho qua. Hành vi đổi theo việc thì sửa test và liệt kê trong báo cáo.
- Lỗi thì giữ nguyên mô hình; không `try!`, không `fatalError`, không lập chỉ mục chưa kiểm biên.
- Chuỗi giao diện song ngữ bằng `bi()`/`biN()`, thông điệp engine bằng `lt(vi, en)`; mã M sinh ra không phụ thuộc ngôn ngữ giao diện.
- Giao diện: chỗ bấm được dùng `.biHover`/`.biPlain` (ăn cả khoảng trống của dòng) hoặc ghi `// biHover-exempt:`; nút vô hiệu không `onHover`, có tooltip lý do; điều khiển mới có mã `bipro.*`; chạy được Dark Mode và hai ngôn ngữ; Ribbon không cuộn ngang; nút Ribbon mới thêm dòng vào `docs/ui-test/COVERAGE.tsv`. Hộp thoại mới có ảnh PNG tự mở xem (`build/k-out/dot<N>/`).
- Test mới ở `Tests/MEngineTests/` và `Tests/BIProTests/PhaseK/`.

---

## Đợt 1: K0 + K2 (xong 2026-11-29)

Đợt này chạy theo cách cũ, chia hai worker (vai A engine, vai B giao diện); giữ bảng làm hồ sơ. Kết quả review và đối chiếu ở [tasks/k1-review.md](tasks/k1-review.md).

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

### A (engine)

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

### B (giao diện)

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

Chữ ký dự kiến ở [hợp đồng đợt 2](phase-k-contracts/dot-2.md). Mỗi việc gồm hàm M (test từng hàm, kiểm registry), lệnh Ribbon, menu và hộp thoại. Dùng bố cục và thành phần gốc của BI Pro để cung cấp các thao tác tương ứng với Desktop.

| ID | Việc | Xong khi | ID cũ |
|---|---|---|---|
| K3-W0 | Chờ duyệt [hồ sơ K3, K4 và các điểm chưa xác nhận](phase-k-evidence/dot2/QUAN-SAT.md) cùng hợp đồng cập nhật | `dot2/QUAN-SAT.md` đủ theo mục "Một đợt" | W0 |
| K3-01 | Transpose, Count Rows, Convert to List, Detect Data Type (sinh `TransformColumnTypes` theo kiểu dò được); Rename ở Transform | M và giá trị đúng; kết quả không phải bảng vẫn xem trước được; nút bật | A01, B01 |
| K3-02 | Merge Columns ở hai tab và ở menu nhiều cột (đứng trước Sum, Product) | Gồm null, ô lỗi, thứ tự chọn và giữ cột gốc ở Add Column. Test model hộp thoại | A02, B01, B02 |
| K3-03 | Parse JSON, XML (`XMLParser` của Foundation) ở hai tab | Gồm null, ô lỗi, JSON hỏng | A02, B01, B02 |
| K3-04 | Format ▸ Add Prefix, Add Suffix; Format ở Add Column | M ở Transform và Add Column | A03, B01, B02 |
| K3-05 | Split by Delimiter đủ tuỳ chọn: dấu có sẵn và tuỳ chỉnh, trái nhất, phải nhất, mỗi lần, kiểu nháy, số cột, tách thành dòng | Test M và giá trị từng tuỳ chọn. Undo cả Split và Changed Type một lần | A03, B03 |
| K3-06 | Group By ▸ All Rows | Cột lồng mang schema nguồn và mở rộng được | A03, B03 |
| K3-07 | Index tuỳ chỉnh | Test M, hộp thoại | A03, B02 |
| K4-01 | Time, Duration, DateTimeZone đi từ preview tới mô hình và lưu PBIX (gồm khác biệt DateTimeZone sau làm mới đã ghi ở đợt 1) | Lưu, mở lại giữ giá trị và định dạng; Desktop mở và làm mới khớp | A04 |
| K4-02 | Statistics (sum, min, max, median, average, standard deviation, count, count distinct) và Standard (cộng, trừ, nhân, chia, chia nguyên, modulo, percentage, percent of); hộp nhập hằng | Như "chung cho K4" | A01, A03, B01–B03 |
| K4-03 | Scientific, Trigonometry, Rounding, Information; hộp nhập số chữ số, luỹ thừa | Như trên | A01, A03, B01–B03 |
| K4-04 | Date còn thiếu (age, date only, đầu/cuối năm và quý, tuần, Days in Month, ngày trong tuần/năm, ngày sớm/muộn nhất) | Như trên, theo en-US | A02, A03, B01, B02 |
| K4-05 | Time, gồm đầu/cuối giờ và cực trị | Như trên | A02, A03, B01, B02 |
| K4-06 | Duration, gồm Total Years, phép toán và tổng hợp của menu | Như trên | A02, A03, B01, B02 |

Chung cho K4: đối chiếu M ở Transform và Add Column tại các điểm vào Desktop bật. Test giá trị biên (0, âm, null, lỗi, chia 0). Mục chỉ bật khi kiểu cột và số cột chọn hợp lệ, kèm lý do. Kiểm riêng kiểu cột sau Replace Values trên hai cột số khác kiểu ở K4-02.

---

## Đợt 3: K1 + K5

Chữ ký dự kiến: [phase-k-contracts/dot-3.md](phase-k-contracts/dot-3.md).

| ID | Việc | Xong khi | ID cũ |
|---|---|---|---|
| K1-W0 | Quan sát K1, K5; sửa hợp đồng và bảng này; người dùng duyệt | `dot3/QUAN-SAT.md` đủ | W0 |
| K1-01 | Truy vấn: trống, xoá, nhân bản, tham chiếu, thứ tự, đổi tên truy vấn đã nạp (đổi tên bảng bằng cơ chế Cascade Rename); menu khung Queries, tìm | Apply và Undo đúng; xoá truy vấn còn được dùng bị từ chối kèm nơi dùng; ca XCUITest | K1-A01, B01 |
| K1-02 | Nhóm thư mục và thuộc tính (`QueryGroup`, mô tả, enable load, include in refresh) đọc ghi PBIX; hộp Query Properties, All Properties; nút Properties, Manage | Lưu, mở lại giữ nguyên; round-trip không đổi byte khi không sửa | K1-A02, B01, B02 |
| K1-03 | Applied Steps: Delete Until End, Insert Step After, Extract Previous, mô tả bước (chú thích M); hỏi khi xoá ảnh hưởng bước sau | Parse rồi ghi giữ nguyên chú thích sẵn có | K1-A03, B03 |
| K1-04 | Đọc ngược bước M thành `StepCommand`; bánh răng mở đúng hộp thoại (của mọi đợt đã làm), điền sẵn | `recognize(steps(for: c)) == c` với mọi case; dạng không nhận ra trả nil; test từng loại hộp | K1-A04, B03 |
| K5-01 | Conditional Column, sinh và đọc ngược `if … then … else if …` | Nhiều nhánh, so với cột hoặc giá trị; ảnh PNG | K5-A01, B01 |
| K5-02 | Create Function, Invoke Custom Function; truy vấn hàm trong danh sách | Gọi hàm trên mọi dòng, lỗi theo ô | K5-A02, B02 |
| K5-03 | Merge, Append as New; fuzzy matching (ngưỡng, không phân biệt hoa thường, ghép phần) | Phạm vi khớp ghi rõ, `[SUY ĐOÁN]` | K5-A03, B03 |
| K5-04 | Column From Examples trên tập hữu hạn (ghép cột, cắt, tách theo dấu, đổi chữ, phần của ngày), cả cột đã chọn và mọi cột | Trả công thức M hoặc báo không đoán được; không đoán bừa khi mơ hồ | K5-A04, B04 |

---

## Đợt 4: K6 + K7

Chữ ký dự kiến: [phase-k-contracts/dot-4.md](phase-k-contracts/dot-4.md).

| ID | Việc | Xong khi | ID cũ |
|---|---|---|---|
| K6-W0 | Quan sát K6, K7; sửa hợp đồng và bảng này; người dùng duyệt | `dot4/QUAN-SAT.md` đủ | W0 |
| K6-01 | Tham số: đọc, tạo, sửa, xoá, ghi PBIX; hộp Manage Parameters, Always allow, chọn tham số trong hộp thoại | Đổi giá trị thì truy vấn dùng nó tính lại; 2 nút bật | K6-A01, B01 |
| K6-02 | Data source settings: liệt kê nguồn, đổi đường dẫn hoặc máy chủ trên mọi truy vấn; mật khẩu chỉ qua `CredentialVault` | Không ghi mật khẩu vào PBIX, log, test | K6-A02, B02 |
| K6-03 | New Source, Recent Sources, Enter Data khi editor đang mở | Apply tạo đúng bảng; 3 nút bật | K6-A05, B03 |
| K6-04 | `Folder.Files` và Combine Files (truy vấn mẫu, hàm biến đổi, bảng gộp) | Gộp CSV và Excel trong thư mục tạm | K6-A03, B03 |
| K6-05 | Export query results ra CSV đầy đủ (RFC 4180, UTF-8 BOM) với hộp lưu tệp | Tái dùng bộ ghi CSV sẵn có | K6-A04, B04 |
| K7-01 | Token M và danh mục gợi ý (hàm, tham số, bước, cột); tô màu và gợi ý ở thanh công thức, Advanced Editor, Custom Column | Token không mất ký tự, chuỗi dở dang không sập; giữ quy tắc không đổi nháy cong (`PlainCodeEditor`) | K7-A01, B01 |
| K7-02 | Hồ sơ cột trên toàn bộ dữ liệu, huỷ được; chuyển 1.000 dòng / toàn bộ ở thanh trạng thái | Bảng 1 triệu dòng, đo thời gian | K7-A02, B02 |
| K7-03 | Chẩn đoán: thời gian và số dòng mỗi bước, một bước hoặc cả phiên; tab Tools | Kết quả là bảng xem được; 4 nút bật | K7-A03, B03 |

---

## Cổng của mỗi đợt

1. `/code-review` (medium), sửa lỗi tìm được.
2. `swift build`, `swift test --no-parallel`, golden nặng, `QueryEditorPerformanceTests`, `python3 scripts/ui_coverage.py check`, `zsh scripts/build-app.sh` (lệnh trong `CLAUDE.md` và `docs/STATE.md`).
3. UI test của phần sửa, thêm ca cho chức năng mới. Hỏi người dùng trước vì chiếm chuột và bàn phím; chạy khi máy chỉ dùng màn hình trong.
4. Đối chiếu Desktop: PBIX do BI Pro lưu mở được, dữ liệu khớp trước và sau làm mới (cách làm ở [dot1/lead/desktop/](phase-k-evidence/dot1/lead/desktop/QUAN-SAT.md): test sinh PBIX, `dot1.ps1`, `compare.py`; không chiếm chuột); menu và hộp thoại mới so bằng bấm hai bên. Probe còn lại chạy ở đây.
5. Đợt chỉ xong khi đối chiếu khớp. Ghi kết quả, cập nhật `docs/STATE.md`, báo cáo; commit khi người dùng bảo.
