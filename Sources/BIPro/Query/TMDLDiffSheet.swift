// Phase O Nhóm 2 (O2-02): Bộ so sánh khác biệt TMDL theo dòng (LCS diff) + cửa sổ Preview Diff kèm nút Áp dụng.
import SwiftUI

public struct TMDLDiffLine: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case context
        case added
        case removed
    }

    public let id: Int
    public let kind: Kind
    public let oldLineNumber: Int?
    public let newLineNumber: Int?
    public let text: String

    public init(id: Int, kind: Kind, oldLineNumber: Int?, newLineNumber: Int?, text: String) {
        self.id = id
        self.kind = kind
        self.oldLineNumber = oldLineNumber
        self.newLineNumber = newLineNumber
        self.text = text
    }
}

public struct TMDLFileDiff: Identifiable, Equatable, Sendable {
    public let path: String
    public let lines: [TMDLDiffLine]
    public var id: String { path }

    public var addedCount: Int { lines.filter { $0.kind == .added }.count }
    public var removedCount: Int { lines.filter { $0.kind == .removed }.count }

    public init(path: String, lines: [TMDLDiffLine]) {
        self.path = path
        self.lines = lines
    }
}

/// Thuật toán diff theo dòng tối ưu bỏ tiền tố/hậu tố chung + LCS cho phần khác biệt (chạy mượt trên tệp TMDL lớn).
public enum TMDLDiffEngine {
    public static func diff(old: String, new: String, contextLines: Int = 3) -> [TMDLDiffLine] {
        let oldLines = splitLines(old)
        let newLines = splitLines(new)
        if oldLines == newLines { return [] }

        // Cắt tiền tố và hậu tố giống nhau để giảm kích thước bảng LCS xuống O(delta^2)
        var prefix = 0
        let minLen = min(oldLines.count, newLines.count)
        while prefix < minLen && oldLines[prefix] == newLines[prefix] {
            prefix += 1
        }
        var suffix = 0
        while suffix < (minLen - prefix)
            && oldLines[oldLines.count - 1 - suffix] == newLines[newLines.count - 1 - suffix] {
            suffix += 1
        }

        let midOld = Array(oldLines[prefix..<(oldLines.count - suffix)])
        let midNew = Array(newLines[prefix..<(newLines.count - suffix)])

        var raw: [(kind: TMDLDiffLine.Kind, oldNo: Int?, newNo: Int?, text: String)] = []
        for i in 0..<prefix {
            raw.append((.context, i + 1, i + 1, oldLines[i]))
        }

        if midOld.count * midNew.count <= 250_000 {
            let m = midOld.count
            let n = midNew.count
            var dp = Array(repeating: Array(repeating: 0, count: n + 1), count: m + 1)
            if m > 0 && n > 0 {
                for i in stride(from: m - 1, through: 0, by: -1) {
                    for j in stride(from: n - 1, through: 0, by: -1) {
                        if midOld[i] == midNew[j] {
                            dp[i][j] = dp[i + 1][j + 1] + 1
                        } else {
                            dp[i][j] = max(dp[i + 1][j], dp[i][j + 1])
                        }
                    }
                }
            }
            var i = 0, j = 0
            while i < m && j < n {
                if midOld[i] == midNew[j] {
                    raw.append((.context, prefix + i + 1, prefix + j + 1, midOld[i]))
                    i += 1; j += 1
                } else if dp[i + 1][j] >= dp[i][j + 1] {
                    raw.append((.removed, prefix + i + 1, nil, midOld[i]))
                    i += 1
                } else {
                    raw.append((.added, nil, prefix + j + 1, midNew[j]))
                    j += 1
                }
            }
            while i < m {
                raw.append((.removed, prefix + i + 1, nil, midOld[i]))
                i += 1
            }
            while j < n {
                raw.append((.added, nil, prefix + j + 1, midNew[j]))
                j += 1
            }
        } else {
            // Dự phòng tuyến tính O(M+N) nếu khối thay đổi cực lớn
            for (idx, line) in midOld.enumerated() {
                raw.append((.removed, prefix + idx + 1, nil, line))
            }
            for (idx, line) in midNew.enumerated() {
                raw.append((.added, nil, prefix + idx + 1, line))
            }
        }

        for k in 0..<suffix {
            let oldIdx = oldLines.count - suffix + k
            let newIdx = newLines.count - suffix + k
            raw.append((.context, oldIdx + 1, newIdx + 1, oldLines[oldIdx]))
        }

        // Chỉ giữ các dòng thay đổi và ±contextLines xung quanh
        var keep = Array(repeating: false, count: raw.count)
        for idx in raw.indices where raw[idx].kind != .context {
            let lo = max(0, idx - contextLines)
            let hi = min(raw.count - 1, idx + contextLines)
            for k in lo...hi { keep[k] = true }
        }

        var result: [TMDLDiffLine] = []
        var nextID = 0
        for idx in raw.indices where keep[idx] {
            let r = raw[idx]
            result.append(TMDLDiffLine(id: nextID, kind: r.kind, oldLineNumber: r.oldNo, newLineNumber: r.newNo, text: r.text))
            nextID += 1
        }
        return result
    }

    private static func splitLines(_ text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        return text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
    }
}

struct TMDLDiffSheet: View {
    let diffs: [TMDLFileDiff]
    let canApply: Bool
    let onApply: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "doc.text.magnifyingglass")
                    .foregroundStyle(DS.Palette.accentBrand)
                Text(bi("Xem trước thay đổi TMDL", "Preview TMDL Diff"))
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                let totalAdded = diffs.reduce(0) { $0 + $1.addedCount }
                let totalRemoved = diffs.reduce(0) { $0 + $1.removedCount }
                Text("+\(totalAdded) / -\(totalRemoved)")
                    .font(DS.Typeface.mono)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .hairline(.bottom)

            if diffs.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 28))
                        .foregroundStyle(DS.Palette.success)
                    Text(bi("Không có khác biệt nào so với mô hình hiện tại.", "No differences compared to the current model."))
                        .font(DS.Typeface.body)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(diffs) { file in
                            VStack(alignment: .leading, spacing: 0) {
                                HStack {
                                    Text(file.path)
                                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    Spacer()
                                    Text("+\(file.addedCount)  -\(file.removedCount)")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(DS.Palette.chrome)
                                .hairline(.bottom)

                                ForEach(file.lines) { line in
                                    HStack(spacing: 8) {
                                        Text(line.oldLineNumber.map(String.init) ?? "")
                                            .frame(width: 34, alignment: .trailing)
                                            .foregroundStyle(.tertiary)
                                        Text(line.newLineNumber.map(String.init) ?? "")
                                            .frame(width: 34, alignment: .trailing)
                                            .foregroundStyle(.tertiary)
                                        Text(prefix(for: line.kind))
                                            .frame(width: 12, alignment: .center)
                                            .foregroundStyle(prefixColor(for: line.kind))
                                        Text(line.text)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(rowFill(for: line.kind))
                                }
                            }
                            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(DS.Palette.separator, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                    }
                    .padding(14)
                }
            }

            HStack(spacing: 10) {
                Spacer()
                Button(bi("Đóng", "Close"), action: onClose)
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                    .axID(AXID.dialog("tmdlDiff", "close"))
                Button(bi("Áp dụng thay đổi", "Apply Changes"), action: onApply)
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!canApply || diffs.isEmpty)
                    .axID(AXID.tmdlDiffApply)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .hairline(.top)
        }
        .frame(width: 720, height: 520)
        .background(DS.Palette.canvas)
    }

    private func prefix(for kind: TMDLDiffLine.Kind) -> String {
        switch kind {
        case .added: return "+"
        case .removed: return "-"
        case .context: return " "
        }
    }

    private func prefixColor(for kind: TMDLDiffLine.Kind) -> Color {
        switch kind {
        case .added: return DS.Palette.success
        case .removed: return DS.Palette.danger
        case .context: return .secondary
        }
    }

    private func rowFill(for kind: TMDLDiffLine.Kind) -> Color {
        switch kind {
        case .added: return DS.Palette.success.opacity(0.14)
        case .removed: return DS.Palette.danger.opacity(0.14)
        case .context: return .clear
        }
    }
}
