// Phase F, T056: xem trước theo bước với bộ nhớ đệm. Mỗi bước được tính một lần từ kết quả đầy đủ của các bước trước (không từ
// bản đã cắt `rowLimit`); đổi một bước thì chỉ tính lại từ bước đó. Nhận diện bước đổi bằng chữ ký (tên và biểu thức của mọi bước từ đầu).

import PBIXKit
import ColumnStore

public actor MPreviewCache {
    private let environment: MEnvironment
    private var entries: [Int: (signature: String, value: MValue)] = [:]
    private var generation = 0
    private var analyzedQuery: MQuery?
    private var sequentialStepCount = 0
    private var replayedValues: [Int: MValue] = [:]
    /// Số bước tính tuần tự ở lần `preview` gần nhất (0 khi trúng bộ nhớ đệm). Cho test và số đo.
    public private(set) var lastEvaluatedStepCount = 0

    /// `environment` mang nguồn dữ liệu và hàm ngoài thư viện (ví dụ `Excel.Workbook` do ứng dụng gắn vào).
    public init(environment: MEnvironment) {
        self.environment = environment
    }

    /// Chạy cây M đầy đủ để giữ ngữ nghĩa lazy và tham chiếu tới binding nằm sau.
    /// Khi chuỗi bước tới đích là tuần tự sạch (mỗi bước buộc đọc bước liền trước, không trỏ tới chính nó hay bước sau),
    /// tính lặp từng bước để giữ độ sâu ngăn xếp O(1), tránh tràn stack 512 KB trên luồng cooperative với truy vấn nhiều bước.
    public func replay(_ query: MQuery, upTo step: String? = nil, rowLimit: Int? = nil) async throws -> MValue {
        let targetName = step ?? query.resultName
        if let targetIndex = query.steps.firstIndex(where: { $0.name == targetName }),
           targetIndex < Self.sequentialPrefixLength(query) {
            var bindings = environment.bindings
            for k in 0...targetIndex {
                try Task.checkCancellation()
                var env = environment
                env.bindings = bindings
                let single = MQuery(steps: [query.steps[k]], resultName: query.steps[k].name)
                let limit = (k == targetIndex) ? rowLimit : nil
                let value = try await MEvaluator(environment: env).evaluate(source: single.source, rowLimit: limit)
                bindings[query.steps[k].name] = value
            }
            if let value = bindings[targetName] {
                return Self.limited(value, to: rowLimit)
            }
        }
        return try await MEvaluator(environment: environment).evaluate(source: query.source, upTo: step, rowLimit: rowLimit)
    }

    /// Giá trị của bước `stepIndex`; bảng thì cắt còn `rowLimit` dòng đầu (`nil` = đủ). Bước lỗi ném `MError`.
    public func preview(_ query: MQuery, stepIndex: Int, rowLimit: Int? = ColumnProfiler.defaultRowLimit,
                        preserveLazyEvaluation: Bool = false) async throws -> MValue {
        guard query.steps.indices.contains(stepIndex) else {
            throw MError.expression(lt("Bước thứ \(stepIndex + 1) không có trong truy vấn", "Step \(stepIndex + 1) isn't in the query"))
        }
        generation += 1
        let mine = generation
        if preserveLazyEvaluation {
            if analyzedQuery != query {
                analyzedQuery = query
                sequentialStepCount = Self.sequentialPrefixLength(query)
                replayedValues.removeAll()
            }
            if stepIndex >= sequentialStepCount || replayedValues[stepIndex] != nil {
                return Self.limited(try await lazyValue(query, stepIndex: stepIndex, generation: mine), to: rowLimit)
            }
        }
        do {
            return Self.limited(try await sequentialValue(query, stepIndex: stepIndex, generation: mine), to: rowLimit)
        } catch {
            guard preserveLazyEvaluation, !Task.isCancelled else { throw error }
            // Giữ thứ tự và thông báo lỗi của M khi một bước trong chuỗi không tính được.
            return Self.limited(try await lazyValue(query, stepIndex: stepIndex, generation: mine), to: rowLimit)
        }
    }

    private func lazyValue(_ query: MQuery, stepIndex: Int, generation mine: Int) async throws -> MValue {
        if mine == generation { lastEvaluatedStepCount = 0 }
        if analyzedQuery == query, let value = replayedValues[stepIndex] { return value }
        let value = try await replay(query, upTo: query.steps[stepIndex].name)
        if mine == generation, !Task.isCancelled { replayedValues[stepIndex] = value }
        return value
    }

    private func sequentialValue(_ query: MQuery, stepIndex: Int, generation mine: Int) async throws -> MValue {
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
        return value
    }

    private static func limited(_ value: MValue, to rowLimit: Int?) -> MValue {
        if let rowLimit, case .table(let table) = value { return .table(table.prefix(rowLimit)) }
        return value
    }

    /// Tính tuần tự nếu bước phải đọc bước liền trước và không trỏ tới binding hiện tại hoặc phía sau.
    /// Dùng token để phát hiện cả tham chiếu kiểu trong `as`/`is` và tham chiếu bên trong hàm.
    private static func sequentialPrefixLength(_ query: MQuery) -> Int {
        var remaining = Set(query.steps.map(\.name))
        guard remaining.count == query.steps.count else { return 0 }
        for (index, step) in query.steps.enumerated() {
            guard let tokens = try? MLexer.tokenize(step.expression), !tokens.contains(where: { token in
                switch token.kind {
                case .identifier(let name), .quotedIdentifier(let name): remaining.contains(name)
                default: false
                }
            }) else { return index }
            if index > 0 {
                guard let expression = try? MParser.parse(step.expression),
                      requires(query.steps[index - 1].name, in: expression) else { return index }
            }
            remaining.remove(step.name)
        }
        return query.steps.count
    }

    private static func requires(_ name: String, in expression: MExpression) -> Bool {
        switch expression {
        case .identifier(let reference, _):
            reference == name
        case .invoke(let callee, let arguments, _):
            requires(name, in: callee) || arguments.contains { requires(name, in: $0) }
        case .fieldAccess(let base, _, _), .itemAccess(let base, _, _), .unary(_, let base):
            requires(name, in: base)
        default:
            false
        }
    }

    public func reset() {
        generation += 1
        entries.removeAll()
        analyzedQuery = nil
        replayedValues.removeAll()
        lastEvaluatedStepCount = 0
    }
}
