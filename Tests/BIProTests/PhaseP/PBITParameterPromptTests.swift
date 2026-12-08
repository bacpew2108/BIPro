import Foundation
import PBIXKit
import Testing
@testable import BIPro

@Suite("Phase P Hướng D — PBIT Parameter Prompt & Schema Injection (P4-01)")
struct PBITParameterPromptTests {
    @Test func injectsUserParameterValuesIntoUTF16DataModelSchema() throws {
        let schemaObj: [String: Any] = [
            "name": "SemanticModel",
            "compatibilityLevel": 1567,
            "model": [
                "culture": "en-US",
                "tables": [],
                "expressions": [
                    [
                        "name": "Region",
                        "kind": "m",
                        "expression": "\"US\" meta [IsParameterQuery=true, Type=\"Text\", IsParameterQueryRequired=true]",
                    ],
                    [
                        "name": "MinSales",
                        "kind": "m",
                        "expression": "100 meta [IsParameterQuery=true, Type=\"Number\", IsParameterQueryRequired=true]",
                    ],
                ],
            ],
        ]
        let utf8 = try JSONSerialization.data(withJSONObject: schemaObj, options: [.sortedKeys])
        let utf16 = String(decoding: utf8, as: UTF8.self).data(using: .utf16LittleEndian)!

        let specs = [PBITParameterSpec(name: "Region", type: .text), PBITParameterSpec(name: "MinSales", type: .number)]
        let updated = try PBITParameterInjector.inject(values: ["Region": "Vietnam", "MinSales": "2500"], specs: specs, into: utf16)
        let decodedStr = String(decoding: updated, as: UTF8.self)
        #expect(decodedStr.contains(#"\"Vietnam\" meta"#))
        #expect(decodedStr.contains("2500 meta"))
    }
}
