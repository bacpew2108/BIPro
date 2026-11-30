// Phase K7-02 & K7-03: Phạm vi hồ sơ cột và chẩn đoán truy vấn (REA `DiagnosticsManager` `ev_f4efbfe7a6a12728`,
// `QueryDiagnosticsState` & `BasicTableProfileEvaluation` `ev_5a630a82dfa75aa8`).

import Foundation

public enum ColumnProfileScope: Sendable, Equatable {
    case preview
    case allRows
}

public struct QueryDiagnosticRow: Sendable, Equatable {
    public let queryID: UUID
    public let queryName: String
    public let stepName: String
    public let duration: Duration
    public let rowCount: Int?
    public let errorMessage: String?

    public init(
        queryID: UUID,
        queryName: String,
        stepName: String,
        duration: Duration,
        rowCount: Int?,
        errorMessage: String?
    ) {
        self.queryID = queryID
        self.queryName = queryName
        self.stepName = stepName
        self.duration = duration
        self.rowCount = rowCount
        self.errorMessage = errorMessage
    }

    public var durationMilliseconds: Double {
        let comps = duration.components
        return Double(comps.seconds) * 1000.0 + Double(comps.attoseconds) / 1e15
    }
}

public struct QueryDiagnosticsOptions: Sendable, Equatable {
    public var includePreview: Bool
    public var includeApply: Bool

    public init(includePreview: Bool = true, includeApply: Bool = true) {
        self.includePreview = includePreview
        self.includeApply = includeApply
    }
}
