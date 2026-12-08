// Đợt 022 (T020, research R5): visual tuỳ biến truy vấn như visual chuẩn tương ứng với `dataViewMappings` đầu tiên của gói,
// để dùng lại `VisualQuerySpecReader` → `DAXQueryBuilder` → `VisualDataLoader`:
// - categorical → biểu đồ cột nhóm (vai trò danh mục → `Category`, vai trò giá trị → `Y`);
// - single → card (`Values`); table → bảng (`Values`, theo thứ tự vai trò trong mapping);
// - matrix và mapping khác → nil (khung báo "chưa hỗ trợ").
// Desktop gửi custom visual truy vấn riêng (`dataReductionAlgorithm`); giới hạn số dòng của biểu đồ cột dùng thay `[SUY ĐOÁN]`.
import Foundation
import PBIXKit

enum CustomVisualQueryAdapter {
    static func standardVisual(for visual: ReportVisual, package: PBIVizPackage) -> ReportVisual? {
        guard let mapping = package.primaryMapping else { return nil }
        let type: String
        var rename: [(from: String, to: String)] = []
        switch mapping.kind {
        case .categorical:
            type = "clusteredColumnChart"
            rename = mapping.categoryRoles.map { ($0, "Category") } + mapping.valueRoles.map { ($0, "Y") }
        case .single:
            type = "card"
            rename = mapping.valueRoles.map { ($0, "Values") }
        case .table:
            type = "tableEx"
            rename = mapping.valueRoles.map { ($0, "Values") }
        case .matrix, .unknown:
            return nil
        }

        var body = visual.raw["visual"]?.object ?? [:]
        var query = body["query"]?.object ?? [:]
        let state = query["queryState"]?.object ?? [:]
        var newState: [String: JSONValue] = [:]
        for (from, to) in rename {
            guard let projections = state[from]?["projections"]?.array, !projections.isEmpty else { continue }
            var merged = newState[to]?.object ?? [:]
            merged["projections"] = .array((merged["projections"]?.array ?? []) + projections)
            newState[to] = .object(merged)
        }
        query["queryState"] = .object(newState)
        body["query"] = .object(query)
        body["visualType"] = .string(type)
        var raw = visual.raw.object
        raw["visual"] = .object(body)

        let target = Dictionary(rename.map { ($0.from, $0.to) }, uniquingKeysWith: { a, _ in a })
        var adapted = visual
        adapted.type = type
        adapted.raw = .object(raw)
        adapted.fields = rename.flatMap { pair in
            visual.fields.filter { $0.role == pair.from }.map { var f = $0; f.role = target[f.role] ?? f.role; return f }
        }
        return adapted
    }

    /// `queryRef` → tên vai trò của gói, để encoder đặt `roles` trong `metadata.columns` như Desktop.
    static func roles(for visual: ReportVisual) -> [String: String] {
        Dictionary(visual.fields.map { ($0.queryRef, $0.role) }, uniquingKeysWith: { a, _ in a })
    }
}
