# Hợp đồng: TMDLTextMerge và theo dõi mô hình ngoài (specs/023)

## PBIXKit

```swift
public enum TMDLTextMerge {
    public enum Failure: Error, Equatable { case unlocatable(String), duplicateKey(String) }

    /// Gộp ba chiều một tệp TMDL: áp thay đổi B → N lên O (research R1). Mục chỉ có ở O giữ nguyên chữ.
    public static func merge(original: String, base: String, new: String) throws -> String

    /// Gộp cả bộ tệp của một mô hình: ghép đổi tên tệp bảng theo `lineageTag`, gọi `merge` cho từng tệp, kiểm ngữ nghĩa (R3).
    /// `protected`: tệp giữ chữ dự án khi gộp không được.
    public static func mergeProject(project: [String: String], base: [String: String], new: [String: String],
                                    protected: Set<String>) -> TMDLMergeOutcome
}

public struct TMDLMergeOutcome: Sendable, Equatable {
    public struct RewrittenFile: Sendable, Equatable {
        public enum Reason: String, Sendable { case unlocatable, semanticMismatch }
        public let path: String
        public let reason: Reason
        public let keptProjectText: Bool
    }
    public let files: [String: String]
    public let rewritten: [RewrittenFile]
}
```

Bất biến (test):
- `merge(original: O, base: B, new: B) == O` với mọi O, B tách được.
- `merge(original: B, base: B, new: N) == N` khi O == B.
- Tách rồi ghép một tệp TMDL bất kỳ trả đúng từng byte.

## BIPro

- `DocumentState.mergedTMDL(...)` gọi `TMDLTextMerge.mergeProject`, lưu `rewritten` vào `pbip.lastRewritten`. Chữ ký cũ giữ cho test cũ (trả `files`).
- `PBIPFileWatcher(rootURLs:latency:onChange:)`. Chữ ký `init(rootURL:)` cũ chuyển tiếp sang bản mới.
- `PBIPFingerprint.take(roots: [(url: URL, scope: [String]?, label: String)], previous:)`. Bản `take(root:previous:scope:)` cũ chuyển tiếp với `label = ""`.
- `PBIPFingerprint.scopes(for project: PBIPProject, pbipURL: URL) -> [(URL, [String]?, String)]` thêm mô hình ngoài khi có `externalModelReference`.

## Mã UI mới

| Mã | Phần tử |
|---|---|
| `bipro.pbip.rewrittenFiles` / `bipro.pbip.rewrittenFiles.close` | Hộp báo tệp TMDL bị ghi lại cả tệp sau khi lưu |
