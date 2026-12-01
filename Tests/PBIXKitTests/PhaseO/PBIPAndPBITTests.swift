import Foundation
import Testing
@testable import PBIXKit

@Suite("Phase O Nhóm 4 — PBIP & PBIT Round-Trip (O4-01)")
struct PBIPAndPBITTests {
    @Test func pbipWriterAndReaderRoundTrip() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("bipro-pbip-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let pbipURL = dir.appendingPathComponent("Sales.pbip")
        let reportJSON = Data(#"{"themeCollection":{"baseTheme":{"name":"CY24SU10"}}}"#.utf8)
        let pageJSON = Data(#"{"name":"p1","displayName":"Overview","width":1280,"height":720}"#.utf8)
        let modelTMDL = "model Model\n\tculture: en-US\n"
        let tableTMDL = "table Sales\n\tcolumn Amount\n\t\tdataType: double\n"

        let doc = PBIPDocument(
            name: "Sales",
            reportFiles: [
                "Report/definition/report.json": reportJSON,
                "Report/definition/pages/p1/page.json": pageJSON,
            ],
            tmdlFiles: [
                "definition/model.tmdl": modelTMDL,
                "definition/tables/Sales.tmdl": tableTMDL,
            ]
        )

        try PBIPWriter.write(doc, to: pbipURL)

        let fm = FileManager.default
        #expect(fm.fileExists(atPath: pbipURL.path))
        #expect(fm.fileExists(atPath: dir.appendingPathComponent("Sales.Report/definition.pbir").path))
        #expect(fm.fileExists(atPath: dir.appendingPathComponent("Sales.SemanticModel/definition.pbism").path))

        let loaded = try PBIPReader.read(pbipFileURL: pbipURL)
        #expect(loaded.name == "Sales")
        #expect(loaded.manifest.version == "1.0")
        #expect(loaded.reportFiles["definition/report.json"] == reportJSON)
        #expect(loaded.reportFiles["definition/pages/p1/page.json"] == pageJSON)
        #expect(loaded.tmdlFiles["model.tmdl"] == modelTMDL)
        #expect(loaded.tmdlFiles["tables/Sales.tmdl"] == tableTMDL)

        // Reading by enclosing folder also finds Sales.pbip
        let loadedByDir = try PBIPReader.read(pbipFileURL: dir)
        #expect(loadedByDir.name == "Sales")
    }

    @Test func pbitWriterAndReaderExcludesBinaryDataModelAndExtractsParameters() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("bipro-pbit-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let pbitURL = dir.appendingPathComponent("Template.pbit")

        let schemaObj: [String: Any] = [
            "name": "SemanticModel",
            "compatibilityLevel": 1567,
            "model": [
                "culture": "en-US",
                "tables": [
                    ["name": "Orders", "columns": [["name": "OrderID", "dataType": "int64"]]],
                ],
                "expressions": [
                    [
                        "name": "RegionParam",
                        "kind": "m",
                        "description": "Default sales region",
                        "expression": "\"APAC\" meta [IsParameterQuery=true, Type=\"Text\", IsParameterQueryRequired=true]",
                    ],
                ],
            ],
        ]
        let utf8 = try JSONSerialization.data(withJSONObject: schemaObj, options: [.sortedKeys])
        var utf16 = Data([0xFF, 0xFE])
        utf16.append(String(decoding: utf8, as: UTF8.self).data(using: .utf16LittleEndian)!)

        let reportBytes = Data(#"{"id":0,"sections":[]}"#.utf8)
        let pkg = PBITPackage(
            dataModelSchemaJSON: utf16,
            reportParts: [
                "Report/definition/report.json": reportBytes,
                "DataModel": Data([0xDE, 0xAD, 0xBE, 0xEF]), // MUST be stripped by PBITWriter!
                "SecurityBindings": Data([0x01, 0x02]),       // MUST be stripped by PBITWriter!
            ]
        )

        try PBITWriter.write(pkg, to: pbitURL)

        // Verify ZIP structure has NO DataModel and NO SecurityBindings
        let zip = try ZipArchive(data: Data(contentsOf: pbitURL))
        #expect(zip.entry("DataModel") == nil)
        #expect(zip.entry("SecurityBindings") == nil)
        #expect(zip.entry("DataModelSchema") != nil)

        // Round-trip read
        let loaded = try PBITReader.read(pbitURL: pbitURL)
        #expect(loaded.reportParts["Report/definition/report.json"] == reportBytes)
        #expect(loaded.parameters.count == 1)
        #expect(loaded.parameters.first?.name == "RegionParam")
        #expect(loaded.parameters.first?.defaultValue == "APAC")
    }
}
