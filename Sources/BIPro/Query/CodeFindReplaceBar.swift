import Observation
import SwiftUI

/// Trạng thái tìm kiếm & thay thế dùng chung cho trình soạn thảo DAX và TMDL (Đợt 1 — L1-06).
@MainActor
@Observable
final class CodeFindReplaceState {
    var isPresented = false
    var showReplace = false
    var findText = ""
    var replaceText = ""
    var matchCase = false
    var currentMatchIndex = 0
    /// Tăng mỗi khi người dùng bấm Tìm/Thay thế từ Ribbon để tiêu điểm nhảy vào ô tìm kiếm.
    var focusToken = 0

    func open(replace: Bool) {
        isPresented = true
        showReplace = replace
        focusToken += 1
    }

    func close() {
        isPresented = false
    }

    static func matches(of query: String, in text: String, matchCase: Bool) -> [Range<String.Index>] {
        guard !query.isEmpty, !text.isEmpty else { return [] }
        let options: String.CompareOptions = matchCase ? [] : [.caseInsensitive]
        var result: [Range<String.Index>] = []
        var searchStart = text.startIndex
        while searchStart < text.endIndex,
              let range = text.range(of: query, options: options, range: searchStart..<text.endIndex) {
            result.append(range)
            searchStart = range.upperBound
        }
        return result
    }

    static func replaceCurrent(
        in text: String,
        query: String,
        replacement: String,
        matchCase: Bool,
        index: Int
    ) -> (text: String, nextIndex: Int)? {
        let found = matches(of: query, in: text, matchCase: matchCase)
        guard !found.isEmpty else { return nil }
        let safeIndex = ((index % found.count) + found.count) % found.count
        var updated = text
        updated.replaceSubrange(found[safeIndex], with: replacement)
        let remaining = matches(of: query, in: updated, matchCase: matchCase).count
        let nextIndex = remaining == 0 ? 0 : min(safeIndex, remaining - 1)
        return (updated, nextIndex)
    }

    static func replaceAll(
        in text: String,
        query: String,
        replacement: String,
        matchCase: Bool
    ) -> (text: String, count: Int) {
        let found = matches(of: query, in: text, matchCase: matchCase)
        guard !found.isEmpty else { return (text, 0) }
        var updated = text
        for range in found.reversed() {
            updated.replaceSubrange(range, with: replacement)
        }
        return (updated, found.count)
    }
}

/// Thanh Tìm & Thay thế gắn gọn phía trên trình soạn thảo mã (DAX / TMDL).
struct CodeFindReplaceBar: View {
    @Bindable var findState: CodeFindReplaceState
    @Binding var text: String
    var isEditable: Bool = true
    var onSelectRange: ((NSRange) -> Void)? = nil

    @FocusState private var findFieldFocused: Bool

    private var matchRanges: [Range<String.Index>] {
        CodeFindReplaceState.matches(of: findState.findText, in: text, matchCase: findState.matchCase)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Button {
                    findState.showReplace.toggle()
                } label: {
                    Image(systemName: findState.showReplace ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(DS.Palette.secondaryLabel)
                        .frame(width: 18, height: 22)
                }
                .buttonStyle(.plain).biHover()
                .help(bi("Ẩn/hiện dòng thay thế", "Toggle replace row"))
                .accessibilityLabel(bi("Ẩn/hiện dòng thay thế", "Toggle replace row"))

                TextField(bi("Tìm kiếm…", "Find…"), text: $findState.findText)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
                    .frame(width: 220)
                    .focused($findFieldFocused)
                    .onSubmit { stepMatch(delta: 1) }

                Toggle(isOn: $findState.matchCase) {
                    Text("Aa")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                }
                .toggleStyle(.button)
                .controlSize(.small)
                .help(bi("Phân biệt hoa/thường", "Match case"))

                Text(matchSummary)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(DS.Palette.secondaryLabel)
                    .frame(minWidth: 46, alignment: .trailing)

                Button { stepMatch(delta: -1) } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain).biHover()
                .disabled(matchRanges.isEmpty)
                .help(bi("Kết quả trước", "Previous match"))
                .accessibilityLabel(bi("Kết quả trước", "Previous match"))

                Button { stepMatch(delta: 1) } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain).biHover()
                .disabled(matchRanges.isEmpty)
                .help(bi("Kết quả tiếp theo", "Next match"))
                .accessibilityLabel(bi("Kết quả tiếp theo", "Next match"))

                Spacer()

                Button { findState.close() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(DS.Palette.secondaryLabel)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain).biHover()
                .help(bi("Đóng tìm kiếm", "Close find bar"))
                .accessibilityLabel(bi("Đóng tìm kiếm", "Close find bar"))
            }

            if findState.showReplace {
                HStack(spacing: 6) {
                    Color.clear.frame(width: 18, height: 22)
                    TextField(bi("Thay thế bằng…", "Replace with…"), text: $findState.replaceText)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12))
                        .frame(width: 220)
                        .disabled(!isEditable)

                    Button(bi("Thay thế", "Replace")) {
                        performReplaceCurrent()
                    }
                    .controlSize(.small)
                    .disabled(!isEditable || matchRanges.isEmpty)

                    Button(bi("Thay tất cả", "Replace All")) {
                        performReplaceAll()
                    }
                    .controlSize(.small)
                    .disabled(!isEditable || matchRanges.isEmpty)

                    Spacer()
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(DS.Palette.chrome)
        .hairline(.bottom)
        .onAppear { findFieldFocused = true }
        .onChange(of: findState.focusToken) { _, _ in findFieldFocused = true }
        .onChange(of: findState.findText) { _, _ in
            findState.currentMatchIndex = 0
            selectCurrentMatch()
        }
    }

    private var matchSummary: String {
        guard !findState.findText.isEmpty else { return "" }
        let count = matchRanges.count
        guard count > 0 else { return "0/0" }
        let safe = ((findState.currentMatchIndex % count) + count) % count
        return "\(safe + 1)/\(count)"
    }

    private func stepMatch(delta: Int) {
        let count = matchRanges.count
        guard count > 0 else { return }
        findState.currentMatchIndex = ((findState.currentMatchIndex + delta) % count + count) % count
        selectCurrentMatch()
    }

    private func selectCurrentMatch() {
        let ranges = matchRanges
        guard !ranges.isEmpty else { return }
        let safe = ((findState.currentMatchIndex % ranges.count) + ranges.count) % ranges.count
        let nsRange = NSRange(ranges[safe], in: text)
        onSelectRange?(nsRange)
    }

    private func performReplaceCurrent() {
        guard isEditable,
              let result = CodeFindReplaceState.replaceCurrent(
                in: text,
                query: findState.findText,
                replacement: findState.replaceText,
                matchCase: findState.matchCase,
                index: findState.currentMatchIndex
              ) else { return }
        text = result.text
        findState.currentMatchIndex = result.nextIndex
        selectCurrentMatch()
    }

    private func performReplaceAll() {
        guard isEditable else { return }
        let result = CodeFindReplaceState.replaceAll(
            in: text,
            query: findState.findText,
            replacement: findState.replaceText,
            matchCase: findState.matchCase
        )
        if result.count > 0 {
            text = result.text
            findState.currentMatchIndex = 0
        }
    }
}
