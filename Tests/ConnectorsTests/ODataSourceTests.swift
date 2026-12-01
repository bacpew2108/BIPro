import ColumnStore
import Foundation
import Testing
@testable import Connectors

private struct MockODataTransport: ODataTransport {
    let responses: [String: Data]

    func fetch(url: URL, headers: [String: String], auth: WebAuthConfig) async throws -> WebHTTPResponse {
        guard let data = responses[url.absoluteString] else {
            throw SourceError.unreadable("Missing mock URL: \(url.absoluteString)")
        }
        return WebHTTPResponse(data: data, statusCode: 200, contentType: "application/json")
    }
}

@Suite("Phase O Nhóm 4 — OData Connector (O4-02)")
struct ODataSourceTests {
    @Test func parsesEdmxMetadataAndLoadsV4WithNextLink() async throws {
        let base = "https://odata.example.com/v4"
        let edmx = """
        <?xml version="1.0" encoding="utf-8"?>
        <edmx:Edmx Version="4.0" xmlns:edmx="http://docs.oasis-open.org/odata/ns/edmx">
          <edmx:DataServices>
            <Schema Namespace="Demo" xmlns="http://docs.oasis-open.org/odata/ns/edm">
              <EntityContainer Name="Container">
                <EntitySet Name="Products" EntityType="Demo.Product" />
                <EntitySet Name="Orders" EntityType="Demo.Order" />
              </EntityContainer>
            </Schema>
          </edmx:DataServices>
        </edmx:Edmx>
        """
        let page1 = """
        {
          "@odata.context": "\(base)/$metadata#Products",
          "value": [
            { "ID": 1, "Name": "Cà phê", "Price": 45.5 },
            { "ID": 2, "Name": "Trà sen", "Price": 30.0 }
          ],
          "@odata.nextLink": "\(base)/Products?$skip=2"
        }
        """
        let page2 = """
        {
          "value": [
            { "ID": 3, "Name": "Bánh mì", "Price": 25.0 }
          ]
        }
        """
        let transport = MockODataTransport(responses: [
            "\(base)/$metadata": Data(edmx.utf8),
            "\(base)/Products": Data(page1.utf8),
            "\(base)/Products?$skip=2": Data(page2.utf8),
        ])

        let source = ODataSource(serviceURL: URL(string: base)!, transport: transport)
        let sets = try await source.listEntitySets()
        #expect(sets.map(\.name) == ["Products", "Orders"])

        let table = try await source.fetchEntitySet("Products")
        #expect(table.rowCount == 3)
        #expect(table.columns.map(\.name).contains("Name"))
        let nameIdx = try #require(table.columns.firstIndex { $0.name == "Name" })
        #expect(table.value(row: 0, column: nameIdx) == .string("Cà phê"))
        #expect(table.value(row: 2, column: nameIdx) == .string("Bánh mì"))
    }

    @Test func loadsODataV3DResultsAndGuardsAgainstNextLinkLoops() async throws {
        let base = "https://odata.example.com/v3"
        let page1 = """
        {
          "d": {
            "results": [
              { "Code": "A1", "Qty": 10 }
            ],
            "__next": "\(base)/Items"
          }
        }
        """
        let transport = MockODataTransport(responses: [
            "\(base)/Items": Data(page1.utf8),
        ])
        let source = ODataSource(serviceURL: URL(string: base)!, transport: transport)
        let table = try await source.fetchEntitySet("Items")
        // Self-referencing __next must stop cleanly after visiting page 1 once
        #expect(table.rowCount == 1)
    }
}
