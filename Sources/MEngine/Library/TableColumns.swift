// Phase F: Thư viện hàm M nhóm cột (Table.PromoteHeaders, Table.TransformColumnTypes, ...).
import PBIXKit
import Foundation
import ColumnStore

public enum TableColumnsLibrary {
    public static let functions: [MFunction] = [
        MFunction(
            name: "Table.PromoteHeaders",
            parameters: [MParameter(name: "table"), MParameter(name: "options", isOptional: true)],
            observed: true
        ) { args in
            let table = try args.table(0, "Table.PromoteHeaders")
            guard table.rowCount > 0 else { return .table(table) }

            // Lấy dòng đầu tiên làm tên cột
            var seenNames = Set<String>()
            var newHeaders: [String] = []

            for c in 0..<table.columns.count {
                var headerName = "Column\(c + 1)"
                if table.error(row: 0, column: c) == nil {
                    let cell = MTables.cell(table, row: 0, column: c)
                    switch cell {
                    case .text(let s):
                        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty { headerName = trimmed }
                    case .number(let d):
                        if d == d.rounded() && abs(d) < 9.2e18 {
                            headerName = String(Int64(d))
                        } else {
                            headerName = String(format: "%g", d)
                        }
                    case .currency(let cur):
                        let d = Double(cur) / 10_000
                        headerName = d == d.rounded() ? String(Int64(d)) : String(format: "%g", d)
                    case .logical(let b):
                        headerName = b ? "true" : "false"
                    default:
                        break
                    }
                }
                var finalName = headerName
                var suffix = 1
                while seenNames.contains(finalName) {
                    finalName = "\(headerName)_\(suffix)"
                    suffix += 1
                }
                seenNames.insert(finalName)
                newHeaders.append(finalName)
            }

            // Cắt từ dòng 1 trở đi
            let remainingRows = Array(1..<table.rowCount)
            var newColumns: [TableColumn] = []
            newColumns.reserveCapacity(table.columns.count)

            for (c, col) in table.columns.enumerated() {
                let data = col.data
                let slicedData: ColumnData
                switch data.type {
                case .integer:
                    slicedData = ColumnBuilder.integers(remainingRows.map { if case .integer(let v) = data.value(at: $0) { v } else { nil } })
                case .currency:
                    slicedData = ColumnBuilder.currency(remainingRows.map { if case .currency(let v) = data.value(at: $0) { v } else { nil } })
                case .double:
                    slicedData = ColumnBuilder.doubles(remainingRows.map { if case .double(let v) = data.value(at: $0) { v } else { nil } })
                case .dateTime:
                    slicedData = ColumnBuilder.dateTimes(remainingRows.map { if case .dateTime(let v) = data.value(at: $0) { v } else { nil } })
                case .boolean:
                    slicedData = ColumnBuilder.booleans(remainingRows.map { if case .boolean(let v) = data.value(at: $0) { v } else { nil } })
                case .string:
                    slicedData = ColumnBuilder.strings(remainingRows.map { if case .string(let v) = data.value(at: $0) { v } else { nil } })
                }
                newColumns.append(TableColumn(name: newHeaders[c], data: slicedData))
            }

            // Dịch errorMask giảm 1 dòng (dòng 0 bị bỏ)
            var newMask: [Int: [Int: String]] = [:]
            for (colIdx, cellErrors) in table.errorMask {
                var colErrors: [Int: String] = [:]
                for (oldRow, msg) in cellErrors where oldRow >= 1 {
                    colErrors[oldRow - 1] = msg
                }
                if !colErrors.isEmpty {
                    newMask[colIdx] = colErrors
                }
            }

            return .table(try TableData(columns: newColumns, errorMask: newMask))
        },

        MFunction(
            name: "Table.TransformColumnTypes",
            parameters: [MParameter(name: "table"), MParameter(name: "typeTransformations"), MParameter(name: "culture", isOptional: true)],
            observed: true
        ) { args in
            let table = try args.table(0, "Table.TransformColumnTypes")
            let transList = try args.list(1, "Table.TransformColumnTypes")
            let locale = try TableColumnsTypesHelper.locale(from: args[2])

            var transforms: [String: MType] = [:]
            for item in transList {
                guard case .list(let pair) = item, pair.count >= 2, case .text(let name) = pair[0] else {
                    throw MError.expression(lt("Table.TransformColumnTypes: mỗi biến đổi phải có dạng {\"Tên cột\", Kiểu}", "Table.TransformColumnTypes: each transformation must have the form {\"Column name\", Type}"))
                }
                let type: MType
                switch pair[1] {
                case .type(let t):
                    type = t
                default:
                    throw MError.expression(lt("Table.TransformColumnTypes: kiểu không hợp lệ cho cột '\(name)'", "Table.TransformColumnTypes: invalid type for column '\(name)'"))
                }
                transforms[name] = type
            }

            var newColumns: [TableColumn] = []
            var newMask = table.errorMask

            var sources: [Int?] = []
            for (colIdx, col) in table.columns.enumerated() {
                guard let targetType = transforms[col.name] else {
                    newColumns.append(col)
                    sources.append(colIdx)
                    continue
                }
                let hasCompoundValues = table.structured[colIdx]?.values.contains { stored in
                    guard let value = stored as? MValue else { return true }
                    return MTables.placeholder(value) != nil
                } ?? false
                if hasCompoundValues || table.nested[colIdx] != nil {
                    throw MError.expression(lt("Table.TransformColumnTypes: cột '\(col.name)' chứa bản ghi, danh sách hoặc bảng; hãy mở rộng trước khi đổi kiểu", "Table.TransformColumnTypes: column '\(col.name)' contains records, lists or tables; expand it before changing the type"))
                }
                sources.append(nil)
                let newCol = try TableColumnsTypesHelper.transformColumn(
                    col: col,
                    colIdx: colIdx,
                    targetType: targetType,
                    table: table,
                    locale: locale,
                    newErrorMask: &newMask
                )
                newColumns.append(newCol)
            }

            return .table(try table.keeping(columns: newColumns, sources: sources, errorMask: newMask))
        },

        MFunction(
            name: "Table.RenameColumns",
            parameters: [MParameter(name: "table"), MParameter(name: "renames"), MParameter(name: "missingField", isOptional: true)],
            observed: true
        ) { args in
            let table = try args.table(0, "Table.RenameColumns")
            let renameList = try args.list(1, "Table.RenameColumns")

            var renameMap: [String: String] = [:]
            for item in renameList {
                guard case .list(let pair) = item, pair.count >= 2, case .text(let old) = pair[0], case .text(let new) = pair[1] else {
                    throw MError.expression(lt("Table.RenameColumns: mỗi cặp phải có dạng {\"Tên cũ\", \"Tên mới\"}", "Table.RenameColumns: each pair must have the form {\"Old name\", \"New name\"}"))
                }
                renameMap[old] = new
            }

            var newColumns: [TableColumn] = []
            for col in table.columns {
                if let newName = renameMap[col.name] {
                    newColumns.append(TableColumn(name: newName, data: col.data, sourceType: col.sourceType))
                    renameMap.removeValue(forKey: col.name)
                } else {
                    newColumns.append(col)
                }
            }

            if !renameMap.isEmpty {
                let missing = renameMap.keys.sorted().joined(separator: ", ")
                throw MError.expression(lt("Table.RenameColumns: không tìm thấy cột '\(missing)'", "Table.RenameColumns: column '\(missing)' not found"))
            }

            return .table(try table.keeping(columns: newColumns, sources: Array(table.columns.indices), errorMask: table.errorMask))
        },

        MFunction(
            name: "Table.RemoveColumns",
            parameters: [MParameter(name: "table"), MParameter(name: "columns"), MParameter(name: "missingField", isOptional: true)],
            observed: true
        ) { args in
            let table = try args.table(0, "Table.RemoveColumns")
            let toRemove = Set(try TableRowsHelper.extractColumnNames(args[1], functionName: "Table.RemoveColumns"))

            // Kiểm tra cột có tồn tại không
            for colName in toRemove {
                if table.index(ofColumn: colName) == nil {
                    throw MError.expression(lt("Table.RemoveColumns: không tìm thấy cột '\(colName)'", "Table.RemoveColumns: column '\(colName)' not found"))
                }
            }

            var newColumns: [TableColumn] = []
            var newMask: [Int: [Int: String]] = [:]
            var sources: [Int?] = []

            for (oldIdx, col) in table.columns.enumerated() {
                if toRemove.contains(col.name) { continue }
                let newIdx = newColumns.count
                newColumns.append(col)
                sources.append(oldIdx)
                if let errors = table.errorMask[oldIdx] {
                    newMask[newIdx] = errors
                }
            }

            return .table(try table.keeping(columns: newColumns, sources: sources, errorMask: newMask))
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "Table.SelectColumns",
            parameters: [MParameter(name: "table"), MParameter(name: "columns"), MParameter(name: "missingField", isOptional: true)],
            observed: false
        ) { args in
            let table = try args.table(0, "Table.SelectColumns")
            let selectedNames = try TableRowsHelper.extractColumnNames(args[1], functionName: "Table.SelectColumns")

            var newColumns: [TableColumn] = []
            var newMask: [Int: [Int: String]] = [:]
            var sources: [Int?] = []

            for name in selectedNames {
                guard let oldIdx = table.index(ofColumn: name) else {
                    throw MError.expression(lt("Table.SelectColumns: không tìm thấy cột '\(name)'", "Table.SelectColumns: column '\(name)' not found"))
                }
                let newIdx = newColumns.count
                newColumns.append(table.columns[oldIdx])
                sources.append(oldIdx)
                if let errors = table.errorMask[oldIdx] {
                    newMask[newIdx] = errors
                }
            }

            return .table(try table.keeping(columns: newColumns, sources: sources, errorMask: newMask))
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "Table.ReorderColumns",
            parameters: [MParameter(name: "table"), MParameter(name: "columnOrder"), MParameter(name: "missingField", isOptional: true)],
            observed: false
        ) { args in
            let table = try args.table(0, "Table.ReorderColumns")
            let orderedNames = try TableRowsHelper.extractColumnNames(args[1], functionName: "Table.ReorderColumns")

            var newColumns: [TableColumn] = []
            var newMask: [Int: [Int: String]] = [:]
            var seen = Set<String>()
            var sources: [Int?] = []

            for name in orderedNames {
                guard let oldIdx = table.index(ofColumn: name) else {
                    throw MError.expression(lt("Table.ReorderColumns: không tìm thấy cột '\(name)'", "Table.ReorderColumns: column '\(name)' not found"))
                }
                let newIdx = newColumns.count
                newColumns.append(table.columns[oldIdx])
                sources.append(oldIdx)
                seen.insert(name)
                if let errors = table.errorMask[oldIdx] {
                    newMask[newIdx] = errors
                }
            }

            for (oldIdx, col) in table.columns.enumerated() {
                if !seen.contains(col.name) {
                    let newIdx = newColumns.count
                    newColumns.append(col)
                    sources.append(oldIdx)
                    if let errors = table.errorMask[oldIdx] {
                        newMask[newIdx] = errors
                    }
                }
            }

            return .table(try table.keeping(columns: newColumns, sources: sources, errorMask: newMask))
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "Table.DuplicateColumn",
            parameters: [MParameter(name: "table"), MParameter(name: "column"), MParameter(name: "newColumnName"), MParameter(name: "newColumnType", isOptional: true)],
            observed: false
        ) { args in
            let table = try args.table(0, "Table.DuplicateColumn")
            let colName = try args.text(1, "Table.DuplicateColumn")
            let newName = try args.text(2, "Table.DuplicateColumn")
            guard let oldIdx = table.index(ofColumn: colName) else {
                throw MError.expression(lt("Table.DuplicateColumn: không tìm thấy cột '\(colName)'", "Table.DuplicateColumn: column '\(colName)' not found"))
            }

            var newColumns = table.columns
            let original = table.columns[oldIdx]
            let dupCol = TableColumn(name: newName, data: original.data, sourceType: original.sourceType)
            newColumns.append(dupCol)

            var newMask = table.errorMask
            if let errors = table.errorMask[oldIdx] {
                newMask[newColumns.count - 1] = errors
            }

            return .table(try TableData(columns: newColumns, errorMask: newMask))
        },

        MFunction(
            name: "Table.AddColumn",
            parameters: [MParameter(name: "table"), MParameter(name: "newColumnName"), MParameter(name: "columnGenerator"), MParameter(name: "columnType", isOptional: true)],
            observed: true
        ) { args in
            let table = try args.table(0, "Table.AddColumn")
            let newColName = try args.text(1, "Table.AddColumn")
            let generator = try args.function(2, "Table.AddColumn")
            let declaredType: MType? = args.optional(3).flatMap {
                if case .type(let t) = $0 { return t } else { return nil }
            }

            var newVals: [MValue] = []
            newVals.reserveCapacity(table.rowCount)
            for r in 0..<table.rowCount {
                let rowRecord = MTables.row(table, r)
                do {
                    newVals.append(try generator.call([rowRecord]))
                } catch let error as MError {
                    newVals.append(.error(error))
                }
            }

            let addedTable = try MTables.build(names: [newColName], types: [declaredType], columns: [newVals])
            let newIndex = table.columns.count
            var newColumns = table.columns
            newColumns.append(addedTable.columns[0])
            var newMask = table.errorMask
            if let colErrors = addedTable.errorMask[0] { newMask[newIndex] = colErrors }
            var newStructured = table.structured
            if let colStructured = addedTable.structured[0] { newStructured[newIndex] = colStructured }
            var newNested = table.nested
            if let colNested = addedTable.nested[0] { newNested[newIndex] = colNested }

            return .table(try TableData(columns: newColumns, errorMask: newMask, nested: newNested, structured: newStructured))
        },

        MFunction(
            name: "Table.AddIndexColumn",
            parameters: [MParameter(name: "table"), MParameter(name: "newColumnName"), MParameter(name: "initialValue", isOptional: true), MParameter(name: "increment", isOptional: true), MParameter(name: "columnType", isOptional: true)],
            observed: true
        ) { args in
            let table = try args.table(0, "Table.AddIndexColumn")
            let newColName = try args.text(1, "Table.AddIndexColumn")
            let initial = args.optional(2).flatMap { MOperators.number($0).map(Int64.init) } ?? 0
            let step = args.optional(3).flatMap { MOperators.number($0).map(Int64.init) } ?? 1

            var indices: [Int64?] = []
            indices.reserveCapacity(table.rowCount)
            for r in 0..<table.rowCount {
                indices.append(initial + Int64(r) * step)
            }

            let newColData = ColumnBuilder.integers(indices)
            var newColumns = table.columns
            newColumns.append(TableColumn(name: newColName, data: newColData))

            return .table(try TableData(columns: newColumns, errorMask: table.errorMask))
        },

        MFunction(
            name: "Table.SplitColumn",
            parameters: [MParameter(name: "table"), MParameter(name: "sourceColumn"), MParameter(name: "splitter"), MParameter(name: "columnNamesOrNumber", isOptional: true)],
            observed: true
        ) { args in
            let table = try args.table(0, "Table.SplitColumn")
            let srcName = try args.text(1, "Table.SplitColumn")
            let splitter = try args.function(2, "Table.SplitColumn")
            guard let srcIdx = table.index(ofColumn: srcName) else {
                throw MError.expression(lt("Table.SplitColumn: không tìm thấy cột '\(srcName)'", "Table.SplitColumn: column '\(srcName)' not found"))
            }

            let explicitNames = try args.optional(3).map {
                try TableRowsHelper.extractColumnNames($0, functionName: "Table.SplitColumn")
            }
            var splitValuesByColumn: [[String?]] = (0..<(explicitNames?.count ?? 1)).map { _ in
                var values: [String?] = []
                values.reserveCapacity(table.rowCount)
                return values
            }
            var splitErrors: [Int: String] = [:]
            for r in 0..<table.rowCount {
                var parts: [String] = []
                do {
                    let cell = MTables.cell(table, row: r, column: srcIdx)
                    if case .error(let error) = cell { throw error }
                    if case .list(let items) = try splitter.call([cell]) {
                        parts = items.compactMap { if case .text(let text) = $0 { text } else { nil } }
                    }
                } catch let error as MError {
                    splitErrors[r] = error.message
                }
                if explicitNames == nil, parts.count > splitValuesByColumn.count {
                    for _ in splitValuesByColumn.count..<parts.count {
                        splitValuesByColumn.append(Array(repeating: nil, count: r))
                    }
                }
                for column in splitValuesByColumn.indices {
                    splitValuesByColumn[column].append(column < parts.count ? parts[column] : nil)
                }
            }
            let names = explicitNames ?? StepFactory.splitColumnNames(for: srcName, count: splitValuesByColumn.count,
                                                                      existing: table.columns.map(\.name))
            let output = zip(names, splitValuesByColumn).map { name, values in
                TableColumn(name: name, data: ColumnBuilder.strings(values))
            }
            let before = Array(0..<srcIdx)
            let after = Array((srcIdx + 1)..<table.columns.count)
            let sources: [Int?] = before.map(Optional.some) + Array(repeating: nil, count: output.count) + after.map(Optional.some)
            let columns = before.map { table.columns[$0] } + output + after.map { table.columns[$0] }
            var errors: [Int: [Int: String]] = [:]
            for (index, source) in sources.enumerated() {
                if let source { errors[index] = table.errorMask[source] }
                else if !splitErrors.isEmpty { errors[index] = splitErrors }
            }
            return .table(try table.keeping(columns: columns, sources: sources, errorMask: errors))
        },

        // Phase K3-02 (Desktop 2.160, probe Đợt 2): hỗ trợ per-cell error, giữ structured/nested các cột còn lại.
        MFunction(
            name: "Table.CombineColumns",
            parameters: [MParameter(name: "table"), MParameter(name: "sourceColumns"), MParameter(name: "combiner"), MParameter(name: "column")],
            observed: true
        ) { args in
            let table = try args.table(0, "Table.CombineColumns")
            let srcNames = try TableRowsHelper.extractColumnNames(args[1], functionName: "Table.CombineColumns")
            let combiner = try args.function(2, "Table.CombineColumns")
            let newColName = try args.text(3, "Table.CombineColumns")

            let srcIndices = try srcNames.map { name -> Int in
                guard let idx = table.index(ofColumn: name) else {
                    throw MError.expression(lt("Table.CombineColumns: không tìm thấy cột '\(name)'", "Table.CombineColumns: column '\(name)' not found"))
                }
                return idx
            }
            let srcSet = Set(srcNames)
            guard let insertIdx = table.columns.firstIndex(where: { srcSet.contains($0.name) }) else {
                throw MError.expression(lt("Table.CombineColumns: danh sách cột nguồn rỗng", "Table.CombineColumns: the source column list is empty"))
            }

            var combinedVals: [MValue] = []
            combinedVals.reserveCapacity(table.rowCount)

            for r in 0..<table.rowCount {
                let rowItems: [MValue] = srcIndices.map { MTables.cell(table, row: r, column: $0) }
                do {
                    combinedVals.append(try combiner.call([.list(rowItems)]))
                } catch let error as MError {
                    combinedVals.append(.error(error))
                }
            }

            let mergedTable = try MTables.build(names: [newColName], types: [nil], columns: [combinedVals])
            var newColumns: [TableColumn] = []
            var sources: [Int?] = []
            var newMask: [Int: [Int: String]] = [:]

            for (oldIdx, col) in table.columns.enumerated() {
                if oldIdx == insertIdx {
                    let mergedIdx = newColumns.count
                    newColumns.append(mergedTable.columns[0])
                    sources.append(nil)
                    if let errs = mergedTable.errorMask[0] { newMask[mergedIdx] = errs }
                }
                if srcSet.contains(col.name) { continue }
                let newIdx = newColumns.count
                newColumns.append(col)
                sources.append(oldIdx)
                if let errs = table.errorMask[oldIdx] { newMask[newIdx] = errs }
            }

            return .table(try table.keeping(columns: newColumns, sources: sources, errorMask: newMask))
        },

        MFunction(
            name: "Table.TransformColumns",
            parameters: [MParameter(name: "table"), MParameter(name: "transformOperations"), MParameter(name: "defaultTransformation", isOptional: true), MParameter(name: "missingField", isOptional: true)],
            observed: true
        ) { args in
            let table = try args.table(0, "Table.TransformColumns")
            let opList = try args.list(1, "Table.TransformColumns")

            struct Op {
                let fn: MFunction
                let targetType: MType?
            }
            var opMap: [String: Op] = [:]

            for item in opList {
                guard case .list(let items) = item, items.count >= 2, case .text(let col) = items[0], case .function(let fn) = items[1] else {
                    throw MError.expression(lt("Table.TransformColumns: thao tác phải có dạng {\"Tên cột\", Hàm, Kiểu?}", "Table.TransformColumns: each operation must have the form {\"Column name\", Function, Type?}"))
                }
                let type: MType?
                if items.count > 2, case .type(let t) = items[2] {
                    type = t
                } else {
                    type = nil
                }
                opMap[col] = Op(fn: fn, targetType: type)
            }

            var newColumns: [TableColumn] = []
            var newMask = table.errorMask
            var newStructured = table.structured
            var newNested = table.nested

            for (colIdx, col) in table.columns.enumerated() {
                guard let op = opMap[col.name] else {
                    newColumns.append(col)
                    continue
                }
                var newVals: [MValue] = []
                newVals.reserveCapacity(table.rowCount)
                for r in 0..<table.rowCount {
                    let cur = MTables.cell(table, row: r, column: colIdx)
                    if case .error(let err) = cur {
                        newVals.append(.error(err))
                        continue
                    }
                    do {
                        let res = try op.fn.call([cur])
                        newVals.append(res)
                    } catch let error as MError {
                        newVals.append(.error(error))
                    }
                }
                let built = try MTables.build(names: [col.name], types: [op.targetType], columns: [newVals])
                newColumns.append(built.columns[0])
                newMask[colIdx] = built.errorMask[0]
                newStructured[colIdx] = built.structured[0]
                newNested[colIdx] = built.nested[0]
            }

            return .table(try TableData(columns: newColumns, errorMask: newMask, nested: newNested, structured: newStructured))
        },

        // Phase K3-01 (Desktop 2.160, probe Đợt 2): hoán vị bảng (bỏ tên cột gốc; tên cột mới Column1..ColumnN; bảng rỗng → 0 cột 0 dòng).
        MFunction(
            name: "Table.Transpose",
            parameters: [MParameter(name: "table"), MParameter(name: "columns", isOptional: true)],
            observed: true
        ) { args in
            let table = try args.table(0, "Table.Transpose")
            let rowCount = table.rowCount
            let colCount = table.columns.count
            guard rowCount > 0, colCount > 0 else {
                return .table(try TableData(columns: []))
            }
            let explicitNames: [String]? = try args.optional(1).map {
                switch $0 {
                case .list:
                    return try TableRowsHelper.extractColumnNames($0, functionName: "Table.Transpose")
                case .type(let t) where t.kind == .table:
                    return t.fields.map(\.name)
                default:
                    throw MError.expression(lt("Table.Transpose: tham số columns không hợp lệ", "Table.Transpose: invalid columns parameter"))
                }
            }
            let outColCount = explicitNames?.count ?? rowCount
            let names = explicitNames ?? (1...outColCount).map { "Column\($0)" }
            var outColumns: [[MValue]] = []
            outColumns.reserveCapacity(outColCount)
            for outC in 0..<outColCount {
                var colVals: [MValue] = []
                colVals.reserveCapacity(colCount)
                for outR in 0..<colCount {
                    if outC < rowCount {
                        colVals.append(MTables.cell(table, row: outC, column: outR))
                    } else {
                        colVals.append(.null)
                    }
                }
                outColumns.append(colVals)
            }
            return .table(try MTables.build(names: names, types: Array(repeating: nil, count: outColCount), columns: outColumns, allowMixedAny: true))
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "Table.ColumnNames",
            parameters: [MParameter(name: "table")],
            observed: false
        ) { args in
            let table = try args.table(0, "Table.ColumnNames")
            return .list(table.columns.map { .text($0.name) })
        },

        MFunction(
            name: "Table.RowCount",
            parameters: [MParameter(name: "table")],
            observed: true
        ) { args in
            let table = try args.table(0, "Table.RowCount")
            return .number(Double(table.rowCount))
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "Table.ColumnCount",
            parameters: [MParameter(name: "table")],
            observed: false
        ) { args in
            let table = try args.table(0, "Table.ColumnCount")
            return .number(Double(table.columns.count))
        }
    ]
}
