import Foundation
import Testing
@testable import PBIXKit

@Suite("PhaseO — Nhóm 3 (O3-03): Legacy Report/Layout -> PBIR Converter")
struct LegacyToPBIRConverterTests {
    @Test("Chuyển đổi Report/Layout UTF-16LE sang bộ tệp PBIR hợp lệ mà giữ nguyên DataModel")
    func convertsLegacyLayoutToPBIRParts() throws {
        let visualConfig = #"{"name":"vis001","singleVisual":{"visualType":"clusteredColumnChart","objects":{"legend":[{"properties":{"show":{"expr":{"Literal":{"Value":"true"}}}}}]}}}"#
        let legacyObj: [String: Any] = [
            "id": 0,
            "sections": [
                [
                    "name": "ReportSection1",
                    "displayName": "Overview",
                    "width": 1280,
                    "height": 720,
                    "displayOption": 1,
                    "visualContainers": [
                        [
                            "x": 40,
                            "y": 60,
                            "z": 1000,
                            "width": 520,
                            "height": 340,
                            "config": visualConfig,
                        ],
                    ],
                ],
            ],
        ]
        let utf8 = try JSONSerialization.data(withJSONObject: legacyObj)
        let utf8Str = String(decoding: utf8, as: UTF8.self)
        var utf16 = Data([0xFF, 0xFE])
        utf16.append(utf8Str.data(using: .utf16LittleEndian)!)

        let res = try LegacyToPBIRConverter.convert(legacyLayoutData: utf16)
        #expect(res.migratedPageCount == 1)
        #expect(res.migratedVisualCount == 1)
        #expect(res.pbirParts["Report/definition/version.json"] != nil)
        #expect(res.pbirParts["Report/definition/report.json"] != nil)
        #expect(res.pbirParts["Report/definition/pages/pages.json"] != nil)
        #expect(res.pbirParts["Report/definition/pages/ReportSection1/page.json"] != nil)
        #expect(res.pbirParts["Report/definition/pages/ReportSection1/visuals/vis001/visual.json"] != nil)

        let visJSON = try JSONValue.parse(try #require(res.pbirParts["Report/definition/pages/ReportSection1/visuals/vis001/visual.json"]))
        #expect(visJSON["visual"]?["visualType"]?.string == "clusteredColumnChart")
    }
}
