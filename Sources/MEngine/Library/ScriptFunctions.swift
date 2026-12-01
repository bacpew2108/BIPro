// Phase O Nhóm 1 (O1-05): Hàm M `Python.Execute(script, [dataset = ...])` & `R.Execute(script, [dataset = ...])`.
// Đối chiếu REA `Microsoft.Mashup.Document.dll` (Desktop 2.160.1151.0): trả về bảng 2 cột `[Name, Value]` chứa các DataFrame kết quả.
// Bắt buộc xác nhận tin cậy opt-in (`ScriptTrustRegistry`) trước khi chạy tiến trình cục bộ; cô lập thư mục tạm & timeout cứng 15s.

import ColumnStore
import CryptoKit
import Foundation
import PBIXKit

public enum MScriptLanguage: String, Sendable, Codable, Hashable {
    case python = "Python"
    case r = "R"
}

public enum MScriptTrustPolicy: String, Sendable, Codable, Hashable {
    case promptPerSession
    case alwaysBlock
}

/// Kho quản lý tin cậy opt-in & đường dẫn trình thông dịch cục bộ (thread-safe, không lưu mật khẩu).
public final class MScriptRuntimeConfig: @unchecked Sendable {
    public static let shared = MScriptRuntimeConfig()

    private let lock = NSLock()
    private var trustedHashes: Set<String> = []
    private var policy: MScriptTrustPolicy = .promptPerSession
    private var pythonPath: String = ""
    private var rPath: String = ""

    private init() {}

    public func setPolicy(_ newPolicy: MScriptTrustPolicy) {
        lock.lock(); defer { lock.unlock() }
        policy = newPolicy
    }

    public func currentPolicy() -> MScriptTrustPolicy {
        lock.lock(); defer { lock.unlock() }
        return policy
    }

    public func setInterpreterPath(_ path: String, for language: MScriptLanguage) {
        lock.lock(); defer { lock.unlock() }
        switch language {
        case .python: pythonPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
        case .r: rPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    public func interpreterPath(for language: MScriptLanguage) -> String? {
        lock.lock(); defer { lock.unlock() }
        let raw = language == .python ? pythonPath : rPath
        return raw.isEmpty ? nil : raw
    }

    public static func scriptHash(language: MScriptLanguage, script: String) -> String {
        let digest = SHA256.hash(data: Data("\(language.rawValue):\(script)".utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public func trust(language: MScriptLanguage, script: String) {
        let hash = Self.scriptHash(language: language, script: script)
        lock.lock(); defer { lock.unlock() }
        trustedHashes.insert(hash)
    }

    public func isTrusted(language: MScriptLanguage, script: String) -> Bool {
        let hash = Self.scriptHash(language: language, script: script)
        lock.lock(); defer { lock.unlock() }
        guard policy != .alwaysBlock else { return false }
        return trustedHashes.contains(hash)
    }

    public func resetTrustForTesting() {
        lock.lock(); defer { lock.unlock() }
        trustedHashes.removeAll()
        policy = .promptPerSession
    }
}

public enum ScriptMExecutor {
    public static let defaultTimeout: TimeInterval = 15.0

    /// Thực thi cục bộ mã Python hoặc R trên tập bảng đầu vào, trả về bảng 2 cột `[Name, Value]`.
    public static func execute(
        language: MScriptLanguage,
        script: String,
        inputs: [String: TableData],
        interpreterPath: String? = nil,
        timeout: TimeInterval = defaultTimeout
    ) throws -> TableData {
        let config = MScriptRuntimeConfig.shared
        guard config.currentPolicy() != .alwaysBlock else {
            throw MError.expression(lt(
                "Thực thi kịch bản \(language.rawValue) đang bị chặn theo chính sách bảo mật trong Tuỳ chọn.",
                "\(language.rawValue) script execution is blocked by Security policy in Options."
            ))
        }
        guard config.isTrusted(language: language, script: script) else {
            throw MError.expression(lt(
                "Kịch bản \(language.rawValue) chưa được xác nhận tin cậy cho phiên này. Mở hộp thoại Chạy mã \(language.rawValue) để xác nhận.",
                "\(language.rawValue) script has not been trusted for this session. Open the Run \(language.rawValue) script dialog to trust and run."
            ))
        }

        let workDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("bipro-pq-script-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workDir) }

        let inputDir = workDir.appendingPathComponent("in", isDirectory: true)
        let outputDir = workDir.appendingPathComponent("out", isDirectory: true)
        try FileManager.default.createDirectory(at: inputDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

        var inputNames: [String] = []
        for (name, table) in inputs.sorted(by: { $0.key < $1.key }) {
            let safeName = sanitizeIdentifier(name)
            let csvURL = inputDir.appendingPathComponent("\(safeName).csv")
            try encodeCSV(table).write(to: csvURL, atomically: true, encoding: .utf8)
            inputNames.append(safeName)
        }

        let scriptURL: URL
        let process = Process()
        let explicitPath = interpreterPath ?? config.interpreterPath(for: language)

        switch language {
        case .python:
            scriptURL = workDir.appendingPathComponent("run.py")
            let wrapper = buildPythonWrapper(script: script, inputNames: inputNames, inputDir: inputDir, outputDir: outputDir)
            try wrapper.write(to: scriptURL, atomically: true, encoding: .utf8)
            if let explicitPath, !explicitPath.isEmpty {
                process.executableURL = URL(fileURLWithPath: explicitPath)
                process.arguments = [scriptURL.path]
            } else {
                process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
                process.arguments = ["python3", scriptURL.path]
            }
        case .r:
            scriptURL = workDir.appendingPathComponent("run.R")
            let wrapper = buildRWrapper(script: script, inputNames: inputNames, inputDir: inputDir, outputDir: outputDir)
            try wrapper.write(to: scriptURL, atomically: true, encoding: .utf8)
            if let explicitPath, !explicitPath.isEmpty {
                process.executableURL = URL(fileURLWithPath: explicitPath)
                process.arguments = ["--vanilla", scriptURL.path]
            } else {
                process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
                process.arguments = ["Rscript", "--vanilla", scriptURL.path]
            }
        }

        process.currentDirectoryURL = workDir
        let stderrPipe = Pipe()
        let stdoutPipe = Pipe()
        process.standardError = stderrPipe
        process.standardOutput = stdoutPipe

        do {
            try process.run()
        } catch {
            throw MError.expression(lt(
                "Không tìm thấy trình thông dịch \(language.rawValue) cục bộ: \(error.localizedDescription)",
                "Could not launch local \(language.rawValue) interpreter: \(error.localizedDescription)"
            ))
        }

        let deadline = Date().addingTimeInterval(max(0.5, timeout))
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.04)
        }
        if process.isRunning {
            process.terminate()
            throw MError.expression(lt(
                "Kịch bản \(language.rawValue) vượt quá giới hạn thời gian (\(Int(timeout)) giây) và đã được dừng an toàn.",
                "\(language.rawValue) script exceeded the \(Int(timeout))s timeout and was safely terminated."
            ))
        }

        let stderrText = String(data: stderrPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        guard process.terminationStatus == 0 else {
            let detail = stderrText.isEmpty ? "exit \(process.terminationStatus)" : stderrText
            throw MError.expression(lt(
                "Lỗi khi chạy mã \(language.rawValue): \(detail)",
                "\(language.rawValue) script failed: \(detail)"
            ))
        }

        // Đọc mọi CSV đầu ra thành bảng [Name, Value] (tương thích `{[Name="output"]}[Value]`).
        let outFiles = (try? FileManager.default.contentsOfDirectory(at: outputDir, includingPropertiesForKeys: nil))?
            .filter { $0.pathExtension.lowercased() == "csv" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent } ?? []

        var rows: [[MValue]] = []
        for file in outFiles {
            let name = file.deletingPathExtension().lastPathComponent
            let csv = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
            let parsedTable = try parseCSVToTable(csv)
            rows.append([.text(name), .table(parsedTable)])
        }

        return try MTables.build(names: ["Name", "Value"], types: [MType(.text, isNullable: true), nil], rows: rows)
    }

    /// Kiểm tra nhanh phiên bản trình thông dịch (dùng trong OptionsDialog).
    public static func probeInterpreter(language: MScriptLanguage, customPath: String?) -> Result<String, Error> {
        let proc = Process()
        let path = customPath?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let path, !path.isEmpty {
            proc.executableURL = URL(fileURLWithPath: path)
            proc.arguments = ["--version"]
        } else {
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            proc.arguments = [language == .python ? "python3" : "Rscript", "--version"]
        }
        let out = Pipe()
        let err = Pipe()
        proc.standardOutput = out
        proc.standardError = err
        do {
            try proc.run()
            proc.waitUntilExit()
            let sOut = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let sErr = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let combined = (sOut + "\n" + sErr).trimmingCharacters(in: .whitespacesAndNewlines)
            if proc.terminationStatus == 0 {
                return .success(combined.components(separatedBy: .newlines).first ?? "OK")
            }
            return .failure(MError.expression(combined.isEmpty ? "exit \(proc.terminationStatus)" : combined))
        } catch {
            return .failure(error)
        }
    }

    // MARK: - Wrapper Builders

    private static func buildPythonWrapper(script: String, inputNames: [String], inputDir: URL, outputDir: URL) -> String {
        let inPath = pyString(inputDir.path)
        let outPath = pyString(outputDir.path)
        let namesLiteral = "[" + inputNames.map(pyString).joined(separator: ", ") + "]"
        let indentedScript = script
        return """
        import csv, os
        _bipro_in = \(inPath)
        _bipro_out = \(outPath)
        _bipro_has_pandas = False
        try:
            import pandas as pd
            _bipro_has_pandas = True
        except Exception:
            pd = None

        def _bipro_read_csv(path):
            if _bipro_has_pandas:
                return pd.read_csv(path)
            with open(path, 'r', encoding='utf-8', newline='') as f:
                return list(csv.DictReader(f))

        for _n in \(namesLiteral):
            globals()[_n] = _bipro_read_csv(os.path.join(_bipro_in, _n + '.csv'))

        \(indentedScript)

        _bipro_written = 0
        for _k, _v in list(globals().items()):
            if _k.startswith('_'):
                continue
            if _bipro_has_pandas and isinstance(_v, pd.DataFrame):
                _v.to_csv(os.path.join(_bipro_out, _k + '.csv'), index=False)
                _bipro_written += 1
            elif isinstance(_v, list) and len(_v) > 0 and isinstance(_v[0], dict):
                _cols = list(_v[0].keys())
                with open(os.path.join(_bipro_out, _k + '.csv'), 'w', encoding='utf-8', newline='') as _f:
                    _w = csv.DictWriter(_f, fieldnames=_cols)
                    _w.writeheader()
                    _w.writerows(_v)
                _bipro_written += 1
        """
    }

    private static func buildRWrapper(script: String, inputNames: [String], inputDir: URL, outputDir: URL) -> String {
        let inPath = pyString(inputDir.path)
        let outPath = pyString(outputDir.path)
        let loaders = inputNames.map { name in
            "\(name) <- read.csv(file.path(\(inPath), \(pyString(name + ".csv"))), stringsAsFactors = FALSE, check.names = FALSE)"
        }.joined(separator: "\n")
        return """
        \(loaders)
        \(script)
        .bipro_out <- \(outPath)
        for (.bipro_name in ls()) {
          .bipro_val <- get(.bipro_name)
          if (is.data.frame(.bipro_val)) {
            write.csv(.bipro_val, file = file.path(.bipro_out, paste0(.bipro_name, ".csv")), row.names = FALSE)
          }
        }
        """
    }

    // MARK: - CSV Codec

    private static func sanitizeIdentifier(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_"))
        let cleaned = String(name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" })
        return cleaned.isEmpty ? "dataset" : cleaned
    }

    private static func pyString(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
        return "\"\(escaped)\""
    }

    private static func encodeCSV(_ table: TableData) -> String {
        func escape(_ text: String) -> String {
            if text.contains(",") || text.contains("\"") || text.contains("\n") || text.contains("\r") {
                return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            }
            return text
        }
        var lines: [String] = []
        lines.append(table.columns.map { escape($0.name) }.joined(separator: ","))
        for rowIdx in 0..<table.rowCount {
            let cells = table.columns.indices.map { colIdx -> String in
                let val = MTables.cell(table, row: rowIdx, column: colIdx)
                switch val {
                case .null: return ""
                case .text(let s): return escape(s)
                case .number(let n):
                    return n.rounded() == n && abs(n) < 1e15 ? String(Int64(n)) : String(n)
                case .logical(let b): return b ? "true" : "false"
                default: return escape(val.scriptDisplayText)
                }
            }
            lines.append(cells.joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func parseCSVToTable(_ csv: String) throws -> TableData {
        let parsedRows = parseCSVRows(csv)
        guard let header = parsedRows.first, !header.isEmpty else {
            return try TableData(columns: [])
        }
        let body = Array(parsedRows.dropFirst())
        let mRows: [[MValue]] = body.map { row in
            (0..<header.count).map { idx -> MValue in
                guard idx < row.count else { return .null }
                let cell = row[idx]
                if cell.isEmpty { return .null }
                if let n = Double(cell), n.isFinite { return .number(n) }
                if cell.lowercased() == "true" { return .logical(true) }
                if cell.lowercased() == "false" { return .logical(false) }
                return .text(cell)
            }
        }
        return try MTables.build(names: header, types: Array(repeating: nil, count: header.count), rows: mRows)
    }

    private static func parseCSVRows(_ text: String) -> [[String]] {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        let chars = Array(normalized)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if inQuotes {
                if c == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" {
                        field.append("\"")
                        i += 1
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.append(c)
                }
            } else {
                if c == "\"" {
                    inQuotes = true
                } else if c == "," {
                    row.append(field)
                    field = ""
                } else if c == "\r" {
                    if i + 1 < chars.count && chars[i + 1] == "\n" { i += 1 }
                    row.append(field); field = ""
                    if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
                    row = []
                } else if c == "\n" {
                    row.append(field); field = ""
                    if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
                    row = []
                } else {
                    field.append(c)
                }
            }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
        }
        return rows
    }
}

private extension MValue {
    var scriptDisplayText: String {
        switch self {
        case .null: return ""
        case .text(let s): return s
        case .number(let n): return String(n)
        case .logical(let b): return b ? "true" : "false"
        case .date(let d), .dateTime(let d), .time(let d): return String(d)
        default: return ""
        }
    }
}

/// Thư viện hàm M `Python.Execute` & `R.Execute` (REA Power BI Desktop 2.160.1151.0).
enum ScriptLibrary {
    static let functions: [MFunction] = [
        makeExecute(name: "Python.Execute", language: .python),
        makeExecute(name: "R.Execute", language: .r),
    ]

    private static func makeExecute(name: String, language: MScriptLanguage) -> MFunction {
        MFunction(
            name: name,
            parameters: [MParameter(name: "script"), MParameter(name: "arguments", isOptional: true)],
            observed: true
        ) { args in
            guard case .text(let script) = args[0] else {
                throw MError.expression(lt("\(name): tham số script phải là văn bản", "\(name): script parameter must be text"))
            }
            var inputs: [String: TableData] = [:]
            if args.count >= 2 {
                switch args[1] {
                case .null:
                    break
                case .record(let fields):
                    for field in fields {
                        if case .table(let t) = field.value {
                            inputs[field.name] = t
                        }
                    }
                default:
                    throw MError.expression(lt("\(name): tham số arguments phải là bản ghi (record)", "\(name): arguments parameter must be a record"))
                }
            }
            let resultTable = try ScriptMExecutor.execute(language: language, script: script, inputs: inputs)
            return .table(resultTable)
        }
    }
}
