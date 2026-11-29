// G-7: `...` cuối kiểu bản ghi là dấu kiểu mở của M, không phải tên trường.
import Testing
@testable import MEngine

@Suite struct OpenRecordTypeTests {
    @Test(arguments: [("type [A = text, ...]", ["A"]), ("type [...]", []), ("type [A, optional B = number, ...]", ["A", "B"])])
    func openMarkerIsNotAField(source: String, names: [String]) async throws {
        let value = try await MEvaluator(environment: MEnvironment()).evaluate(source: source)
        guard case .type(let type) = value else { Issue.record("không ra kiểu: \(value)"); return }
        #expect(type.kind == .record)
        #expect(type.fields.map(\.name) == names)
    }

    @Test(arguments: ["type table [A = text, ...]", "type [..., A = text]", "type [A = text, ... = number]",
                      "type [A = text, optional ...]", "type [A = text, B ...]"])
    func markerElsewhereIsASyntaxError(source: String) {
        #expect(throws: (any Error).self) { try MParser.parse(source) }
    }

    @Test func quotedDotsStayAFieldName() async throws {
        let value = try await MEvaluator(environment: MEnvironment()).evaluate(source: #"type [#"..." = text]"#)
        guard case .type(let type) = value else { Issue.record("không ra kiểu: \(value)"); return }
        #expect(type.fields.map(\.name) == ["..."])
    }
}
