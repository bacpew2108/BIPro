import Foundation

/// The `visual.json` of a visual that is new: written in the shape Power BI Desktop uses (keys and key order observed in
/// Nhom6), on one line, with nothing the file does not need (`specs/004-d3-them-visual-doi-loai/research.md` R3).
public enum PBIRNewVisual {
    /// Default size by type (width, height): observed in Nhom6 and VM-V11A (`docs/phase-v11-evidence/vm-v11a/QUAN-SAT.md`).
    private static let sizes: [String: (width: Int, height: Int)] = {
        var table: [String: (Int, Int)] = [
            "card": (302, 108), "cardVisual": (302, 108), "multiRowCard": (320, 220),
            "animatedNumber": (302, 108),
            "slicer": (364, 64), "advancedSlicerVisual": (300, 220), "listSlicer": (240, 260), "textSlicer": (280, 120),
            "filterSlicer": (300, 220),
            "textbox": (400, 100),
            "gauge": (360, 240), "kpi": (320, 220),
            // VM-V11A Batch 3 (InsertVisualButton):
            "shape": (280, 280), "pageNavigator": (1000, 50), "bookmarkNavigator": (600, 50),
            "actionButton": (100, 40), "image": (320, 240),
            // Phase L Đợt 5 + REA Desktop 2.160.1151.0 visual types:
            "aiNarratives": (440, 260), "narrative": (440, 260),
            "ganttChart": (680, 400),
            "qnaVisual": (560, 360), "scorecard": (560, 360), "heatMap": (560, 360),
            "pythonVisual": (520, 360), "scriptVisual": (520, 360),
        ]
        for type in ["barChart", "stackedBarChart", "clusteredBarChart", "hundredPercentStackedBarChart",
                     "clusteredColumnChart", "columnChart", "hundredPercentStackedColumnChart",
                     "lineChart", "realTimeLineChart", "lineClusteredColumnComboChart", "lineStackedColumnComboChart",
                     "donutChart", "pieChart", "treemap", "pivotTable", "tableEx", "accessibleTable",
                     "scatterChart", "shapeMap", "map", "filledMap", "azureMap", "esriVisual",
                     "areaChart", "stackedAreaChart", "hundredPercentStackedAreaChart", "ribbonChart", "waterfallChart", "funnel",
                     "decompositionTreeVisual", "keyDriversVisual", "keyInfluencers", "rdlVisual"] {
            table[type] = (616, 380)
        }
        return table
    }()

    public static func defaultSize(for type: String) -> (width: Int, height: Int)? { sizes[type] }

    static let defaultSchema = "https://developer.microsoft.com/json-schemas/fabric/item/report/definition/visualContainer/2.13.0/schema.json"

    /// The `$schema` of the first visual that has one, so a new visual matches the report; the 2.13.0 schema otherwise.
    public static func schemaURL(from existing: [Data]) -> String {
        for json in existing {
            if let root = try? JSONSerialization.jsonObject(with: json) as? [String: Any], let schema = root["$schema"] as? String {
                return schema
            }
        }
        return defaultSchema
    }

    /// Viền xám của visual dữ liệu mới tạo (Phase J, `specs/018-j-chinh-giao-dien/data-model.md` §1).
    /// Bán kính 8 ghi hẳn: Power BI Desktop bo 8 px khi tệp không có `radius`, còn BI Pro vẽ góc vuông (cổng VM T013, 2026-11-26).
    static let newVisualBorder = #"{"border":[{"properties":{"show":{"expr":{"Literal":{"Value":"true"}}},"color":{"solid":{"color":{"expr":{"Literal":{"Value":"'#B3B3B3'"}}}}},"radius":{"expr":{"Literal":{"Value":"8D"}}}}}]}"#

    public static func makeJSON(name: String, type: String, x: Int, y: Int, width: Int, height: Int, z: Int,
                                schema: String? = nil, shapeKind: String = "rectangle",
                                buttonPreset: String? = nil,
                                imageItemName: String? = nil, imageCaption: String? = nil) throws -> Data {
        guard PBIRLayoutPatch.isValidVisualName(name) else { throw WriteError.invalid("visual name must be 20 lowercase hex characters") }
        guard sizes[type] != nil else { throw WriteError.invalid("cannot create a visual of type \(type)") }
        guard width >= 1, height >= 1 else { throw WriteError.invalid("a visual needs a size") }
        guard x >= 0, y >= 0 else { throw WriteError.invalid("x and y must not be negative") }
        func token(_ text: String) -> String { String(decoding: PBIRPatch.jsonStringToken(text), as: UTF8.self) }
        let body: String
        var isInsertButton = false
        switch type {
        case "textbox":
            body = #"{"visualType":"textbox","objects":{"general":[{"properties":{"paragraphs":[{"textRuns":[{"value":"\#(lt("Hộp văn bản", "Text box"))"}]}]}}]}}"#
        case "shape":
            isInsertButton = true
            let literal = token("'\(shapeKind)'")
            body = #"{"visualType":"shape","objects":{"shape":[{"properties":{"tileShape":{"expr":{"Literal":{"Value":\#(literal)}}}}}],"rotation":[{"properties":{"shapeAngle":{"expr":{"Literal":{"Value":"0L"}}}}}]},"drillFilterOtherVisuals":true}"#
        case "actionButton":
            isInsertButton = true
            let preset = buttonPreset ?? "blank"
            body = Self.actionButtonBody(preset: preset, token: token)
        case "pageNavigator", "bookmarkNavigator":
            isInsertButton = true
            body = #"{"visualType":\#(token(type)),"drillFilterOtherVisuals":true}"#
        case "image":
            isInsertButton = true
            if let item = imageItemName, !item.isEmpty {
                body = #"{"visualType":"image","objects":{"general":[{"properties":{"imageUrl":{"expr":{"ResourcePackageItem":{"PackageName":"RegisteredResources","PackageType":1,"ItemName":\#(token(item))}}}}}],"imageScaling":[{"properties":{"imageScalingType":{"expr":{"Literal":{"Value":"'Fit'"}}}}}]},"drillFilterOtherVisuals":true}"#
            } else {
                body = #"{"visualType":"image","drillFilterOtherVisuals":true}"#
            }
        default:
            // Phase J (FR-002): visual dữ liệu mới có viền xám bật sẵn. Power BI mặc định không viền (VM 2026-11-26); bật viền là
            // quyết định của người dùng. Khoá `border.show/color/radius` đã khớp Power BI Desktop (cổng VM T013, `docs/phase-j-evidence/vm-j/gate-border.png`).
            body = #"{"visualType":\#(token(type)),"visualContainerObjects":\#(newVisualBorder),"drillFilterOtherVisuals":true}"#
        }
        let tail = isInsertButton ? #","howCreated":"InsertVisualButton""# : ""
        let text = #"{"$schema":\#(token(schema ?? defaultSchema)),"name":\#(token(name)),"position":{"x":\#(x),"y":\#(y),"z":\#(z),"height":\#(height),"width":\#(width),"tabOrder":\#(z)},"visual":\#(body)\#(tail)}"#
        let data = Data(text.utf8)
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (root["name"] as? String) == name, (root["visual"] as? [String: Any])?["visualType"] as? String == type else {
            throw WriteError.verificationFailed("new visual JSON is not valid")
        }
        return data
    }

    /// Visual custom visual mới như Desktop 2.160 ghi (`vm/cv_file.pbix`, đợt 022): `visualType` là guid của gói, không viền,
    /// `drillFilterOtherVisuals`. Cỡ mặc định 300×300 (QUAN-SAT §1.3).
    public static func makeCustomVisualJSON(name: String, guid: String, x: Int, y: Int, width: Int, height: Int, z: Int,
                                            schema: String? = nil) throws -> Data {
        guard PBIRLayoutPatch.isValidVisualName(name) else { throw WriteError.invalid("visual name must be 20 lowercase hex characters") }
        guard !guid.isEmpty, guid.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { throw WriteError.invalid("invalid custom visual guid") }
        guard width >= 1, height >= 1, x >= 0, y >= 0 else { throw WriteError.invalid("invalid position") }
        func token(_ text: String) -> String { String(decoding: PBIRPatch.jsonStringToken(text), as: UTF8.self) }
        let text = #"{"$schema":\#(token(schema ?? defaultSchema)),"name":\#(token(name)),"position":{"x":\#(x),"y":\#(y),"z":\#(z),"height":\#(height),"width":\#(width),"tabOrder":\#(z)},"visual":{"visualType":\#(token(guid)),"drillFilterOtherVisuals":true}}"#
        let data = Data(text.utf8)
        guard (try? JSONSerialization.jsonObject(with: data)) != nil else { throw WriteError.verificationFailed("new visual JSON is not valid") }
        return data
    }

    public static let customVisualDefaultSize = (width: 300, height: 300)

    /// Dựng phần `visual` cho 9 preset `actionButton` chuẩn PBIR (Phase L Đợt 3 — REA `visualConfiguration_2.10.0`).
    private static func actionButtonBody(preset: String, token: (String) -> String) -> String {
        let iconLiteral = token("'\(preset)'")
        let linkType: String?
        let defaultText: String?
        switch preset {
        case "back":
            linkType = "Back"
            defaultText = nil
        case "reset":
            linkType = "Reset"
            defaultText = nil
        case "bookmark":
            linkType = "Bookmark"
            defaultText = nil
        case "applyAllSlicers":
            linkType = "ApplyAllSlicers"
            defaultText = lt("Áp dụng mọi slicer", "Apply all slicers")
        case "clearAllSlicers":
            linkType = "ClearAllSlicers"
            defaultText = lt("Xoá mọi slicer", "Clear all slicers")
        default:
            linkType = nil
            defaultText = nil
        }
        var objectsParts: [String] = [
            #""icon":[{"properties":{"shapeType":{"expr":{"Literal":{"Value":\#(iconLiteral)}}}},"selector":{"id":"default"}}]"#
        ]
        if let text = defaultText {
            let textLit = token("'\(text.replacingOccurrences(of: "'", with: "''"))'")
            objectsParts.append(#""text":[{"properties":{"show":{"expr":{"Literal":{"Value":"true"}}},"text":{"expr":{"Literal":{"Value":\#(textLit)}}}},"selector":{"id":"default"}}]"#)
        }
        var containerPart = ""
        if let linkType {
            let linkLit = token("'\(linkType)'")
            containerPart = #","visualContainerObjects":{"visualLink":[{"properties":{"show":{"expr":{"Literal":{"Value":"true"}}},"type":{"expr":{"Literal":{"Value":\#(linkLit)}}}}}]}"#
        }
        return #"{"visualType":"actionButton","objects":{"# + objectsParts.joined(separator: ",") + "}" + containerPart + #","drillFilterOtherVisuals":true}"#
    }
}
