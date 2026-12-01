import Testing
@testable import MEngine

@Suite("Phase O Nhóm 4 — List.Generate (O4-02)")
struct ListGenerateTests {
    private func eval(_ code: String) async throws -> MValue {
        try await MEvaluator(environment: MEnvironment()).evaluate(source: code, upTo: nil, rowLimit: nil)
    }

    @Test func generatesSequenceWithThreeArguments() async throws {
        let code = "List.Generate(() => 1, each _ <= 5, each _ + 1)"
        let value = try await eval(code)
        guard case .list(let items) = value else {
            Issue.record("Expected list, got \(value)")
            return
        }
        #expect(items == [.number(1), .number(2), .number(3), .number(4), .number(5)])
    }

    @Test func generatesProjectedRecordsWithFourArguments() async throws {
        let code = """
        List.Generate(
            () => [i = 0, v = 10],
            each [i] < 4,
            each [i = [i] + 1, v = [v] + 5],
            each [v]
        )
        """
        let value = try await eval(code)
        guard case .list(let items) = value else {
            Issue.record("Expected list, got \(value)")
            return
        }
        #expect(items == [.number(10), .number(15), .number(20), .number(25)])
    }

    @Test func returnsEmptyListWhenInitialConditionIsFalse() async throws {
        let code = "List.Generate(() => 10, each _ < 5, each _ + 1)"
        let value = try await eval(code)
        guard case .list(let items) = value else {
            Issue.record("Expected list, got \(value)")
            return
        }
        #expect(items.isEmpty)
    }
}
