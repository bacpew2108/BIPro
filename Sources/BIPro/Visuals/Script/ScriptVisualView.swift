import AppKit
import DAXEngine
import Foundation
import PBIXKit
import SwiftUI

/// Ngôn ngữ kịch bản cho visual Python (`pythonVisual`) & R (`scriptVisual`) — REA Power BI Desktop 2.160.1151.0.
enum ScriptLanguage: String, Codable, Hashable, Sendable {
    case python = "Python"
    case r = "R"

    var defaultTemplate: String {
        switch self {
        case .python:
            return """
            # dataset là DataFrame / bảng dữ liệu hiện tại của visual (tôn trọng slicer & bộ lọc)
            import matplotlib.pyplot as plt
            if len(dataset.columns) >= 2:
                dataset.plot(kind='bar', x=dataset.columns[0], y=dataset.columns[1])
                plt.tight_layout()
            """
        case .r:
            return """
            # dataset là data.frame dữ liệu hiện tại của visual
            if (ncol(dataset) >= 2) {
              barplot(as.numeric(dataset[[2]]), names.arg = dataset[[1]], col = '#118DFF', las = 2)
            }
            """
        }
    }
}

/// Đặc tả kịch bản lưu trong `visual.annotations["BIPro_ScriptVisual"]` (tương thích ngược `visual.objects.script`).
struct ScriptVisualSpec: Codable, Hashable, Sendable {
    static let annotationName = "BIPro_ScriptVisual"

    var language: ScriptLanguage
    var source: String

    init(language: ScriptLanguage, source: String) {
        self.language = language
        self.source = source
    }

    func encodedJSON() -> String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func load(from visual: ReportVisual) -> ScriptVisualSpec {
        let defaultLang: ScriptLanguage = (visual.type == "scriptVisual") ? .r : .python
        if let raw = visual.annotations[annotationName],
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(ScriptVisualSpec.self, from: data) {
            return decoded
        }
        let providerRaw = visual.objects.string("script", "provider")
        let lang: ScriptLanguage = (providerRaw?.lowercased() == "r" || defaultLang == .r) ? .r : .python
        let src = visual.objects.string("script", "source") ?? lang.defaultTemplate
        return ScriptVisualSpec(language: lang, source: src)
    }
}

/// Kết quả thực thi cục bộ kịch bản Python / R.
struct ScriptRunResult: Sendable {
    var imageData: Data?
    var stdout: String
    var stderr: String
    var exitCode: Int32
}

/// Bộ chạy kịch bản cục bộ an toàn: xuất CSV tạm, cô lập thư mục, giới hạn timeout 15s (chỉ chạy sau khi người dùng bật tin cậy).
enum ScriptVisualRunner {
    static func exportCSV(from table: TableDataView?) -> String {
        guard let table, !table.columns.isEmpty else {
            return "Category,Value\nA,10\nB,25\nC,18\n"
        }
        func escape(_ text: String) -> String {
            if text.contains(",") || text.contains("\"") || text.contains("\n") {
                return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            }
            return text
        }
        var lines: [String] = []
        lines.append(table.columns.map { escape($0.displayName) }.joined(separator: ","))
        for row in table.rows {
            let cells = table.columns.indices.map { idx -> String in
                guard idx < row.count else { return "" }
                let cell = row[idx]
                switch cell.value {
                case .blank: return ""
                case .integer(let n): return "\(n)"
                case .double(let d): return "\(d)"
                case .currency(let c): return "\(Double(c) / 10_000.0)"
                case .boolean(let b): return b ? "true" : "false"
                default: return escape(NumberDisplay.plain(cell))
                }
            }
            lines.append(cells.joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func run(spec: ScriptVisualSpec, table: TableDataView?, timeoutSeconds: TimeInterval = 15) async -> ScriptRunResult {
        await Task.detached {
            let tmpDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("bipro-script-\(UUID().uuidString)", isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
            } catch {
                return ScriptRunResult(imageData: nil, stdout: "", stderr: "Temp dir error: \(error)", exitCode: -1)
            }
            defer { try? FileManager.default.removeItem(at: tmpDir) }

            let csvURL = tmpDir.appendingPathComponent("dataset.csv")
            let outPNG = tmpDir.appendingPathComponent("output.png")
            let scriptURL = tmpDir.appendingPathComponent(spec.language == .python ? "run.py" : "run.R")

            do {
                try exportCSV(from: table).write(to: csvURL, atomically: true, encoding: .utf8)
                let wrapped: String
                switch spec.language {
                case .python:
                    wrapped = """
                    import os, sys
                    import matplotlib
                    matplotlib.use('Agg')
                    import matplotlib.pyplot as plt
                    try:
                        import pandas as pd
                        dataset = pd.read_csv(\(quote(csvURL.path)))
                    except Exception:
                        import csv
                        with open(\(quote(csvURL.path)), newline='', encoding='utf-8') as f:
                            dataset = list(csv.DictReader(f))
                    # --- User Script ---
                    \(spec.source)
                    # --- Save Output ---
                    if plt.get_fignums():
                        plt.savefig(\(quote(outPNG.path)), dpi=150, bbox_inches='tight')
                    """
                case .r:
                    wrapped = """
                    dataset <- read.csv(\(quote(csvURL.path)), stringsAsFactors = FALSE, check.names = FALSE)
                    png(\(quote(outPNG.path)), width = 900, height = 560, res = 130)
                    \(spec.source)
                    dev.off()
                    """
                }
                try wrapped.write(to: scriptURL, atomically: true, encoding: .utf8)
            } catch {
                return ScriptRunResult(imageData: nil, stdout: "", stderr: "Write error: \(error)", exitCode: -1)
            }

            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            proc.arguments = spec.language == .python ? ["python3", scriptURL.path] : ["Rscript", scriptURL.path]
            proc.currentDirectoryURL = tmpDir

            let outPipe = Pipe()
            let errPipe = Pipe()
            proc.standardOutput = outPipe
            proc.standardError = errPipe

            do {
                try proc.run()
            } catch {
                return ScriptRunResult(imageData: nil, stdout: "", stderr: "Launch failed: \(error.localizedDescription)", exitCode: -1)
            }

            let deadline = Date().addingTimeInterval(timeoutSeconds)
            while proc.isRunning && Date() < deadline {
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
            if proc.isRunning {
                proc.terminate()
                return ScriptRunResult(imageData: nil, stdout: "", stderr: "Script timed out after \(Int(timeoutSeconds))s", exitCode: -2)
            }

            let stdout = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let stderr = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let pngData = try? Data(contentsOf: outPNG)
            return ScriptRunResult(imageData: pngData, stdout: stdout, stderr: stderr, exitCode: proc.terminationStatus)
        }.value
    }

    private static func quote(_ path: String) -> String {
        let escaped = path.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }
}

/// Visual Python (`pythonVisual`) & R (`scriptVisual`) có cơ chế xác nhận tin cậy opt-in trước khi chạy tiến trình cục bộ.
struct ScriptVisualView: View {
    let visual: ReportVisual
    let tableData: TableDataView?
    let theme: ReportTheme
    var interactive: Bool = true
    var onSaveSpec: ((ScriptVisualSpec) -> Void)? = nil

    @State private var isTrusted = false
    @State private var showEditor = false
    @State private var scriptSource = ""
    @State private var renderedImage: NSImage?
    @State private var errorOutput: String?
    @State private var isRunning = false

    private var initialSpec: ScriptVisualSpec { ScriptVisualSpec.load(from: visual) }

    var body: some View {
        let lang = initialSpec.language
        let accent = Color(hex: theme.dataColors.first ?? "#118DFF") ?? .accentColor

        VStack(spacing: 0) {
            // Vùng hiển thị biểu đồ hoặc thanh xác nhận tin cậy
            ZStack {
                Color.white
                if !isTrusted {
                    VStack(spacing: 8) {
                        Image(systemName: lang == .python ? "p.square.fill" : "r.square.fill")
                            .font(.system(size: 26))
                            .foregroundStyle(accent)
                        Text(lang == .python
                             ? bi("Visual kịch bản Python (chưa bật thực thi)", "Python script visual (execution disabled)")
                             : bi("Visual kịch bản R (chưa bật thực thi)", "R script visual (execution disabled)"))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Color(hex: "#252423") ?? .primary)
                        Text(bi("Vì lý do bảo mật, mã kịch bản chỉ chạy cục bộ sau khi bạn xác nhận tin cậy cho phiên này.",
                                "For security, local script execution only runs after you explicitly enable trust for this session."))
                            .font(.system(size: 11))
                            .foregroundStyle(Color(hex: "#605E5C") ?? .secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 320)
                        if interactive {
                            Button(bi("Bật & chạy kịch bản", "Enable & run script")) {
                                isTrusted = true
                                Task { await executeScript() }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                    .padding(14)
                } else if isRunning {
                    VStack(spacing: 6) {
                        ProgressView()
                        Text(bi("Đang chạy kịch bản \(lang.rawValue)…", "Running \(lang.rawValue) script…"))
                            .font(.system(size: 11))
                            .foregroundStyle(Color(hex: "#605E5C") ?? .secondary)
                    }
                } else if let img = renderedImage {
                    Image(nsImage: img)
                        .resizable()
                        .scaledToFit()
                        .padding(6)
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 20))
                            .foregroundStyle(Color.orange)
                        Text(errorOutput ?? bi("Chưa có ảnh đầu ra. Kiểm tra đã cài đặt \(lang == .python ? "python3 + matplotlib" : "Rscript") chưa.",
                                               "No plot output produced. Verify \(lang == .python ? "python3 + matplotlib" : "Rscript") is installed."))
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(Color(hex: "#605E5C") ?? .secondary)
                            .multilineTextAlignment(.center)
                            .lineLimit(6)
                            .padding(.horizontal, 12)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if interactive {
                Divider()
                HStack(spacing: 8) {
                    Button {
                        showEditor.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: showEditor ? "chevron.down" : "chevron.right").font(.system(size: 9))
                            Text("\(lang.rawValue) \(bi("kịch bản", "script"))")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(Color(hex: "#252423") ?? .primary)
                    }
                    .buttonStyle(.plain).biHover()
                    Spacer()
                    if isTrusted {
                        Button {
                            Task { await executeScript() }
                        } label: {
                            Label(bi("Chạy", "Run"), systemImage: "play.fill")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(accent)
                        }
                        .buttonStyle(.plain).biHover()
                        .disabled(isRunning)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color(hex: "#F8F8F8") ?? Color.gray.opacity(0.06))

                if showEditor {
                    TextEditor(text: $scriptSource)
                        .font(.system(size: 11, design: .monospaced))
                        .frame(height: 92)
                        .padding(4)
                        .background(Color.white)
                }
            }
        }
        .onAppear {
            if scriptSource.isEmpty {
                scriptSource = initialSpec.source
            }
        }
    }

    private func executeScript() async {
        let spec = ScriptVisualSpec(language: initialSpec.language, source: scriptSource.isEmpty ? initialSpec.source : scriptSource)
        onSaveSpec?(spec)
        isRunning = true
        errorOutput = nil
        let result = await ScriptVisualRunner.run(spec: spec, table: tableData)
        await MainActor.run {
            if let data = result.imageData, let img = NSImage(data: data) {
                renderedImage = img
                errorOutput = nil
            } else {
                renderedImage = nil
                let msg = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                errorOutput = msg.isEmpty ? "Exit code \(result.exitCode)" : msg
            }
            isRunning = false
        }
    }
}
