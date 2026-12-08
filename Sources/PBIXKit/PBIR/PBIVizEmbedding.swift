// Đợt 022 (T017, QUAN-SAT §1.3): gói custom visual nhúng trong báo cáo như Desktop 2.160 (`vm/cv_file.pbix`):
// - `Report/CustomVisuals/<guid>/package.json` (dạng gọn) và `…/resources/<guid>.pbiviz.json` (byte gốc của gói);
// - `report.json` ▸ `resourcePackages` có `{name: guid, type: "CustomVisual", items: [{name, path: "<guid>.pbiviz.json", type: "CustomVisualMetadata"}]}`;
// - visual dùng gói có `visualType = guid`.
// Vá `report.json` bằng cách nối byte (phần không đụng giữ nguyên), như `PBIRResourcePatch`.
import Foundation

public enum PBIVizEmbedding {
    public static func folder(_ guid: String) -> String { "Report/CustomVisuals/\(guid)/" }

    public static func parts(for package: PBIVizPackage) -> [String: Data] {
        [
            folder(package.guid) + "package.json": package.packageJSON,
            folder(package.guid) + "resources/\(package.guid).pbiviz.json": package.rawPbivizJSON,
        ]
    }

    /// Thêm gói `CustomVisual` cho `guid` vào `resourcePackages` (tạo mảng nếu chưa có). Đã có thì trả nguyên `reportJSON`.
    public static func addingResourcePackage(guid: String, to reportJSON: Data) throws -> Data {
        let bytes = [UInt8](reportJSON)
        let entry = #"{"name":\#(quoted(guid)),"type":"CustomVisual","items":[{"name":\#(quoted(guid + ".pbiviz.json")),"path":\#(quoted(guid + ".pbiviz.json")),"type":"CustomVisualMetadata"}]}"#
        var out: [UInt8]
        if let range = JSONCursor.locate([.key("resourcePackages")][...], in: bytes) {
            let existing = JSONCursor.children(at: [.key("resourcePackages")], in: bytes) ?? []
            for kid in existing {
                if let object = (try? JSONSerialization.jsonObject(with: Data(bytes[kid.value]))) as? [String: Any],
                   object["name"] as? String == guid, object["type"] as? String == "CustomVisual" { return reportJSON }
            }
            guard let close = bytes[range].lastIndex(of: UInt8(ascii: "]")) else { throw WriteError.invalid(lt("resourcePackages trong report.json không phải mảng", "resourcePackages is not an array")) }
            let separator = existing.isEmpty ? "" : ","
            out = Array(bytes[..<close]) + Array((separator + entry).utf8) + Array(bytes[close...])
        } else {
            guard let open = bytes.firstIndex(of: UInt8(ascii: "{")) else { throw WriteError.invalid(lt("report.json không phải đối tượng JSON", "report.json is not an object")) }
            let rest = bytes[(open + 1)...].drop { $0 == 0x20 || $0 == 0x0A || $0 == 0x0D || $0 == 0x09 }
            let separator = rest.first == UInt8(ascii: "}") ? "" : ","
            out = Array(bytes[...open]) + Array((#""resourcePackages":["# + entry + "]" + separator).utf8) + Array(bytes[(open + 1)...])
        }
        let result = Data(out)
        guard (try? JSONSerialization.jsonObject(with: result)) != nil else { throw WriteError.invalid(lt("report.json sau khi thêm gói không đọc được", "patched report.json does not parse")) }
        return result
    }

    /// Gói nhúng trong tập tệp báo cáo (đường dẫn bắt đầu `Report/`), theo thứ tự guid.
    public static func packages(in reportFiles: [String: Data]) -> [PBIVizPackage] {
        var guids = Set<String>()
        for path in reportFiles.keys where path.hasPrefix("Report/CustomVisuals/") {
            let rest = path.dropFirst("Report/CustomVisuals/".count)
            if let slash = rest.firstIndex(of: "/") { guids.insert(String(rest[..<slash])) }
        }
        return guids.sorted().compactMap { guid in
            guard let raw = reportFiles[folder(guid) + "resources/\(guid).pbiviz.json"] else { return nil }
            return try? PBIVizReader.package(pbivizJSON: raw, packageJSON: reportFiles[folder(guid) + "package.json"])
        }
    }

    /// `publicCustomVisuals`: visual AppSource chỉ có tên, không có gói.
    public static func publicCustomVisuals(in reportJSON: Data) -> [String] {
        ((try? JSONSerialization.jsonObject(with: reportJSON)) as? [String: Any])?["publicCustomVisuals"] as? [String] ?? []
    }

    private static func quoted(_ text: String) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: text, options: [.fragmentsAllowed, .withoutEscapingSlashes])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }
}
