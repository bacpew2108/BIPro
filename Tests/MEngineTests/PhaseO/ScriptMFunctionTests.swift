import ColumnStore
import Foundation
import Testing
@testable import MEngine

@Suite("PhaseO — Nhóm 1 (O1-05): Python.Execute & R.Execute trong MEngine", .serialized)
struct ScriptMFunctionTests {
    @Test("MLibrary đăng ký đầy đủ Python.Execute và R.Execute")
    func libraryRegistration() {
        #expect(MLibrary.hasBinding("Python.Execute"))
        #expect(MLibrary.hasBinding("R.Execute"))
    }

    @Test("StepFactory sinh bước Python.Execute / R.Execute khớp REA Microsoft.Mashup.Document.dll")
    func stepFactoryGeneratesCanonicalM() {
        let pySteps = StepFactory.steps(for: .runPythonScript(script: "output = dataset"), after: "Changed Type", existingNames: ["Source", "Changed Type"])
        #expect(pySteps.count == 1)
        #expect(pySteps[0].name == "Run Python script")
        #expect(pySteps[0].expression == #"Python.Execute("output = dataset", [dataset = #"Changed Type"])"#)

        let rSteps = StepFactory.steps(for: .runRScript(script: "output <- dataset"), after: "Changed Type", existingNames: ["Source", "Changed Type"])
        #expect(rSteps.count == 1)
        #expect(rSteps[0].name == "Run R script")
        #expect(rSteps[0].expression == #"R.Execute("output <- dataset", [dataset = #"Changed Type"])"#)
    }

    @Test("Python.Execute chặn thực thi khi chưa bật tin cậy opt-in")
    func blocksUntrustedExecution() async throws {
        MScriptRuntimeConfig.shared.resetTrustForTesting()
        let m = """
        let
            Source = #table({"A", "B"}, {{"x", 10}, {"y", 20}}),
            Ran = Python.Execute("output = dataset", [dataset = Source])
        in
            Ran
        """
        do {
            _ = try await MEvaluator(environment: MEnvironment()).evaluate(source: m, upTo: nil, rowLimit: nil)
            Issue.record("Expected untrusted Python.Execute to throw")
        } catch let error as MError {
            #expect(error.message.contains("tin cậy") || error.message.lowercased().contains("trust"))
        }
    }

    @Test("Python.Execute chạy thành công khi đã xác nhận tin cậy và trả về bảng [Name, Value]")
    func runsTrustedPythonScript() async throws {
        MScriptRuntimeConfig.shared.resetTrustForTesting()
        let script = """
        output = [{"Item": r["Item"], "DoubleVal": int(r["Val"]) * 2} for r in (dataset.to_dict("records") if hasattr(dataset, "to_dict") else dataset)]
        """
        MScriptRuntimeConfig.shared.trust(language: .python, script: script)
        let m = """
        let
            Source = #table({"Item", "Val"}, {{"Alpha", 5}, {"Beta", 12}}),
            Ran = Python.Execute(\(StepFactory.quote(script)), [dataset = Source]),
            Output = Ran{[Name="output"]}[Value]
        in
            Output
        """
        let result = try await MEvaluator(environment: MEnvironment()).evaluate(source: m, upTo: nil, rowLimit: nil)
        guard case .table(let table) = result else {
            Issue.record("Expected MTable from Python.Execute")
            return
        }
        #expect(table.rowCount == 2)
        #expect(table.columns.map(\.name) == ["Item", "DoubleVal"])
    }
}
