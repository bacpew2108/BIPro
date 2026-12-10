import Foundation

// specs/023: giữ trọn chữ TMDL của Desktop khi BI Pro sửa mô hình (research R1). Tệp TMDL được tách thành cây mục theo thụt lề;
// thay đổi giữa bản BI Pro dựng ở mốc (B) và bản dựng lúc lưu (N) được áp lên chữ của dự án (O). Mọi dòng giữ nguyên ký tự xuống
// dòng của chúng, nên tách rồi ghép trả đúng từng byte.

/// Một mục TMDL: dòng mở ở cấp `depth` (số tab đầu dòng), các dòng nối sâu hơn `depth + 1` ngay sau nó (biểu thức nhiều dòng), và
/// các mục con ở cấp `depth + 1`. Dòng trống và dòng `///` đứng trước dòng mở thuộc phần dẫn của mục.
public struct TMDLEntry: Sendable, Equatable {
    /// Chữ trước `:` hoặc `=` đầu tiên (ngoài dấu nháy) của dòng mở, bỏ khoảng trắng hai đầu: `measure 'Total Sales'`, `lineageTag`.
    public var key: String
    public var depth: Int
    /// Dòng nguyên chữ, kể cả ký tự xuống dòng.
    public var leading: [String]
    public var header: [String]
    public var children: [TMDLEntry]

    /// Khoá để ghép: bỏ nháy đơn quanh tên và bỏ thoát `''`. `TMDLWriter` đặt tên có `-` trong nháy, Desktop thì không
    /// (`relationship e8e99fc4-…`), nên hai bản phải so theo khoá này (review 2026-12-09 #1).
    public var matchKey: String {
        var out = ""
        var quoted = false
        var chars = key.makeIterator()
        var pending = chars.next()
        while let ch = pending {
            pending = chars.next()
            guard ch == "'" else { out.append(ch); continue }
            if quoted, pending == "'" { out.append("'"); pending = chars.next() } else { quoted.toggle() }
        }
        return out
    }

    /// Giá trị sau `:` của dòng mở (thuộc tính lá), bỏ khoảng trắng và ký tự xuống dòng.
    public var value: String? {
        guard let first = header.first else { return nil }
        let content = TMDLDocumentTree.content(first).drop { $0 == "\t" || $0 == " " }
        guard let split = TMDLDocumentTree.separatorIndex(in: content), content[split] == ":" else { return nil }
        return content[content.index(after: split)...].trimmingCharacters(in: .whitespaces)
    }

    /// `lineageTag` của mục (giá trị của mục con `lineageTag`).
    public var lineageTag: String? { children.first { $0.key == "lineageTag" }?.value }

    /// Chữ của cả cây con: phần dẫn, đầu mục, mục con.
    public func render() -> String { (leading + header).joined() + children.map { $0.render() }.joined() }

    /// Chữ của cây con không kể phần dẫn (để so hai bản của cùng một mục).
    var body: String { header.joined() + children.map { $0.render() }.joined() }
}

/// Một tệp TMDL tách thành cây mục.
public struct TMDLDocumentTree: Sendable, Equatable {
    public var entries: [TMDLEntry]
    /// Dòng trống cuối tệp (sau mục cuối).
    public var trailing: [String]
    /// `"\r\n"` khi tệp có dòng kết thúc bằng CRLF, ngược lại `"\n"`.
    public var newline: String

    public func render() -> String { entries.map { $0.render() }.joined() + trailing.joined() }

    public static func parse(_ text: String) -> TMDLDocumentTree {
        let lines = splitKeepingTerminators(text)
        var index = 0
        let entries = parseEntries(lines, &index, depth: 0)
        return TMDLDocumentTree(entries: entries, trailing: Array(lines[index...]),
                                newline: text.contains("\r\n") ? "\r\n" : "\n")
    }

    // MARK: Tách

    /// Tách dòng, mỗi dòng giữ ký tự xuống dòng của nó.
    public static func splitKeepingTerminators(_ text: String) -> [String] {
        var out: [String] = []
        var current = ""
        for ch in text {
            current.append(ch)
            if ch == "\n" || ch == "\r\n" { out.append(current); current = "" }
        }
        if !current.isEmpty { out.append(current) }
        return out
    }

    /// Dòng bỏ ký tự xuống dòng.
    static func content(_ line: String) -> Substring {
        var s = Substring(line)
        while let last = s.last, last == "\n" || last == "\r" || last == "\r\n" { s = s.dropLast() }
        return s
    }

    static func isBlank(_ line: String) -> Bool { content(line).allSatisfy { $0 == " " || $0 == "\t" } }

    static func depth(_ line: String) -> Int { content(line).prefix { $0 == "\t" }.count }

    static func isComment(_ line: String) -> Bool { content(line).drop { $0 == "\t" || $0 == " " }.hasPrefix("///") }

    /// Vị trí `:` hoặc `=` đầu tiên ngoài dấu nháy đơn/kép.
    static func separatorIndex(in text: Substring) -> Substring.Index? {
        var quote: Character?
        var i = text.startIndex
        while i < text.endIndex {
            let ch = text[i]
            if let q = quote {
                if ch == q { quote = nil }
            } else if ch == "'" || ch == "\"" {
                quote = ch
            } else if ch == ":" || ch == "=" {
                return i
            }
            i = text.index(after: i)
        }
        return nil
    }

    static func key(_ line: String) -> String {
        let text = content(line).drop { $0 == "\t" || $0 == " " }
        let end = separatorIndex(in: text) ?? text.endIndex
        return text[text.startIndex..<end].trimmingCharacters(in: .whitespaces)
    }

    /// Đọc các mục ở cấp `depth` từ `index`; dừng trước dòng không trống nông hơn. Dòng trống/`///` chưa thuộc mục nào được để lại.
    private static func parseEntries(_ lines: [String], _ index: inout Int, depth: Int) -> [TMDLEntry] {
        var out: [TMDLEntry] = []
        while index < lines.count {
            var j = index
            while j < lines.count, isBlank(lines[j]) || (isComment(lines[j]) && self.depth(lines[j]) >= depth) { j += 1 }
            guard j < lines.count else { break }
            let level = self.depth(lines[j])
            guard level >= depth else { break }
            var entry = TMDLEntry(key: key(lines[j]), depth: level, leading: Array(lines[index..<j]), header: [lines[j]], children: [])
            index = j + 1
            // Dòng nối của đầu mục: sâu hơn level + 1, trước mục con đầu tiên (dòng trống ở giữa đi cùng).
            while index < lines.count {
                var k = index
                while k < lines.count, isBlank(lines[k]) { k += 1 }
                guard k < lines.count, self.depth(lines[k]) > level + 1, !isComment(lines[k]) else { break }
                entry.header += lines[index...k]
                index = k + 1
            }
            entry.children = parseEntries(lines, &index, depth: level + 1)
            out.append(entry)
        }
        return out
    }
}

extension TMDLEntry {
    /// Mọi dòng của cây con theo thứ tự.
    var lines: [String] { leading + header + children.flatMap(\.lines) }

    /// Loại mục để xếp mục mới sau mục cùng loại: `measure`, `column`, `ref table`, `annotation`…
    var kind: String {
        let words = key.split(separator: " ", maxSplits: 2)
        guard let first = words.first else { return "" }
        return first == "ref" && words.count > 1 ? "ref \(words[1])" : String(first)
    }

    /// Bản sao với mọi dòng theo kiểu xuống dòng `newline`.
    func converted(_ newline: String) -> TMDLEntry {
        var e = self
        e.leading = TMDLTextMerge.convert(leading, newline)
        e.header = TMDLTextMerge.convert(header, newline)
        e.children = children.map { $0.converted(newline) }
        return e
    }
}

/// Gộp ba chiều chữ TMDL (specs/023 research R1, hợp đồng `contracts/tmdl-merge-contract.md`).
/// O = chữ trong dự án (thường do Desktop ghi), B = chữ BI Pro dựng ở mốc (lúc mở hoặc lần lưu trước), N = chữ BI Pro dựng lúc lưu.
/// Thay đổi B → N được áp lên O; phần O có mà BI Pro không mang giữ nguyên từng byte.
public enum TMDLTextMerge {
    public enum Failure: Error, Equatable {
        /// Mục BI Pro đổi không tìm được trong chữ dự án.
        case unlocatable(String)
        /// Khoá cần ghép xuất hiện nhiều lần ở cùng cấp.
        case duplicateKey(String)
    }

    public static func merge(original: String, base: String, new: String) throws -> String {
        if base == new { return original }
        let o = TMDLDocumentTree.parse(original), b = TMDLDocumentTree.parse(base), n = TMDLDocumentTree.parse(new)
        let newline = original.utf8.contains(10) ? o.newline : n.newline
        let entries = try mergeList(o.entries, b.entries, n.entries, newline)
        let trailing = b.trailing == n.trailing ? o.trailing : convert(n.trailing, newline)
        return join(entries.flatMap(\.lines) + trailing, newline)
    }

    // MARK: Gộp

    static func convert(_ lines: [String], _ newline: String) -> [String] {
        lines.map { line in
            let body = TMDLDocumentTree.content(line)
            return body.count == line.count ? line : String(body) + newline
        }
    }

    /// Nối dòng; dòng thiếu ký tự xuống dòng mà không đứng cuối được thêm `newline`.
    static func join(_ lines: [String], _ newline: String) -> String {
        var out = ""
        for (i, line) in lines.enumerated() {
            out += line
            if i < lines.count - 1, TMDLDocumentTree.content(line).count == line.count { out += newline }
        }
        return out
    }

    private static func uniqueIndex(_ list: [TMDLEntry]) throws -> [String: Int] {
        var out: [String: Int] = [:]
        for (i, e) in list.enumerated() {
            guard out[e.matchKey] == nil else { throw Failure.duplicateKey(e.key) }
            out[e.matchKey] = i
        }
        return out
    }

    /// Vị trí mục khoá `key` trong O, không thấy thì theo `lineageTag` (Desktop đổi tên vẫn giữ thẻ); `strict` thì khoá trùng là lỗi,
    /// không thì coi như không tìm được.
    private static func locate(_ key: String, lineageTag: String? = nil, in o: [TMDLEntry], strict: Bool) throws -> Int? {
        let match = TMDLEntry(key: key, depth: 0, leading: [], header: [], children: []).matchKey
        let hits = o.indices.filter { o[$0].matchKey == match }
        if hits.count > 1 {
            if strict { throw Failure.duplicateKey(key) }
            return nil
        }
        if let hit = hits.first { return hit }
        guard let lineageTag else { return nil }
        let tagged = o.indices.filter { o[$0].lineageTag == lineageTag }
        return tagged.count == 1 ? tagged[0] : nil
    }

    static func mergeEntry(_ o: TMDLEntry, _ b: TMDLEntry, _ n: TMDLEntry, _ newline: String) throws -> TMDLEntry {
        var e = o
        if b.leading != n.leading { e.leading = convert(n.leading, newline) }
        if b.header != n.header { e.header = convert(n.header, newline); e.key = n.key }
        if b.children != n.children { e.children = try mergeList(o.children, b.children, n.children, newline) }
        return e
    }

    static func mergeList(_ o: [TMDLEntry], _ b: [TMDLEntry], _ n: [TMDLEntry], _ newline: String) throws -> [TMDLEntry] {
        let bIndex = try uniqueIndex(b), nIndex = try uniqueIndex(n)
        var replaced: [Int: TMDLEntry] = [:]
        var deleted = Set<Int>()
        var ownedByBIPro = Set<Int>()                  // mục O ứng với một mục B
        var matched = [Int?](repeating: nil, count: n.count)

        // Đổi tên: mục B mất khỏi N và mục mới ở N mang cùng `lineageTag`.
        var renamedTo: [String: Int] = [:]
        var renamedFrom = Set<Int>()
        for be in b where nIndex[be.matchKey] == nil {
            guard let tag = be.lineageTag,
                  let ni = n.indices.first(where: { bIndex[n[$0].matchKey] == nil && !renamedFrom.contains($0) && n[$0].lineageTag == tag })
            else { continue }
            renamedTo[be.matchKey] = ni
            renamedFrom.insert(ni)
        }

        for be in b {
            if let ni = nIndex[be.matchKey] ?? renamedTo[be.matchKey] {
                let ne = n[ni]
                if be == ne {
                    if let oi = try locate(be.key, lineageTag: be.lineageTag, in: o, strict: false) { matched[ni] = oi; ownedByBIPro.insert(oi) }
                    continue
                }
                guard let oi = try locate(be.key, lineageTag: be.lineageTag, in: o, strict: true) else { throw Failure.unlocatable(be.key) }
                matched[ni] = oi
                ownedByBIPro.insert(oi)
                replaced[oi] = try mergeEntry(o[oi], be, ne, newline)
            } else if let oi = try locate(be.key, lineageTag: be.lineageTag, in: o, strict: true) {
                deleted.insert(oi)
                ownedByBIPro.insert(oi)
            }
        }

        // Mục mới. O đã có mục cùng khoá mà B không mang: thay tại chỗ. Không thì đặt vào chỗ mục cùng loại vừa xoá (đổi tên không có
        // `lineageTag`, như `ref table`), hoặc sau bản O của mục N đứng trước nó rồi qua các mục chỉ O có cùng loại (Desktop xếp mục
        // mới sau mục cùng loại cuối, QUAN-SAT §5).
        var insertsAfter: [Int: [TMDLEntry]] = [:]
        var reusedSlots = Set<Int>()
        for (ni, ne) in n.enumerated() where bIndex[ne.matchKey] == nil && !renamedFrom.contains(ni) {
            if let oi = try locate(ne.key, in: o, strict: false), !ownedByBIPro.contains(oi) {
                var e = ne.converted(newline)
                e.leading = o[oi].leading
                replaced[oi] = e
                matched[ni] = oi
                ownedByBIPro.insert(oi)
                continue
            }
            var anchor = -1
            for k in stride(from: ni - 1, through: 0, by: -1) {
                if let oi = matched[k] { anchor = oi; break }
            }
            var slot: Int?
            var j = anchor + 1
            while j < o.count, !(ownedByBIPro.contains(j) && !deleted.contains(j)) {
                if deleted.contains(j), !reusedSlots.contains(j), o[j].kind == ne.kind { slot = j; break }
                j += 1
            }
            if let slot {
                reusedSlots.insert(slot)
                anchor = slot
            } else {
                var k = anchor + 1
                while k < o.count, !ownedByBIPro.contains(k), o[k].kind == ne.kind { k += 1 }
                anchor = k - 1
            }
            var e = ne.converted(newline)
            // Khối mới đứng đầu N (không dòng dẫn) mà đặt sau một khối của O: cách một dòng trống như Desktop.
            if e.leading.isEmpty, anchor >= 0, !e.children.isEmpty, !o[anchor].children.isEmpty { e.leading = [newline] }
            insertsAfter[anchor, default: []].append(e)
            // Mục mới kế tiếp trong N neo theo chỗ mục này (cùng `insertsAfter[anchor]`, giữ thứ tự N): đổi tên một mục rồi thêm mục
            // trong cùng lần lưu (specs/025, `ref table`) không để mục sau đứng trước mục vào chỗ cũ.
            if anchor >= 0 { matched[ni] = anchor }
        }

        var out = insertsAfter[-1] ?? []
        for i in o.indices {
            if !deleted.contains(i) { out.append(replaced[i] ?? o[i]) }
            out += insertsAfter[i] ?? []
        }
        return orderedLikeNew(out, base: b, n, kind: "calculationItem")
    }

    /// Thứ tự mục tính toán là thứ tự hiển thị (specs/025 hợp đồng T1, không có `ordinal`): các ô đang chứa mục loại `kind` được điền
    /// lại theo thứ tự của N. Chỉ làm khi BI Pro đổi thứ tự (B khác N; thứ tự chỉ đổi trong dự án thì giữ, luật 023) và hai bên có
    /// cùng tập mục; các loại khác giữ vị trí như luật gộp của 023.
    static func orderedLikeNew(_ out: [TMDLEntry], base b: [TMDLEntry], _ n: [TMDLEntry], kind: String) -> [TMDLEntry] {
        let slots = out.indices.filter { out[$0].kind == kind }
        let order = n.filter { $0.kind == kind }.map(\.matchKey)
        guard b.filter({ $0.kind == kind }).map(\.matchKey) != order, slots.count > 1, slots.map({ out[$0].matchKey }) != order, Set(slots.map { out[$0].matchKey }) == Set(order) else { return out }
        let byKey = Dictionary(slots.map { (out[$0].matchKey, out[$0]) }, uniquingKeysWith: { a, _ in a })
        var result = out
        for (slot, key) in zip(slots, order) { result[slot] = byKey[key]! }
        return result
    }
}

/// Kết quả gộp cả bộ tệp TMDL của một mô hình (specs/023).
public struct TMDLMergeOutcome: Sendable, Equatable {
    public struct RewrittenFile: Sendable, Equatable {
        public enum Reason: String, Sendable { case unlocatable, semanticMismatch }
        public let path: String
        public let reason: Reason
        /// Tệp được giữ (đợt 022): gộp không được thì giữ chữ dự án, không ghi bản BI Pro dựng.
        public let keptProjectText: Bool
        public init(path: String, reason: Reason, keptProjectText: Bool) {
            self.path = path
            self.reason = reason
            self.keptProjectText = keptProjectText
        }
    }
    /// Tệp TMDL để ghi (đường dẫn tương đối dưới `definition/`).
    public let files: [String: String]
    /// Tệp quay về ghi cả tệp, hoặc giữ nguyên vì là tệp được giữ.
    public let rewritten: [RewrittenFile]
}

extension TMDLTextMerge {
    /// Gộp cả bộ tệp: ghép đổi tên tệp bảng theo `lineageTag`, gộp từng tệp, kiểm ngữ nghĩa so với N (research R3), bỏ `variation`
    /// trỏ quan hệ vừa xoá. Tệp chỉ dự án có (bảng ngày tự động, `relationships.tmdl` của Desktop…) giữ nguyên.
    /// `protected`: tệp có phần BI Pro chưa áp dụng được lúc mở; gộp không được thì giữ chữ dự án, dự án không có thì không dựng lại.
    public static func mergeProject(project: [String: String], base: [String: String], new: [String: String],
                                    protected: Set<String>) -> TMDLMergeOutcome {
        mergeProject(project: project, base: base, new: new, protected: protected, merger: merge)
    }

    /// `merger`: gộp một tệp (test thay bằng bộ gộp lỗi để thử đường quay về).
    static func mergeProject(project: [String: String], base: [String: String], new: [String: String], protected: Set<String>,
                             merger: (String, String, String) throws -> String) -> TMDLMergeOutcome {
        let crlfFiles = project.values.filter { $0.utf8.contains(13) }.count
        let projectNewline: String? = project.isEmpty ? nil : (crlfFiles * 2 > project.count ? "\r\n" : "\n")

        // Tệp bảng đổi tên: tệp B mất khỏi N và tệp mới ở N có mục đầu cùng `lineageTag`.
        var renamedFrom: [String: String] = [:]
        var usedOld = Set<String>()
        let removed = base.keys.filter { new[$0] == nil && project[$0] != nil }.sorted()
        for path in new.keys.filter({ base[$0] == nil }).sorted() {
            guard let tag = firstLineageTag(new[path]),
                  let old = removed.first(where: { !usedOld.contains($0) && firstLineageTag(base[$0]) == tag }) else { continue }
            renamedFrom[path] = old
            usedOld.insert(old)
        }

        var files: [String: String] = [:]
        var rewritten: [TMDLMergeOutcome.RewrittenFile] = []
        for (path, text) in project where !(base[path] != nil && new[path] == nil) { files[path] = text }

        for (path, n) in new.sorted(by: { $0.key < $1.key }) {
            let oldPath = renamedFrom[path] ?? path
            guard let o = project[oldPath] else {
                if !protected.contains(path) { files[path] = projectNewline.map { convertText(n, $0) } ?? n }
                continue
            }
            // Tệp chỉ dự án có mà nay BI Pro mới dựng (quan hệ đầu tiên khi Desktop đã có quan hệ bảng ngày): gộp với mốc rỗng.
            let b = base[oldPath] ?? ""
            if b == n, oldPath == path { continue }
            var reason: TMDLMergeOutcome.RewrittenFile.Reason?
            do {
                let merged = try merger(o, b, n)
                if sameModel(new: new, base: base, path: path, merged: merged, basePath: oldPath, original: o) {
                    files[path] = merged
                } else {
                    reason = .semanticMismatch
                }
            } catch {
                reason = .unlocatable
            }
            guard let reason else { continue }
            // Giữ chữ dự án chỉ khi tệp không đổi tên (đổi tên mà giữ tệp cũ thì `ref table` đã gộp sang tên mới, lệch nhau).
            let keep = oldPath == path && protected.contains(path)
            if keep {
                files[oldPath] = o
            } else {
                files[path] = convertText(n, newlineOf(o) ?? "\n")
            }
            rewritten.append(.init(path: path, reason: reason, keptProjectText: keep))
        }

        let removedRelationships = relationshipNames(base.values).subtracting(relationshipNames(new.values))
        if !removedRelationships.isEmpty {
            for (path, text) in files { files[path] = prune(text, removedRelationships: removedRelationships) }
        }
        return TMDLMergeOutcome(files: files, rewritten: rewritten.sorted { $0.path < $1.path })
    }

    // MARK: Phụ trợ

    static func newlineOf(_ text: String) -> String? {
        guard text.utf8.contains(10) else { return nil }
        return text.utf8.contains(13) ? "\r\n" : "\n"
    }

    static func convertText(_ text: String, _ newline: String) -> String {
        convert(TMDLDocumentTree.splitKeepingTerminators(text), newline).joined()
    }

    static func firstLineageTag(_ text: String?) -> String? {
        text.flatMap { TMDLDocumentTree.parse($0).entries.first?.lineageTag }
    }

    static func unquoted(_ name: String) -> String {
        name.count >= 2 && name.hasPrefix("'") && name.hasSuffix("'") ? String(name.dropFirst().dropLast()) : name
    }

    static func relationshipNames<S: Sequence>(_ texts: S) -> Set<String> where S.Element == String {
        var out = Set<String>()
        for text in texts {
            for e in TMDLDocumentTree.parse(text).entries where e.key.hasPrefix("relationship ") {
                out.insert(unquoted(String(e.key.dropFirst("relationship ".count)).trimmingCharacters(in: .whitespaces)))
            }
        }
        return out
    }

    /// Bỏ mọi mục có mục con `relationship: <tên>` trỏ quan hệ đã xoá (`variation` Desktop ghi cho cột ngày).
    static func prune(_ text: String, removedRelationships: Set<String>) -> String {
        func refers(_ e: TMDLEntry) -> Bool {
            e.children.contains { $0.key == "relationship" && removedRelationships.contains(unquoted($0.value ?? "")) }
        }
        var changed = false
        func walk(_ list: [TMDLEntry]) -> [TMDLEntry] {
            list.compactMap { e in
                if refers(e) { changed = true; return nil }
                var e = e
                e.children = walk(e.children)
                return e
            }
        }
        var tree = TMDLDocumentTree.parse(text)
        tree.entries = walk(tree.entries)
        return changed ? tree.render() : text
    }

    /// Chữ gộp mang đúng mô hình của N (research R3): mọi khác biệt giữa N và N có `path` thay bằng chữ gộp (thao tác, lỗi chưa áp
    /// dụng được) phải là khác biệt sẵn có giữa B và B có `basePath` thay bằng O. Phần chỉ dự án có (`variation`, quan hệ bảng ngày
    /// tự động, phần chưa áp dụng của tệp được giữ) vì vậy không làm hỏng phép kiểm; gộp đặt sai chỗ sinh khác biệt mới.
    static func sameModel(new: [String: String], base: [String: String], path: String, merged: String,
                          basePath: String, original: String) -> Bool {
        func docs(_ files: [String: String], _ path: String, _ text: String) -> (old: [(path: String, text: String)], new: [(path: String, text: String)]) {
            let old = files.sorted { $0.key < $1.key }.map { (path: $0.key, text: $0.value) }
            var replaced = old.filter { $0.path != path }
            replaced.append((path: path, text: text))
            return (old, replaced.sorted { $0.path < $1.path })
        }
        func real(_ r: TMDLApplyResult) -> Set<String> { Set(r.issues.filter { !$0.unrepresented }.map(\.message)) }
        // Chữ dự án hay chữ gộp bộ đọc không đọc được thì hai phép so chỉ cùng ra lỗi đọc: không kiểm được, coi như không đạt
        // (review 2026-12-09 #4).
        guard (try? TMDLParser.parse(documents: [(path: basePath, text: original)])) != nil,
              (try? TMDLParser.parse(documents: [(path: path, text: merged)])) != nil else { return false }
        let n = docs(new, path, merged), b = docs(base, basePath, original)
        let ours = TMDLParser.edits(old: n.old, new: n.new, lenient: true)
        let theirs = TMDLParser.edits(old: b.old, new: b.new, lenient: true)
        return Set(ours.edits.items).isSubset(of: Set(theirs.edits.items)) && real(ours).isSubset(of: real(theirs))
    }
}
