// Phase O Nhóm 3 (O3-03): Chuyển đổi báo cáo định dạng cũ (`Report/Layout` UTF-16LE JSON) sang PBIR (`Report/definition/**`).
// Bảo toàn 100% `DataModel` ABF, `DataMashup`, `SecurityBindings` và `StaticResources` không đụng chạm.
import Foundation

public struct LegacyUpgradeResult: Sendable {
    public let pbirParts: [String: Data]
    public let migratedPageCount: Int
    public let migratedVisualCount: Int
    public let warnings: [String]

    public init(pbirParts: [String: Data], migratedPageCount: Int, migratedVisualCount: Int, warnings: [String]) {
        self.pbirParts = pbirParts
        self.migratedPageCount = migratedPageCount
        self.migratedVisualCount = migratedVisualCount
        self.warnings = warnings
    }
}

public enum LegacyToPBIRConverter {
    public static func convert(legacyLayoutData: Data) throws -> LegacyUpgradeResult {
        let utf8Data = decodeUTF16OrUTF8(legacyLayoutData)
        guard let root = try JSONSerialization.jsonObject(with: utf8Data) as? [String: Any] else {
            throw WriteError.invalid("Report/Layout is not a valid JSON object")
        }

        var parts: [String: Data] = [:]
        var warnings: [String] = []
        var pageOrder: [String] = []
        var activePageName: String? = nil
        var visualTotal = 0

        // 1. Report/definition/version.json
        let versionObj: [String: Any] = [
            "$schema": "https://developer.microsoft.com/json-schemas/fabric/item/report/definitionProperties/2.0.0/schema.json",
            "version": "2.0.0",
        ]
        parts["Report/definition/version.json"] = try encodeJSON(versionObj)

        // 2. Report/definition/report.json
        let reportObj: [String: Any] = [
            "$schema": "https://developer.microsoft.com/json-schemas/fabric/item/report/definition/report/2.1.0/schema.json",
            "themeCollection": [
                "baseTheme": [
                    "name": "CY24SU10",
                    "reportVersionAtImport": "5.59",
                    "type": "SharedResources",
                ],
            ],
            "settings": [
                "useStylableVisualContainerHeader": true,
            ],
        ]
        parts["Report/definition/report.json"] = try encodeJSON(reportObj)

        // 3. Migrate sections -> Report/definition/pages/<pageID>/page.json & visuals/<vid>/visual.json
        let sections = (root["sections"] as? [[String: Any]]) ?? []
        for (idx, section) in sections.enumerated() {
            let rawName = (section["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let pageID = (rawName?.isEmpty == false) ? rawName! : String(format: "page%03d", idx + 1)
            let displayName = (section["displayName"] as? String) ?? "Page \(idx + 1)"
            let width = (section["width"] as? Double) ?? Double(section["width"] as? Int ?? 1280)
            let height = (section["height"] as? Double) ?? Double(section["height"] as? Int ?? 720)
            let displayOption: String = {
                switch section["displayOption"] as? Int {
                case 2: return "FitToWidth"
                case 3: return "ActualSize"
                default: return "FitToPage"
                }
            }()

            pageOrder.append(pageID)
            if activePageName == nil { activePageName = pageID }

            var pageJSON: [String: Any] = [
                "$schema": "https://developer.microsoft.com/json-schemas/fabric/item/report/definition/page/2.0.0/schema.json",
                "name": pageID,
                "displayName": displayName,
                "displayOption": displayOption,
                "height": height,
                "width": width,
            ]
            if let pageType = section["type"] as? String, !pageType.isEmpty {
                pageJSON["type"] = pageType
            }
            parts["Report/definition/pages/\(pageID)/page.json"] = try encodeJSON(pageJSON)

            let containers = (section["visualContainers"] as? [[String: Any]]) ?? []
            for (vIdx, container) in containers.enumerated() {
                let cfgStr = container["config"] as? String
                let cfgObj = cfgStr.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] } ?? [:]
                let rawVisName = (cfgObj["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let visualID = (rawVisName?.isEmpty == false) ? rawVisName! : String(format: "%@v%03d", pageID, vIdx + 1)

                let x = (container["x"] as? Double) ?? Double(container["x"] as? Int ?? 0)
                let y = (container["y"] as? Double) ?? Double(container["y"] as? Int ?? 0)
                let z = (container["z"] as? Double) ?? Double(container["z"] as? Int ?? (vIdx * 1000))
                let w = max(20.0, (container["width"] as? Double) ?? Double(container["width"] as? Int ?? 300))
                let h = max(20.0, (container["height"] as? Double) ?? Double(container["height"] as? Int ?? 200))

                let singleVisual = cfgObj["singleVisual"] as? [String: Any] ?? [:]
                let visualType = (singleVisual["visualType"] as? String) ?? "textbox"
                if singleVisual.isEmpty {
                    warnings.append("Visual \(visualID) on \(displayName) missing singleVisual config; migrated as textbox.")
                }

                var visualNode: [String: Any] = [
                    "visualType": visualType,
                    "drillFilterOtherVisuals": true,
                ]
                if let objects = singleVisual["objects"] {
                    visualNode["objects"] = objects
                }
                if let vcObjects = singleVisual["vcObjects"] {
                    visualNode["visualContainerObjects"] = vcObjects
                }

                let visualJSON: [String: Any] = [
                    "$schema": "https://developer.microsoft.com/json-schemas/fabric/item/report/definition/visualContainer/2.15.0/schema.json",
                    "name": visualID,
                    "position": [
                        "x": x,
                        "y": y,
                        "z": Int(z),
                        "height": h,
                        "width": w,
                        "tabOrder": vIdx * 1000,
                    ],
                    "visual": visualNode,
                ]
                parts["Report/definition/pages/\(pageID)/visuals/\(visualID)/visual.json"] = try encodeJSON(visualJSON)
                visualTotal += 1
            }
        }

        // 4. Report/definition/pages/pages.json
        var pagesIndex: [String: Any] = [
            "$schema": "https://developer.microsoft.com/json-schemas/fabric/item/report/definition/pagesMetadata/1.0.0/schema.json",
            "pageOrder": pageOrder,
        ]
        if let activePageName { pagesIndex["activePageName"] = activePageName }
        parts["Report/definition/pages/pages.json"] = try encodeJSON(pagesIndex)

        // 5. Report/definition.pbir marker
        let pbirMarker: [String: Any] = [
            "$schema": "https://developer.microsoft.com/json-schemas/fabric/item/report/definitionProperties/2.0.0/schema.json",
            "version": "4.0",
            "datasetReference": ["byPath": ["path": "../SemanticModel"]],
        ]
        parts["Report/definition.pbir"] = try encodeJSON(pbirMarker)

        return LegacyUpgradeResult(
            pbirParts: parts,
            migratedPageCount: pageOrder.count,
            migratedVisualCount: visualTotal,
            warnings: warnings
        )
    }

    /// Ghi ra bản `.pbix` mới đã nâng cấp sang PBIR (loại `Report/Layout`, thêm `Report/definition/**`, giữ nguyên byte `DataModel` ABF).
    public static func upgradePBIXArchive(from sourcePBIXData: Data) throws -> (data: Data, result: LegacyUpgradeResult) {
        let archive = try ZipArchive(data: sourcePBIXData)
        guard let layoutEntry = archive.entry("Report/Layout") else {
            throw WriteError.invalid("Archive does not contain legacy Report/Layout")
        }
        let legacyBytes = try archive.read(layoutEntry)
        let upgraded = try convert(legacyLayoutData: legacyBytes)

        var members: [(path: String, source: ZipWriter.Source)] = []
        let addedPaths = Set(upgraded.pbirParts.keys)
        for entry in archive.entries {
            if entry.path == "Report/Layout" || addedPaths.contains(entry.path) { continue }
            members.append((entry.path, .rawCopy(archive, entry)))
        }
        for path in upgraded.pbirParts.keys.sorted() {
            if let bytes = upgraded.pbirParts[path] {
                members.append((path, .bytes(bytes, method: 8)))
            }
        }
        let newData = try ZipWriter.write(members)
        return (newData, upgraded)
    }

    private static func decodeUTF16OrUTF8(_ data: Data) -> Data {
        if data.count >= 2 && data[0] == 0xFF && data[1] == 0xFE,
           let s = String(data: data.dropFirst(2), encoding: .utf16LittleEndian) {
            return Data(s.utf8)
        }
        if data.count >= 2 && data[1] == 0x00,
           let s = String(data: data, encoding: .utf16LittleEndian) {
            return Data(s.utf8)
        }
        return data
    }

    private static func encodeJSON(_ obj: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys])
    }
}
