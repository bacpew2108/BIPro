// Đợt 022 (T021, research R5): DataView của BI Pro → `DataView` của Power BI Visuals API (JSON đưa vào `update`):
// `metadata.columns[]` (`displayName`, `queryName`, `roles: {<vai trò gói>: true}`, `type`, `isMeasure`, `format`, `index`),
// rồi `categorical` / `single` / `table` theo mapping của gói. Ngày (số sê-ri OLE) gửi dạng chuỗi ISO 8601 UTC; host JS đổi lại
// thành `Date` cho cột `type.dateTime` `[SUY ĐOÁN]`. Ô trống → `null`.
import DAXEngine
import Foundation
import PBIXKit

enum PBIVizDataViewEncoder {
    static func encode(_ view: DataView, roles: [String: String], mapping: PBIVizMapping) -> String {
        var columns: [[String: Any]] = []
        func column(_ field: FieldInfo, sample: Value?, extra: [String: Any] = [:]) -> [String: Any] {
            var c: [String: Any] = [
                "displayName": field.displayName,
                "queryName": field.queryRef,
                "roles": [roles[field.queryRef] ?? field.role: true],
                "isMeasure": field.isMeasure,
                "index": columns.count,
                "type": type(of: sample, isMeasure: field.isMeasure),
            ]
            if let format = field.formatString { c["format"] = format }
            for (k, v) in extra { c[k] = v }
            columns.append(c)
            return c
        }

        var root: [String: Any] = [:]
        switch view {
        case .categorical(let data):
            var categories: [[String: Any]] = []
            for (level, field) in data.categoryLevels.enumerated() {
                let values = data.categories.map { $0.values.indices.contains(level) ? $0.values[level] : .blank }
                categories.append(["source": column(field, sample: values.first { $0 != .blank }), "values": values.map(json)])
            }
            var valueColumns: [[String: Any]] = []
            for (m, field) in data.measures.enumerated() {
                for s in 0..<data.seriesCount {
                    let cells = (0..<data.categories.count).map { data.cell(measure: m, series: s, category: $0).value }
                    var extra: [String: Any] = [:]
                    if data.series.indices.contains(s) { extra["groupName"] = json(data.series[s]) }
                    var entry: [String: Any] = ["source": column(field, sample: cells.first { $0 != .blank }, extra: extra), "values": cells.map(json)]
                    if let highlights = data.highlights {
                        entry["highlights"] = (0..<data.categories.count).map { c -> Any in
                            guard m < highlights.count, s < highlights[m].count, c < highlights[m][s].count else { return NSNull() }
                            return json(highlights[m][s][c].value)
                        }
                    }
                    valueColumns.append(entry)
                }
            }
            root["categorical"] = ["categories": categories, "values": valueColumns]
        case .single(let data):
            _ = column(data.measure, sample: data.cell.value)
            root["single"] = ["value": json(data.cell.value)]
        case .table(let data):
            let cols = data.columns.enumerated().map { i, f in column(f, sample: data.rows.first.map { $0.indices.contains(i) ? $0[i].value : .blank }) }
            root["table"] = ["columns": cols, "rows": data.rows.map { $0.map { json($0.value) } }]
        default:
            break
        }
        root["metadata"] = ["columns": columns]
        guard let bytes = try? JSONSerialization.data(withJSONObject: root, options: [.sortedKeys, .withoutEscapingSlashes]) else {
            return #"{"metadata":{"columns":[]}}"#
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// `ValueTypeDescriptor` của Visuals API.
    private static func type(of value: Value?, isMeasure: Bool) -> [String: Bool] {
        switch value {
        case .integer?: ["numeric": true, "integer": true]
        case .double?: ["numeric": true]
        case .currency?: ["numeric": true]
        case .boolean?: ["bool": true]
        case .dateTime?: ["dateTime": true]
        case .string?: ["text": true]
        default: isMeasure ? ["numeric": true] : ["text": true]
        }
    }

    static func json(_ value: Value) -> Any {
        switch value {
        case .blank: NSNull()
        case .integer(let v): v
        case .double(let v): v.isFinite ? v : NSNull()
        case .currency(let v): Double(v) / 10_000
        case .boolean(let b): b
        case .string(let s): s
        case .dateTime(let serial): iso.string(from: Date(timeIntervalSince1970: (serial - 25_569) * 86_400))
        }
    }

    nonisolated(unsafe) private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()
}
