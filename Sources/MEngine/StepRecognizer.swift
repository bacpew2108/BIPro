// Phase K1-04: đọc ngược bước M thành `StepCommand` (tương ứng `TryAccess` của các `*Formula` trong Desktop 2.160).
// Dùng AST từ `MParser.parse`, đảm bảo `recognize(steps(for: c))` trả lệnh chuẩn (cùng mã M) và trả `nil` cho M không nhận ra.

import ColumnStore
import Foundation

extension StepFactory {
    /// Đọc ngược 1 (hoặc 2, với lệnh tách cột kèm Changed Type) bước M sau `previous` thành `StepCommand`.
    /// Trả `nil` nếu biểu thức là M viết tay không khớp lệnh nào.
    public static func recognize(_ steps: [MStep], after previous: String,
                                 currentQuery: String? = nil) -> StepCommand? {
        guard !steps.isEmpty, steps.count <= 2 else { return nil }
        guard let firstExpr = try? MParser.parse(steps[0].expression) else { return nil }

        // Nhóm 2 bước: Split + Changed Type sinh tự động.
        if steps.count == 2 {
            guard let splitCmd = recognizeSplit(firstExpr, previous: previous),
                  let secondExpr = try? MParser.parse(steps[1].expression),
                  case .changeType(let changes, nil)? = recognizeSingle(secondExpr, rawExpression: steps[1].expression, previous: steps[0].name, currentQuery: currentQuery),
                  !changes.isEmpty,
                  changes.allSatisfy({ $0.type == .text }) else {
                return nil
            }
            let expectedCols: [String]
            switch splitCmd {
            case .splitByDelimiter(let column, _, let into, _, _, let target):
                expectedCols = target == .rows ? [column] : into
            case .splitByPositions(_, _, let into),
                 .splitByRepeatedLengths(_, _, let into):
                expectedCols = into
            default:
                return nil
            }
            guard changes.map(\.column) == expectedCols else { return nil }
            return splitCmd
        }

        return recognizeSingle(firstExpr, rawExpression: steps[0].expression, previous: previous, currentQuery: currentQuery)
    }

    /// Nhận dạng lệnh bắt đầu tại `index` trong danh sách bước; trả cả số bước thuộc lệnh (2 với Split + Changed Type, 1 với lệnh khác).
    public static func recognizeAt(_ steps: [MStep], index: Int, currentQuery: String? = nil) -> (command: StepCommand, span: Int)? {
        guard index > 0, steps.indices.contains(index) else { return nil }
        let previous = steps[index - 1].name
        if index + 1 < steps.count,
           let cmd = recognize([steps[index], steps[index + 1]], after: previous, currentQuery: currentQuery) {
            return (cmd, 2)
        }
        if let cmd = recognize([steps[index]], after: previous, currentQuery: currentQuery) {
            return (cmd, 1)
        }
        return nil
    }

    // MARK: - Single step recognition

    private static func recognizeSingle(_ expr: MExpression, rawExpression: String, previous: String, currentQuery: String?) -> StepCommand? {
        // 1. Drill down: Prev[col] hoặc Prev{row}[col]
        if case .fieldAccess(let base, let col, false) = expr {
            if isRef(base, previous) {
                return .drillDown(column: col, row: nil)
            }
            if case .itemAccess(let inner, let idxExpr, false) = base,
               isRef(inner, previous),
               let row = intLiteral(idxExpr), row >= 0 {
                return .drillDown(column: col, row: row)
            }
        }

        // 2. let ... in ... đặc thù (splitByTransition, keepDuplicates)
        if case .letIn(let bindings, let body) = expr {
            if let splitTrans = recognizeSplitTransition(bindings: bindings, body: body, previous: previous) {
                return splitTrans
            }
            if let keepDup = recognizeKeepDuplicates(bindings: bindings, body: body, previous: previous) {
                return keepDup
            }
            return nil
        }

        // 3. Lời gọi hàm chuẩn: Func(args...)
        guard case .invoke(.identifier(let fn, _), let args, _) = expr else { return nil }

        switch fn {
        case "Table.PromoteHeaders":
            guard args.count >= 1, isRef(args[0], previous) else { return nil }
            return .promoteHeaders

        case "Table.TransformColumnTypes":
            guard (2...3).contains(args.count), isRef(args[0], previous),
                  let changes = parseTypeChanges(args[1]) else { return nil }
            let culture: String? = args.count == 3 ? textLiteral(args[2]) : nil
            if args.count == 3 && culture == nil { return nil }
            return .changeType(changes, culture: culture)

        case "Table.Sort":
            guard args.count == 2, isRef(args[0], previous), let keys = parseSortKeys(args[1]) else { return nil }
            return .sortRows(keys)

        case "Table.RemoveColumns":
            guard args.count == 2, isRef(args[0], previous), let cols = textList(args[1]) else { return nil }
            return .removeColumns(cols)

        case "Table.SelectColumns":
            guard args.count == 2, isRef(args[0], previous), let cols = textList(args[1]) else { return nil }
            return .selectColumns(cols)

        case "Table.ReorderColumns":
            guard args.count == 2, isRef(args[0], previous), let cols = textList(args[1]) else { return nil }
            return .reorderColumns(cols)

        case "Table.DuplicateColumn":
            guard args.count == 3, isRef(args[0], previous),
                  let col = textLiteral(args[1]), let newName = textLiteral(args[2]) else { return nil }
            return .duplicateColumn(column: col, newName: newName)

        case "Table.RenameColumns":
            guard args.count == 2, isRef(args[0], previous), let renames = parseRenames(args[1]) else { return nil }
            return .renameColumns(renames)

        case "Table.ReplaceValue":
            guard args.count == 5, isRef(args[0], previous),
                  let oldLit = parseLiteral(args[1]),
                  let newLit = parseLiteral(args[2]),
                  case .identifier(let replacer, _) = args[3],
                  let cols = textList(args[4]) else { return nil }
            let wholeValue: Bool
            if replacer == "Replacer.ReplaceText" {
                wholeValue = false
            } else if replacer == "Replacer.ReplaceValue" {
                if case .text = oldLit, case .text = newLit { wholeValue = true } else { wholeValue = false }
            } else {
                return nil
            }
            return .replaceValue(old: oldLit, new: newLit, columns: cols, wholeValue: wholeValue)

        case "Table.ReplaceErrorValues":
            guard args.count == 2, isRef(args[0], previous), let reps = parseErrorReplacements(args[1]) else { return nil }
            return .replaceErrors(reps)

        case "Table.SelectRows":
            guard args.count == 2, isRef(args[0], previous) else { return nil }
            return recognizeSelectRows(predicate: args[1], previous: previous)

        case "Table.AddIndexColumn":
            guard (4...5).contains(args.count), isRef(args[0], previous),
                  let start = intLiteral(args[2]), let step = intLiteral(args[3]) else { return nil }
            return .addIndexColumn(start: start, step: step)

        case "Table.AddColumn":
            guard (3...4).contains(args.count), isRef(args[0], previous),
                  let name = textLiteral(args[1]) else { return nil }
            return recognizeAddColumn(name: name, bodyExpr: args[2], typeExpr: args.count == 4 ? args[3] : nil, rawExpression: rawExpression)

        case "Table.ReverseRows":
            guard args.count == 1, isRef(args[0], previous) else { return nil }
            return .reverseRows

        case "Table.FillDown":
            guard args.count == 2, isRef(args[0], previous), let cols = textList(args[1]) else { return nil }
            return .fillDown(cols)

        case "Table.FillUp":
            guard args.count == 2, isRef(args[0], previous), let cols = textList(args[1]) else { return nil }
            return .fillUp(cols)

        case "Table.SplitColumn":
            return recognizeSplit(expr, previous: previous)

        case "Table.TransformColumns":
            guard args.count == 2, isRef(args[0], previous) else { return nil }
            return recognizeTransformColumns(args[1])

        case "Table.Group":
            guard args.count == 3, isRef(args[0], previous),
                  let keys = textList(args[1]),
                  let aggs = parseGroupAggregates(args[2]) else { return nil }
            return .groupBy(keys: keys, aggregates: aggs)

        case "Table.Transpose":
            guard args.count == 1, isRef(args[0], previous) else { return nil }
            return .transpose

        case "Table.RowCount":
            guard args.count == 1, isRef(args[0], previous) else { return nil }
            return .countRows

        case "Table.UnpivotOtherColumns":
            guard args.count == 4, isRef(args[0], previous),
                  let keep = textList(args[1]),
                  let attr = textLiteral(args[2]), let val = textLiteral(args[3]) else { return nil }
            return .unpivotOtherColumns(keep: keep, attribute: attr, value: val)

        case "Table.Unpivot":
            guard args.count == 4, isRef(args[0], previous),
                  let cols = textList(args[1]),
                  let attr = textLiteral(args[2]), let val = textLiteral(args[3]) else { return nil }
            return .unpivotSelectedColumns(cols, attribute: attr, value: val)

        case "Table.Pivot":
            return recognizePivot(args: args, previous: previous)

        case "Table.Distinct":
            guard args.count == 2, isRef(args[0], previous), let cols = textList(args[1]) else { return nil }
            return .removeDuplicates(cols)

        case "Table.FirstN":
            guard args.count == 2, isRef(args[0], previous), let n = intLiteral(args[1]) else { return nil }
            return .keepTopRows(n)

        case "Table.LastN":
            guard args.count == 2, isRef(args[0], previous), let n = intLiteral(args[1]) else { return nil }
            return .keepBottomRows(n)

        case "Table.Range":
            guard args.count == 3, isRef(args[0], previous),
                  let offset = intLiteral(args[1]), let count = intLiteral(args[2]) else { return nil }
            return .keepRowRange(offset: offset, count: count)

        case "Table.Skip":
            guard args.count == 2, isRef(args[0], previous), let n = intLiteral(args[1]) else { return nil }
            return .removeTopRows(n)

        case "Table.RemoveLastN":
            guard args.count == 2, isRef(args[0], previous), let n = intLiteral(args[1]) else { return nil }
            return .removeBottomRows(n)

        case "Table.AlternateRows":
            guard args.count == 4, isRef(args[0], previous),
                  let offset = intLiteral(args[1]), let remove = intLiteral(args[2]), let keep = intLiteral(args[3]) else { return nil }
            return .removeAlternateRows(offset: offset, remove: remove, keep: keep)

        case "Table.SelectRowsWithErrors":
            guard (1...2).contains(args.count), isRef(args[0], previous) else { return nil }
            let cols = args.count == 2 ? (textList(args[1]) ?? []) : []
            if args.count == 2 && textList(args[1]) == nil { return nil }
            return .keepErrorRows(cols)

        case "Table.RemoveRowsWithErrors":
            guard (1...2).contains(args.count), isRef(args[0], previous) else { return nil }
            let cols = args.count == 2 ? (textList(args[1]) ?? []) : []
            if args.count == 2 && textList(args[1]) == nil { return nil }
            return .removeErrorRows(cols)

        case "Table.NestedJoin":
            guard args.count == 6, isRef(args[0], previous),
                  let leftKeys = textList(args[1]),
                  case .identifier(let other, _) = args[2],
                  let rightKeys = textList(args[3]),
                  let newCol = textLiteral(args[4]),
                  let kind = parseJoinKind(args[5]) else { return nil }
            return .merge(otherQuery: other, leftKeys: leftKeys, rightKeys: rightKeys, kind: kind, newColumn: newCol, fuzzy: nil)

        case "Table.FuzzyNestedJoin":
            guard (6...7).contains(args.count), isRef(args[0], previous),
                  let leftKeys = textList(args[1]),
                  case .identifier(let other, _) = args[2],
                  let rightKeys = textList(args[3]),
                  let newCol = textLiteral(args[4]),
                  let kind = parseJoinKind(args[5]) else { return nil }
            let fuzzy = args.count == 7 ? (parseFuzzyRecord(args[6]) ?? FuzzyMergeOptions()) : FuzzyMergeOptions()
            return .merge(otherQuery: other, leftKeys: leftKeys, rightKeys: rightKeys, kind: kind, newColumn: newCol, fuzzy: fuzzy)

        case "Table.ExpandTableColumn":
            guard args.count == 4, isRef(args[0], previous),
                  let col = textLiteral(args[1]),
                  let names = textList(args[2]),
                  let renamed = textList(args[3]), names.count == renamed.count else { return nil }
            let prefixed = renamed == names.map { "\(col).\($0)" }
            guard prefixed || renamed == names else { return nil }
            return .expandColumn(column: col, names: names, prefixed: prefixed)

        case "Table.ExpandRecordColumn":
            guard args.count == 4, isRef(args[0], previous),
                  let col = textLiteral(args[1]),
                  let fields = textList(args[2]),
                  let renamed = textList(args[3]), fields.count == renamed.count else { return nil }
            let prefixed = renamed == fields.map { "\(col).\($0)" }
            guard prefixed || renamed == fields else { return nil }
            return .expandRecord(column: col, fields: fields, prefixed: prefixed)

        case "Table.ExpandListColumn":
            guard args.count == 2, isRef(args[0], previous), let col = textLiteral(args[1]) else { return nil }
            return .expandList(column: col)

        case "Table.Combine":
            guard args.count == 1, case .list(let items) = args[0], items.count >= 2,
                  isRef(items[0], previous) else { return nil }
            var others: [String] = []
            for item in items.dropFirst() {
                guard case .identifier(let name, _) = item else { return nil }
                if name == previous, let currentQuery {
                    others.append(currentQuery)
                } else {
                    others.append(name)
                }
            }
            return .append(queries: others)

        default:
            return nil
        }
    }

    // MARK: - Sub-recognizers

    private static func recognizeSplit(_ expr: MExpression, previous: String) -> StepCommand? {
        // Split to Rows: Table.ExpandListColumn(Table.TransformColumns(prev, {{col, splitter, ...}}), col)
        if case .invoke(.identifier("Table.ExpandListColumn", _), let eArgs, _) = expr,
           eArgs.count == 2,
           let col = textLiteral(eArgs[1]),
           case .invoke(.identifier("Table.TransformColumns", _), let tArgs, _) = eArgs[0],
           tArgs.count == 2, isRef(tArgs[0], previous),
           case .list(let ops) = tArgs[1], ops.count == 1,
           case .list(let opParts) = ops[0], opParts.count >= 2,
           textLiteral(opParts[0]) == col,
           let (delim, pos, qStyle) = parseDelimiterSplitter(opParts[1]) {
            return .splitByDelimiter(column: col, delimiter: delim, into: [], position: pos, quoteStyle: qStyle, target: .rows)
        }
        guard case .invoke(.identifier("Table.SplitColumn", _), let args, _) = expr,
              args.count == 4, isRef(args[0], previous),
              let col = textLiteral(args[1]),
              let into = textList(args[3]),
              case .invoke(.identifier(let splitter, _), let sArgs, _) = args[2] else { return nil }
        if let (delim, pos, qStyle) = parseDelimiterSplitter(args[2]) {
            return .splitByDelimiter(column: col, delimiter: delim, into: into, position: pos, quoteStyle: qStyle, target: .columns)
        }
        switch splitter {
        case "Splitter.SplitTextByPositions":
            guard sArgs.count == 1, case .list(let posExprs) = sArgs[0] else { return nil }
            let positions = posExprs.compactMap(intLiteral)
            guard positions.count == posExprs.count else { return nil }
            return .splitByPositions(column: col, positions: positions, into: into)
        case "Splitter.SplitTextByRepeatedLengths":
            guard sArgs.count == 1, let len = intLiteral(sArgs[0]) else { return nil }
            return .splitByRepeatedLengths(column: col, length: len, into: into)
        default:
            return nil
        }
    }

    private static func parseDelimiterSplitter(_ expr: MExpression) -> (String, SplitDelimiterPosition, SplitQuoteStyle)? {
        guard case .invoke(.identifier(let splitter, _), let sArgs, _) = expr else { return nil }
        func parseQuote(_ expr: MExpression?) -> SplitQuoteStyle {
            if case .identifier("QuoteStyle.None", _)? = expr { return .none }
            return .csv
        }
        switch splitter {
        case "Splitter.SplitTextByDelimiter":
            guard !sArgs.isEmpty, let delim = textLiteral(sArgs[0]) else { return nil }
            return (delim, .everyOccurrence, parseQuote(sArgs.count > 1 ? sArgs[1] : nil))
        case "Splitter.SplitTextByEachDelimiter":
            guard !sArgs.isEmpty, let delims = textList(sArgs[0]), let delim = delims.first else { return nil }
            let q = parseQuote(sArgs.count > 1 ? sArgs[1] : nil)
            let fromEnd: Bool = {
                if sArgs.count > 2, case .logical(let b) = sArgs[2] { return b }
                return false
            }()
            return (delim, fromEnd ? .rightmost : .leftmost, q)
        default:
            return nil
        }
    }

    private static func recognizeSplitTransition(bindings: [MBinding], body: MExpression, previous: String) -> StepCommand? {
        guard case .invoke(.identifier("Table.SplitColumn", _), let args, _) = body,
              args.count == 4, isRef(args[0], previous),
              let col = textLiteral(args[1]),
              case .identifier(let splitVar, _) = args[2],
              let splitBind = bindings.first(where: { $0.name == splitVar }),
              case .invoke(.identifier("Splitter.SplitTextByCharacterTransition", _), let tArgs, _) = splitBind.value,
              tArgs.count == 2 else { return nil }
        let a0 = tArgs[0], a1 = tArgs[1]
        let isDigitList: (MExpression) -> Bool = {
            if case .list(let items) = $0, items.count == 1, case .range(.text("0"), .text("9")) = items[0] { return true }
            return false
        }
        let isNonDigitFn: (MExpression) -> Bool = {
            if case .function(_, _, .unary(.not, .invoke(.identifier("List.Contains", _), _, _))) = $0 { return true }
            return false
        }
        let isLowerFn: (MExpression) -> Bool = {
            if case .function(_, _, .binary(.and, .binary(.equal, .invoke(.identifier("Text.Lower", _), _, _), _), _)) = $0 { return true }
            return false
        }
        let isUpperFn: (MExpression) -> Bool = {
            if case .function(_, _, .binary(.and, .binary(.equal, .invoke(.identifier("Text.Upper", _), _, _), _), _)) = $0 { return true }
            return false
        }
        if isLowerFn(a0) && isUpperFn(a1) { return .splitByTransition(column: col, transition: .lowercaseToUppercase) }
        if isUpperFn(a0) && isLowerFn(a1) { return .splitByTransition(column: col, transition: .uppercaseToLowercase) }
        if isDigitList(a0) && isNonDigitFn(a1) { return .splitByTransition(column: col, transition: .digitToNonDigit) }
        if isNonDigitFn(a0) && isDigitList(a1) { return .splitByTransition(column: col, transition: .nonDigitToDigit) }
        return nil
    }

    private static func recognizeKeepDuplicates(bindings: [MBinding], body: MExpression, previous: String) -> StepCommand? {
        guard case .invoke(.identifier("Table.RemoveColumns", _), let rArgs, _) = body,
              rArgs.count == 2,
              case .invoke(.identifier("Table.NestedJoin", _), let jArgs, _) = rArgs[0],
              jArgs.count == 6, isRef(jArgs[0], previous),
              let keys = textList(jArgs[1]),
              case .invoke(.identifier("Table.SelectRows", _), let sArgs, _) = jArgs[2],
              sArgs.count == 2,
              case .invoke(.identifier("Table.Group", _), let gArgs, _) = sArgs[0],
              gArgs.count == 3, isRef(gArgs[0], previous) else { return nil }
        return .keepDuplicates(keys)
    }

    private static func recognizeSelectRows(predicate: MExpression, previous: String) -> StepCommand? {
        // 1. Remove Blank Rows: (row) => List.Count(List.Select(Record.FieldNames(row), ...)) > 0
        if case .function(let params, _, .binary(.greater, .invoke(.identifier("List.Count", _), let cArgs, _), .number(0))) = predicate,
           params.count == 1,
           cArgs.count == 1,
           case .invoke(.identifier("List.Select", _), let sArgs, _) = cArgs[0],
           !sArgs.isEmpty,
           case .invoke(.identifier("Record.FieldNames", _), _, _) = sArgs[0] {
            return .removeBlankRows
        }

        // 2. Extreme / relative date with `let` bindings: let latest = List.Max(Prev[Col]) in each ...
        if case .letIn(let bindings, .function(let params, _, let body)) = predicate,
           params.count == 1, params[0].name == "_" {
            var extremeVars: [String: (column: String, latest: Bool)] = [:]
            for b in bindings {
                if case .invoke(.identifier(let fn, _), let a, _) = b.value,
                   (fn == "List.Max" || fn == "List.Min"), a.count == 1,
                   case .fieldAccess(let base, let col, false) = a[0], isRef(base, previous) {
                    extremeVars[b.name] = (col, fn == "List.Max")
                }
            }
            if !extremeVars.isEmpty {
                // Một điều kiện đơn `each [Col] = latest` -> filterExtreme hoặc filterRows
                if case .binary(let op, let lhs, .identifier(let vName, _)) = body,
                   (op == .equal || op == .notEqual),
                   let col = implicitField(lhs),
                   let info = extremeVars[vName], info.column == col, bindings.count == 1 {
                    return .filterExtreme(column: col, latest: info.latest, excludes: op == .notEqual)
                }
                if let parsed = parseFilterClauses(body, extremeVars: extremeVars) {
                    return parsed
                }
            }
            return nil
        }

        guard case .function(let params, _, let body) = predicate, params.count == 1, params[0].name == "_" else { return nil }

        // 3. Remove Empty: [c] <> null and [c] <> ""
        if case .binary(.and,
                        .binary(.notEqual, let l1, .null),
                        .binary(.notEqual, let l2, .text(""))) = body,
           let c1 = implicitField(l1), let c2 = implicitField(l2), c1 == c2 {
            return .removeEmpty(column: c1)
        }

        // 4. Filter clauses (basic & advanced, equals/exclude/operators/date relative)
        return parseFilterClauses(body, extremeVars: [:])
    }

    private static func parseFilterClauses(_ expr: MExpression,
                                           extremeVars: [String: (column: String, latest: Bool)]) -> StepCommand? {
        // Bỏ tách cây `and`/`or` trái-liên-kết thành danh sách (join?, atom).
        var flat: [(join: FilterJoin?, expr: MExpression)] = []
        func collect(_ node: MExpression, incomingJoin: FilterJoin?) {
            switch node {
            case .binary(.and, let l, let r):
                collect(l, incomingJoin: incomingJoin)
                collect(r, incomingJoin: .and)
            case .binary(.or, let l, let r):
                collect(l, incomingJoin: incomingJoin)
                collect(r, incomingJoin: .or)
            default:
                flat.append((incomingJoin, node))
            }
        }
        collect(expr, incomingJoin: nil)
        guard !flat.isEmpty else { return nil }

        var clauses: [(col: String, clause: FilterClause)] = []
        for (idx, item) in flat.enumerated() {
            guard let (col, cl) = parseFilterAtom(item.expr, extremeVars: extremeVars) else { return nil }
            var copy = cl
            copy.join = idx == 0 ? nil : item.join
            clauses.append((col, copy))
        }

        let firstCol = clauses[0].col
        let allSameCol = clauses.allSatisfy { $0.col == firstCol }
        let joins = clauses.dropFirst().compactMap { $0.clause.join }
        let uniformJoin: FilterJoin = joins.allSatisfy({ $0 == .or }) && !joins.isEmpty ? .or : .and
        let isUniform = joins.isEmpty || joins.allSatisfy { $0 == uniformJoin }

        // Trả `filterRows` với cấu trúc tối giản khớp `StepFactory.steps(for: .filterRows(...))`.
        let finalClauses: [FilterClause] = clauses.enumerated().map { idx, item in
            var c = item.clause
            c.column = allSameCol ? nil : item.col
            c.join = (idx == 0 || isUniform) ? nil : item.clause.join
            return c
        }
        return .filterRows(column: firstCol, clauses: finalClauses, join: uniformJoin)
    }

    private static func parseFilterAtom(_ expr: MExpression,
                                        extremeVars: [String: (column: String, latest: Bool)]) -> (String, FilterClause)? {
        switch expr {
        case .binary(let op, let lhs, let rhs):
            // Date.QuarterOfYear([c]) = N / Date.Month([c]) = N
            if op == .equal, case .invoke(.identifier(let fn, _), let a, _) = lhs, a.count == 1,
               let col = implicitField(a[0]), let num = intLiteral(rhs) {
                if fn == "Date.QuarterOfYear" {
                    return (col, FilterClause(op: .isInQuarter, period: .number(num)))
                }
                if fn == "Date.Month" {
                    return (col, FilterClause(op: .isInMonth, period: .number(num)))
                }
            }
            guard let col = implicitField(lhs) else { return nil }
            // Extreme variable
            if case .identifier(let vName, _) = rhs, let info = extremeVars[vName], info.column == col,
               (op == .equal || op == .notEqual) {
                let fop: FilterOperator = info.latest ? (op == .notEqual ? .isNotLatest : .isLatest) : (op == .notEqual ? .isNotEarliest : .isEarliest)
                return (col, FilterClause(op: fop))
            }
            guard let lit = parseLiteral(rhs) else { return nil }
            let fop: FilterOperator
            switch op {
            case .equal: fop = .equals
            case .notEqual: fop = .notEquals
            case .greater: fop = .greaterThan
            case .greaterOrEqual: fop = .greaterThanOrEqual
            case .less: fop = .lessThan
            case .lessOrEqual: fop = .lessThanOrEqual
            default: return nil
            }
            return (col, FilterClause(op: fop, value: lit))

        case .unary(.not, let inner):
            guard case .invoke(.identifier(let fn, _), let a, _) = inner, a.count == 2,
                  let col = implicitField(a[0]), let lit = parseLiteral(a[1]) else { return nil }
            switch fn {
            case "Text.StartsWith": return (col, FilterClause(op: .notBeginsWith, value: lit))
            case "Text.EndsWith": return (col, FilterClause(op: .notEndsWith, value: lit))
            case "Text.Contains": return (col, FilterClause(op: .notContains, value: lit))
            default: return nil
            }

        case .invoke(.identifier(let fn, _), let a, _):
            if a.count == 2, let col = implicitField(a[0]), let lit = parseLiteral(a[1]) {
                switch fn {
                case "Text.StartsWith": return (col, FilterClause(op: .beginsWith, value: lit))
                case "Text.EndsWith": return (col, FilterClause(op: .endsWith, value: lit))
                case "Text.Contains": return (col, FilterClause(op: .contains, value: lit))
                default:
                    if let (relOp, unit) = parseRelativeNDateFn(fn) {
                        return (col, FilterClause(op: relOp, value: lit, unit: unit))
                    }
                    return nil
                }
            }
            if a.count == 1, let col = implicitField(a[0]), let (relOp, period) = parseRelativePeriodDateFn(fn) {
                return (col, FilterClause(op: relOp, period: period))
            }
            return nil

        default:
            return nil
        }
    }

    private static func parseRelativeNDateFn(_ fn: String) -> (FilterOperator, DateUnit)? {
        for unit in DateUnit.allCases {
            if fn == "\(unit.namespace).IsInNextN\(unit.mName)s" { return (.isInNext, unit) }
            if fn == "\(unit.namespace).IsInPreviousN\(unit.mName)s" { return (.isInPrevious, unit) }
        }
        return nil
    }

    private static func parseRelativePeriodDateFn(_ fn: String) -> (FilterOperator, DatePeriod)? {
        if fn == "Date.IsInYearToDate" { return (.isInYear, .yearToDate) }
        let unitMap: [(FilterOperator, DateUnit)] = [
            (.isInYear, .year), (.isInQuarter, .quarter), (.isInMonth, .month), (.isInWeek, .week),
            (.isInDay, .day), (.isInHour, .hour), (.isInMinute, .minute), (.isInSecond, .second),
        ]
        for (op, unit) in unitMap {
            if fn == "\(unit.namespace).IsInPrevious\(unit.mName)" { return (op, .previous) }
            if fn == "\(unit.namespace).IsInCurrent\(unit.mName)" { return (op, .current) }
            if fn == "\(unit.namespace).IsInNext\(unit.mName)" { return (op, .next) }
        }
        return nil
    }

    private static func recognizeAddColumn(name: String, bodyExpr: MExpression, typeExpr: MExpression?, rawExpression: String) -> StepCommand? {
        guard case .function(let params, _, let body) = bodyExpr, params.count == 1, params[0].name == "_" else { return nil }

        // 1. Conditional Column: each if ... then ... else ...
        if case .ifThenElse = body, typeExpr == nil,
           let (clauses, otherwise) = parseConditionalChain(body) {
            return .conditionalColumn(name: name, clauses: clauses, otherwise: otherwise)
        }

        // 2. Combine numbers: each List.Sum({[A], [B]}) / List.Product({[A], [B]})
        if case .invoke(.identifier(let fn, _), let a, _) = body,
           (fn == "List.Sum" || fn == "List.Product"), a.count == 1,
           case .list(let items) = a[0], items.count > 1 {
            let cols = items.compactMap(implicitField)
            if cols.count == items.count {
                return .combineNumbers(columns: cols, product: fn == "List.Product", name: name)
            }
        }

        // 3. Extract Text (Add Column)
        if let (col, kind) = parseExtractTextBody(body, usesImplicitField: true) {
            return .extractText(column: col, kind: kind, newColumnName: name)
        }

        // 4. Extract Date (Add Column)
        if case .invoke(.identifier(let fn, _), let a, _) = body, a.count == 1,
           let col = implicitField(a[0]),
           let kind = DateExtractKind.allCases.first(where: { $0.functionName == fn }) {
            return .extractDate(column: col, kind: kind, newColumnName: name)
        }

        // 5. Invoke Custom Function: each MyFunc(arg1, arg2) với tên hàm không chứa dấu chấm (truy vấn hàm người dùng).
        if typeExpr == nil,
           case .invoke(.identifier(let fn, _), let callArgs, _) = body,
           !fn.contains("."), !MLibrary.hasBinding(fn) {
            var parsedArgs: [FunctionArgument] = []
            var valid = true
            for (idx, argExpr) in callArgs.enumerated() {
                if let col = implicitField(argExpr) {
                    parsedArgs.append(FunctionArgument(parameter: "param\(idx + 1)", value: .column(col)))
                } else if let lit = parseLiteral(argExpr) {
                    parsedArgs.append(FunctionArgument(parameter: "param\(idx + 1)", value: .literal(lit)))
                } else if case .identifier(let q, _) = argExpr {
                    parsedArgs.append(FunctionArgument(parameter: "param\(idx + 1)", value: .query(q)))
                } else {
                    valid = false; break
                }
            }
            if valid {
                return .invokeFunction(name: name, function: fn, arguments: parsedArgs)
            }
        }

        // 6. Custom Column: Table.AddColumn(Prev, "Name", each <formula>)
        if typeExpr == nil, let formula = extractEachBodyText(from: rawExpression) {
            return .addCustomColumn(name: name, formula: formula)
        }
        return nil
    }

    private static func parseConditionalChain(_ expr: MExpression) -> ([ConditionalClause], ConditionalOperand)? {
        var clauses: [ConditionalClause] = []
        var current = expr
        while case .ifThenElse(let cond, let yes, let no) = current {
            guard let (col, op, rhs) = parseConditionalPredicate(cond),
                  let result = parseConditionalOperand(yes) else { return nil }
            clauses.append(ConditionalClause(column: col, op: op, compareTo: rhs, result: result))
            current = no
        }
        guard !clauses.isEmpty, let otherwise = parseConditionalOperand(current) else { return nil }
        return (clauses, otherwise)
    }

    private static func parseConditionalPredicate(_ expr: MExpression) -> (String, FilterOperator, ConditionalOperand)? {
        switch expr {
        case .binary(let op, let lhs, let rhs):
            guard let col = implicitField(lhs), let operand = parseConditionalOperand(rhs) else { return nil }
            let fop: FilterOperator
            switch op {
            case .equal: fop = .equals
            case .notEqual: fop = .notEquals
            case .greater: fop = .greaterThan
            case .greaterOrEqual: fop = .greaterThanOrEqual
            case .less: fop = .lessThan
            case .lessOrEqual: fop = .lessThanOrEqual
            default: return nil
            }
            return (col, fop, operand)
        case .unary(.not, .invoke(.identifier(let fn, _), let a, _)):
            guard a.count == 2, let col = implicitField(a[0]), let operand = parseConditionalOperand(a[1]) else { return nil }
            switch fn {
            case "Text.StartsWith": return (col, .notBeginsWith, operand)
            case "Text.EndsWith": return (col, .notEndsWith, operand)
            case "Text.Contains": return (col, .notContains, operand)
            default: return nil
            }
        case .invoke(.identifier(let fn, _), let a, _):
            guard a.count == 2, let col = implicitField(a[0]), let operand = parseConditionalOperand(a[1]) else { return nil }
            switch fn {
            case "Text.StartsWith": return (col, .beginsWith, operand)
            case "Text.EndsWith": return (col, .endsWith, operand)
            case "Text.Contains": return (col, .contains, operand)
            default: return nil
            }
        default:
            return nil
        }
    }

    private static func parseConditionalOperand(_ expr: MExpression) -> ConditionalOperand? {
        if let col = implicitField(expr) { return .column(col) }
        if let lit = parseLiteral(expr) { return .literal(lit) }
        return nil
    }

    private static func recognizeTransformColumns(_ spec: MExpression) -> StepCommand? {
        guard case .list(let items) = spec, !items.isEmpty else { return nil }

        // 1. Format (1 hoặc nhiều cột dùng chung Text.Lower / Upper / Proper / Trim / Clean)
        let formatMap: [String: TextFormat] = [
            "Text.Lower": .lowercase, "Text.Upper": .uppercase,
            "Text.Proper": .capitalizeEachWord, "Text.Trim": .trim, "Text.Clean": .clean,
        ]
        var fmtCols: [String] = []
        var detectedFmt: TextFormat? = nil
        var allFormat = true
        for item in items {
            guard case .list(let parts) = item, parts.count >= 2,
                  let col = textLiteral(parts[0]),
                  case .identifier(let fn, _) = parts[1],
                  let fmt = formatMap[fn] else { allFormat = false; break }
            if let prev = detectedFmt, prev != fmt { allFormat = false; break }
            detectedFmt = fmt
            fmtCols.append(col)
        }
        if allFormat, let fmt = detectedFmt { return .format(fmt, columns: fmtCols) }

        // 2. Một cột: extractText / extractDate
        if items.count == 1, case .list(let parts) = items[0], parts.count >= 2, let col = textLiteral(parts[0]) {
            if case .identifier(let fn, _) = parts[1], !fn.isEmpty,
               let dKind = DateExtractKind.allCases.first(where: { !$0.functionName.isEmpty && $0.functionName == fn }) {
                return .extractDate(column: col, kind: dKind, newColumnName: nil)
            }
            if case .function(let params, _, let body) = parts[1], params.count == 1, params[0].name == "_",
               let (_, tKind) = parseExtractTextBody(body, usesImplicitField: false) {
                return .extractText(column: col, kind: tKind, newColumnName: nil)
            }
        }
        return nil
    }

    private static func parseExtractTextBody(_ body: MExpression, usesImplicitField: Bool) -> (String, TextExtractKind)? {
        guard case .invoke(.identifier(let fn, _), let a, _) = body, !a.isEmpty else { return nil }
        let col: String
        if usesImplicitField {
            guard let c = implicitField(a[0]) else { return nil }
            col = c
        } else {
            guard case .identifier("_", _) = a[0] else { return nil }
            col = ""
        }
        switch fn {
        case "Text.Length":
            guard a.count == 1 else { return nil }
            return (col, .length)
        case "Text.Start":
            guard a.count == 2, let n = intLiteral(a[1]) else { return nil }
            return (col, .firstCharacters(n))
        case "Text.End":
            guard a.count == 2, let n = intLiteral(a[1]) else { return nil }
            return (col, .lastCharacters(n))
        case "Text.BeforeDelimiter":
            guard a.count == 2, let d = textLiteral(a[1]) else { return nil }
            return (col, .beforeDelimiter(d))
        case "Text.AfterDelimiter":
            guard a.count == 2, let d = textLiteral(a[1]) else { return nil }
            return (col, .afterDelimiter(d))
        case "Text.BetweenDelimiters":
            guard a.count == 3, let s = textLiteral(a[1]), let e = textLiteral(a[2]) else { return nil }
            return (col, .betweenDelimiters(start: s, end: e))
        default:
            return nil
        }
    }

    private static func recognizePivot(args: [MExpression], previous: String) -> StepCommand? {
        guard (4...5).contains(args.count),
              let attr = textLiteral(args[2]),
              let val = textLiteral(args[3]) else { return nil }
        let convertToText: Bool
        if isRef(args[0], previous) {
            convertToText = false
        } else if case .invoke(.identifier("Table.TransformColumnTypes", _), let tArgs, _) = args[0],
                  tArgs.count == 2, isRef(tArgs[0], previous),
                  let changes = parseTypeChanges(tArgs[1]),
                  changes == [ColumnTypeChange(column: attr, type: .text)] {
            convertToText = true
        } else {
            return nil
        }
        let agg: PivotAggregation
        if args.count == 5 {
            guard case .identifier(let fn, _) = args[4], let parsed = PivotAggregation(rawValue: fn) else { return nil }
            agg = parsed
        } else {
            agg = .noAggregation
        }
        return .pivot(attributeColumn: attr, valueColumn: val, aggregation: agg, convertAttributeToText: convertToText)
    }

    // MARK: - Primitive AST Helpers

    private static func isRef(_ expr: MExpression, _ name: String) -> Bool {
        if case .identifier(let n, _) = expr { return n == name }
        return false
    }

    private static func implicitField(_ expr: MExpression) -> String? {
        if case .fieldAccess(.identifier("_", _), let name, false) = expr { return name }
        return nil
    }

    private static func textLiteral(_ expr: MExpression) -> String? {
        if case .text(let s) = expr { return s }
        return nil
    }

    private static func intLiteral(_ expr: MExpression) -> Int? {
        switch expr {
        case .number(let d) where d.isFinite && d == d.rounded(): return Int(d)
        case .unary(.negate, .number(let d)) where d.isFinite && d == d.rounded(): return -Int(d)
        default: return nil
        }
    }

    private static func textList(_ expr: MExpression) -> [String]? {
        guard case .list(let items) = expr else { return nil }
        let out = items.compactMap(textLiteral)
        return out.count == items.count ? out : nil
    }

    private static func parseLiteral(_ expr: MExpression) -> MLiteral? {
        switch expr {
        case .null: return .null
        case .logical(let b): return .logical(b)
        case .number(let d): return .number(d)
        case .unary(.negate, .number(let d)): return .number(-d)
        case .text(let s): return .text(s)
        case .invoke(.identifier(let fn, _), let a, _):
            switch fn {
            case "#date":
                guard a.count == 3, let y = intLiteral(a[0]), let m = intLiteral(a[1]), let d = intLiteral(a[2]),
                      let serial = MDates.serial(year: y, month: m, day: d) else { return nil }
                return .date(serial)
            case "#datetime":
                guard a.count == 6, let y = intLiteral(a[0]), let m = intLiteral(a[1]), let d = intLiteral(a[2]),
                      let h = intLiteral(a[3]), let mi = intLiteral(a[4]), let s = numberLiteral(a[5]),
                      let day = MDates.serial(year: y, month: m, day: d) else { return nil }
                return .dateTime(day + (Double(h * 3600 + mi * 60) + s) / 86_400)
            case "#time":
                guard a.count == 3, let h = intLiteral(a[0]), let mi = intLiteral(a[1]), let s = numberLiteral(a[2]) else { return nil }
                return .time((Double(h * 3600 + mi * 60) + s) / 86_400)
            case "#duration":
                guard a.count == 4, let days = intLiteral(a[0]), let h = intLiteral(a[1]), let mi = intLiteral(a[2]), let s = numberLiteral(a[3]) else { return nil }
                return .duration(Double(days) + (Double(h * 3600 + mi * 60) + s) / 86_400)
            case "#datetimezone":
                guard a.count == 8, let y = intLiteral(a[0]), let m = intLiteral(a[1]), let d = intLiteral(a[2]),
                      let h = intLiteral(a[3]), let mi = intLiteral(a[4]), let s = numberLiteral(a[5]),
                      let oh = intLiteral(a[6]), let om = intLiteral(a[7]),
                      let day = MDates.serial(year: y, month: m, day: d) else { return nil }
                return .dateTimeZone(day + (Double(h * 3600 + mi * 60) + s) / 86_400, offsetMinutes: oh * 60 + om)
            default:
                return nil
            }
        default:
            return nil
        }
    }

    private static func numberLiteral(_ expr: MExpression) -> Double? {
        switch expr {
        case .number(let d): return d
        case .unary(.negate, .number(let d)): return -d
        default: return nil
        }
    }

    private static func parseColumnType(_ expr: MExpression) -> MColumnType? {
        switch expr {
        case .type(.primitive(let p)):
            switch p {
            case "text": return .text
            case "number": return .decimal
            case "date": return .date
            case "datetime": return .dateTime
            case "datetimezone": return .dateTimeZone
            case "time": return .time
            case "duration": return .duration
            case "logical": return .logical
            case "binary": return .binary
            case "any": return .any
            default: return nil
            }
        case .identifier(let id, _):
            switch id {
            case "Int64.Type": return .wholeNumber
            case "Currency.Type": return .fixedDecimal
            case "Percentage.Type": return .percentage
            default: return nil
            }
        default:
            return nil
        }
    }

    private static func parseTypeChanges(_ expr: MExpression) -> [ColumnTypeChange]? {
        guard case .list(let items) = expr else { return nil }
        var out: [ColumnTypeChange] = []
        for item in items {
            guard case .list(let pair) = item, pair.count == 2,
                  let col = textLiteral(pair[0]), let t = parseColumnType(pair[1]) else { return nil }
            out.append(ColumnTypeChange(column: col, type: t))
        }
        return out
    }

    private static func parseSortKeys(_ expr: MExpression) -> [SortKey]? {
        guard case .list(let items) = expr else { return nil }
        var out: [SortKey] = []
        for item in items {
            guard case .list(let pair) = item, pair.count == 2,
                  let col = textLiteral(pair[0]),
                  case .identifier(let ord, _) = pair[1] else { return nil }
            if ord == "Order.Ascending" { out.append(SortKey(column: col, descending: false)) }
            else if ord == "Order.Descending" { out.append(SortKey(column: col, descending: true)) }
            else { return nil }
        }
        return out
    }

    private static func parseRenames(_ expr: MExpression) -> [ColumnRename]? {
        guard case .list(let items) = expr else { return nil }
        var out: [ColumnRename] = []
        for item in items {
            guard case .list(let pair) = item, pair.count == 2,
                  let old = textLiteral(pair[0]), let new = textLiteral(pair[1]) else { return nil }
            out.append(ColumnRename(old: old, new: new))
        }
        return out
    }

    private static func parseErrorReplacements(_ expr: MExpression) -> [ErrorReplacement]? {
        guard case .list(let items) = expr else { return nil }
        var out: [ErrorReplacement] = []
        for item in items {
            guard case .list(let pair) = item, pair.count == 2,
                  let col = textLiteral(pair[0]), let val = parseLiteral(pair[1]) else { return nil }
            out.append(ErrorReplacement(column: col, value: val))
        }
        return out
    }

    private static func parseGroupAggregates(_ expr: MExpression) -> [GroupAggregate]? {
        guard case .list(let items) = expr else { return nil }
        var out: [GroupAggregate] = []
        for item in items {
            guard case .list(let parts) = item, parts.count >= 2,
                  let name = textLiteral(parts[0]),
                  case .function(let params, _, let body) = parts[1],
                  params.count == 1, params[0].name == "_" else { return nil }
            if case .identifier("_", _) = body {
                var fields: [MTypeFieldExpr] = []
                if parts.count >= 3, case .type(.table(let tableFields)) = parts[2] {
                    fields = tableFields
                }
                out.append(GroupAggregate(name: name, operation: .allRows(sourceColumns: fields)))
                continue
            }
            guard case .invoke(.identifier(let fn, _), let a, _) = body, a.count == 1 else { return nil }
            switch fn {
            case "Table.RowCount":
                if case .identifier("_", _) = a[0] {
                    out.append(GroupAggregate(name: name, operation: .countRows))
                } else if case .invoke(.identifier("Table.Distinct", _), let dArgs, _) = a[0],
                          dArgs.count == 1, case .identifier("_", _) = dArgs[0] {
                    out.append(GroupAggregate(name: name, operation: .countDistinctRows))
                } else { return nil }
            case "List.Sum":
                guard let col = implicitField(a[0]) else { return nil }
                out.append(GroupAggregate(name: name, operation: .sum, column: col))
            case "List.Average":
                guard let col = implicitField(a[0]) else { return nil }
                out.append(GroupAggregate(name: name, operation: .average, column: col))
            case "List.Median":
                guard let col = implicitField(a[0]) else { return nil }
                out.append(GroupAggregate(name: name, operation: .median, column: col))
            case "List.Min":
                guard let col = implicitField(a[0]) else { return nil }
                out.append(GroupAggregate(name: name, operation: .min, column: col))
            case "List.Max":
                guard let col = implicitField(a[0]) else { return nil }
                out.append(GroupAggregate(name: name, operation: .max, column: col))
            default:
                return nil
            }
        }
        return out
    }

    private static func parseJoinKind(_ expr: MExpression) -> JoinChoice? {
        guard case .identifier(let raw, _) = expr else { return nil }
        return JoinChoice(rawValue: raw)
    }

    private static func parseFuzzyRecord(_ expr: MExpression) -> FuzzyMergeOptions? {
        guard case .record(let fields) = expr else { return nil }
        var opts = FuzzyMergeOptions()
        for field in fields {
            switch field.name {
            case "Threshold":
                if let n = numberLiteral(field.value) { opts.threshold = n }
            case "IgnoreCase":
                if case .logical(let b) = field.value { opts.ignoreCase = b }
            case "IgnoreSpace":
                if case .logical(let b) = field.value { opts.matchByCombiningTextParts = b }
            default:
                break
            }
        }
        return opts
    }

    /// Tách nguyên văn biểu thức sau `each` trong `Table.AddColumn(Prev, "Name", each <formula>)`.
    private static func extractEachBodyText(from raw: String) -> String? {
        guard let tokens = try? MLexer.tokenize(raw) else { return nil }
        let chars = Array(raw.unicodeScalars)
        // Tìm `each` ở độ sâu ngoặc 1 (bên trong lời gọi `Table.AddColumn(...)`).
        var depth = 0
        var eachIdx: Int? = nil
        var closeParenIdx: Int? = nil
        for (i, tok) in tokens.enumerated() {
            switch tok.kind {
            case .symbol("("), .symbol("["), .symbol("{"): depth += 1
            case .symbol(")"), .symbol("]"), .symbol("}"):
                if depth == 1, tok.kind == .symbol(")"), eachIdx != nil {
                    closeParenIdx = i
                }
                depth -= 1
            case .keyword("each"):
                if depth == 1 && eachIdx == nil { eachIdx = i }
            default: break
            }
        }
        guard let e = eachIdx, let c = closeParenIdx, e + 1 < c else { return nil }
        let start = tokens[e + 1].start
        let end = tokens[c - 1].end
        guard start < end, end <= chars.count else { return nil }
        return String(String.UnicodeScalarView(chars[start..<end])).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
