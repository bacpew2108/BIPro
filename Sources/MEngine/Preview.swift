// Phase F, T056: xem trước theo bước với bộ nhớ đệm. Mỗi bước được tính một lần từ kết quả đầy đủ của các bước trước (không từ
// bản đã cắt `rowLimit`); đổi một bước thì chỉ tính lại từ bước đó. Nhận diện bước đổi bằng chữ ký (tên và biểu thức của mọi bước từ đầu).

import PBIXKit
import ColumnStore

public actor MPreviewCache {
    private let environment: MEnvironment
    private var entries: [Int: (signature: String, value: MValue)] = [:]
    private var generation = 0
    /// Số bước vừa phải tính ở lần `preview` gần nhất (0 khi trúng bộ nhớ đệm). Cho test và số đo.
    public private(set) var lastEvaluatedStepCount = 0

    /// `environment` mang nguồn dữ liệu và hàm ngoài thư viện (ví dụ `Excel.Workbook` do ứng dụng gắn vào).
    public init(environment: MEnvironment) {
        self.environment = environment
    }

    /// Chạy cây M đầy đủ để giữ ngữ nghĩa lazy và tham chiếu tới binding nằm sau.
    public func replay(_ query: MQuery, upTo step: String? = nil, rowLimit: Int? = nil) async throws -> MValue {
        try await MEvaluator(environment: environment).evaluate(source: query.source, upTo: step, rowLimit: rowLimit)
    }

    /// Giá trị của bước `stepIndex`; bảng thì cắt còn `rowLimit` dòng đầu (`nil` = đủ). Bước lỗi ném `MError`.
    public func preview(_ query: MQuery, stepIndex: Int, rowLimit: Int? = ColumnProfiler.defaultRowLimit) async throws -> MValue {
        guard query.steps.indices.contains(stepIndex) else {
            throw MError.expression(lt("Bước thứ \(stepIndex + 1) không có trong truy vấn", "Step \(stepIndex + 1) isn't in the query"))
        }
        generation += 1
        let mine = generation
        var signatures: [String] = []
        var running = ""
        for step in query.steps { running += "\u{1}\(step.name)\u{2}\(step.expression)"; signatures.append(running) }
        var evaluated = entries.filter { index, entry in signatures.indices.contains(index) && entry.signature == signatures[index] }

        var evaluatedStepCount = 0
        defer {
            if mine == generation, !Task.isCancelled {
                entries = evaluated
                lastEvaluatedStepCount = evaluatedStepCount
            }
        }
        let start = (0...stepIndex).first { evaluated[$0] == nil } ?? stepIndex + 1
        for k in start...max(start, stepIndex) where k <= stepIndex {
            try Task.checkCancellation()
            var env = environment
            for j in 0..<k { if let earlier = evaluated[j] { env.bindings[query.steps[j].name] = earlier.value } }
            let single = MQuery(steps: [query.steps[k]], resultName: query.steps[k].name)
            let value = try await MEvaluator(environment: env).evaluate(source: single.source)
            evaluated[k] = (signatures[k], value)
            evaluatedStepCount += 1
        }
        guard let value = evaluated[stepIndex]?.value else {
            throw MError.expression(lt("Không có kết quả xem trước", "No preview result"))
        }
        if let rowLimit, case .table(let table) = value { return .table(table.prefix(rowLimit)) }
        return value
    }

    public func reset() {
        generation += 1
        entries.removeAll()
        lastEvaluatedStepCount = 0
    }
}
