import Foundation
import MEngine
import Observation

/// Trạng thái kiểm cú pháp trực tiếp của Advanced Editor (K1R-B01).
public enum AdvancedEditorSyntaxStatus: Equatable, Sendable {
    case empty
    case valid
    case syntaxError(line: Int, column: Int, message: String)
    case semanticError(String)

    public var isValid: Bool {
        if case .valid = self { return true }
        return false
    }

    public var statusMessage: String {
        switch self {
        case .empty:
            return biN("Nhập biểu thức M.", "Enter an M expression.")
        case .valid:
            return biN("Không có lỗi cú pháp", "No syntax errors")
        case .syntaxError(let line, let column, let message):
            return biN("Dòng \(line), cột \(column): \(message)", "Line \(line), column \(column): \(message)")
        case .semanticError(let message):
            return message
        }
    }
}

/// Model test được cho Advanced Editor: kiểm cú pháp theo trễ ngắn khi gõ, báo dòng/cột,
/// chỉ báo hợp lệ khi biểu thức M đúng (không báo hợp lệ khi rỗng hoặc lỗi).
@MainActor
@Observable
public final class AdvancedEditorModel {
    public var sourceText: String
    public private(set) var status: AdvancedEditorSyntaxStatus
    public private(set) var isValidating: Bool = false
    /// Lỗi bổ sung do `QueryEditorState.applyAdvancedSource` trả về khi bấm Xong.
    public var applyError: String? = nil

    private let debounceDuration: Duration
    @ObservationIgnored private var validationTask: Task<Void, Never>?

    public init(initialSource: String, debounceDuration: Duration = .milliseconds(200)) {
        self.sourceText = initialSource
        self.debounceDuration = debounceDuration
        self.status = Self.validate(initialSource)
    }

    deinit {
        validationTask?.cancel()
    }

    /// Phân tích cú pháp M ngay lập tức.
    public static func validate(_ text: String) -> AdvancedEditorSyntaxStatus {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }
        do {
            let parsed = try MQuery.parse(text)
            if parsed.resultName != parsed.steps.last?.name {
                return .semanticError(
                    biN("Kết quả sau \"in\" phải là bước cuối cùng.", "The result after \"in\" must be the last step.")
                )
            }
            return .valid
        } catch let error as MSyntaxError {
            return .syntaxError(line: error.line, column: error.column, message: error.message)
        } catch {
            return .semanticError("\(error)")
        }
    }

    /// Cập nhật văn bản khi đang gõ và lên lịch kiểm cú pháp sau một độ trễ ngắn (huỷ lần kiểm cũ).
    public func updateSource(_ newText: String) {
        guard newText != sourceText || applyError != nil else { return }
        sourceText = newText
        applyError = nil
        validationTask?.cancel()
        isValidating = true
        let duration = debounceDuration
        let snapshot = newText
        validationTask = Task { @MainActor [weak self] in
            if duration > .zero {
                try? await Task.sleep(for: duration)
            }
            guard !Task.isCancelled, let self, self.sourceText == snapshot else { return }
            self.status = Self.validate(snapshot)
            self.isValidating = false
        }
    }

    /// Kiểm ngay lập tức (dùng khi bấm Xong).
    @discardableResult
    public func validateNow() -> AdvancedEditorSyntaxStatus {
        validationTask?.cancel()
        isValidating = false
        let result = Self.validate(sourceText)
        status = result
        return result
    }

    public var displayedError: String? {
        if let applyError { return applyError }
        switch status {
        case .valid:
            return nil
        case .empty, .syntaxError, .semanticError:
            return status.statusMessage
        }
    }

    public var showsNoSyntaxErrorsBadge: Bool {
        applyError == nil && status == .valid
    }
}
