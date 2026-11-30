// Phase K3-03: Phân tích XML bằng Foundation XMLParser (Desktop 2.160, probe Đợt 2).
// - `Xml.Tables`: trả bảng (Name, Table) nhóm phần tử con theo tên; nút lá text dùng cột `Element:Text`, thuộc tính dùng `Attribute:<tên>`.
// - `Xml.Document`: trả bảng (Name, Namespace, Value, Attributes) đệ quy.
// - Đầu vào null → Expression.Error; XML rỗng hoặc hỏng → DataFormat.Error.

import ColumnStore
import Foundation
import PBIXKit

public enum MXml {
    final class ElementNode {
        let name: String
        let namespace: String
        let attributes: [(name: String, value: String)]
        var children: [ElementNode] = []
        var textChunks: [String] = []

        init(name: String, namespace: String, attributes: [(name: String, value: String)]) {
            self.name = name
            self.namespace = namespace
            self.attributes = attributes
        }

        var trimmedText: String {
            textChunks.joined()
        }
    }

    private final class TreeDelegate: NSObject, XMLParserDelegate {
        var root: ElementNode?
        var stack: [ElementNode] = []
        var parseError: Error?

        func parser(_ parser: XMLParser, didStartElement elementName: String,
                    namespaceURI: String?, qualifiedName qName: String?,
                    attributes attributeDict: [String: String] = [:]) {
            let sortedAttrs = attributeDict.keys.sorted().map { ($0, attributeDict[$0] ?? "") }
            let node = ElementNode(name: elementName, namespace: namespaceURI ?? "", attributes: sortedAttrs)
            if let parent = stack.last {
                parent.children.append(node)
            } else {
                root = node
            }
            stack.append(node)
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            stack.last?.textChunks.append(string)
        }

        func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
            if let text = String(data: CDATABlock, encoding: .utf8) {
                stack.last?.textChunks.append(text)
            }
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String,
                    namespaceURI: String?, qualifiedName qName: String?) {
            if !stack.isEmpty { stack.removeLast() }
        }

        func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
            self.parseError = parseError
        }
    }

    private static func parseRoot(_ data: Data) throws -> ElementNode {
        let trimmed = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else {
            throw MError(reason: "DataFormat.Error",
                         message: lt("Phân tích XML thất bại: thiếu phần tử gốc.",
                                     "Xml processing failed. Either the input is invalid or it isn't supported. (Internal error: Root element is missing.)"))
        }
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = false
        let delegate = TreeDelegate()
        parser.delegate = delegate
        guard parser.parse(), delegate.parseError == nil, let root = delegate.root else {
            let detail = delegate.parseError?.localizedDescription ?? "Invalid XML"
            throw MError(reason: "DataFormat.Error",
                         message: lt("Phân tích XML thất bại: \(detail)",
                                     "Xml processing failed. Either the input is invalid or it isn't supported. (Internal error: \(detail))"))
        }
        return root
    }

    private static func attributesTable(_ attrs: [(name: String, value: String)]) throws -> TableData {
        let rows: [[MValue]] = attrs.map { [.text($0.name), .text(""), .text($0.value)] }
        return try MTables.build(
            names: ["Name", "Namespace", "Value"],
            types: [MType(.text, isNullable: true), MType(.text, isNullable: true), MType(.text, isNullable: true)],
            rows: rows
        )
    }

    private static func documentRow(for node: ElementNode) throws -> [MValue] {
        let value: MValue
        if !node.children.isEmpty {
            let childRows = try node.children.map { try documentRow(for: $0) }
            let childTable = try MTables.build(
                names: ["Name", "Namespace", "Value", "Attributes"],
                types: [MType(.text, isNullable: true), MType(.text, isNullable: true), nil, nil],
                rows: childRows
            )
            value = .table(childTable)
        } else {
            let txt = node.trimmedText
            value = txt.isEmpty ? .null : .text(txt)
        }
        let attrs = try attributesTable(node.attributes)
        return [.text(node.name), .text(node.namespace), value, .table(attrs)]
    }

    /// `Xml.Document`: bảng 4 cột `Name`, `Namespace`, `Value`, `Attributes`.
    public static func document(_ data: Data) throws -> TableData {
        let root = try parseRoot(data)
        return try MTables.build(
            names: ["Name", "Namespace", "Value", "Attributes"],
            types: [MType(.text, isNullable: true), MType(.text, isNullable: true), nil, nil],
            rows: [try documentRow(for: root)]
        )
    }

    /// Xây bảng cho một tập phần tử cùng tên trong `Xml.Tables`.
    private static func groupTable(for nodes: [ElementNode]) throws -> TableData {
        var columnOrder: [String] = []
        var seenColumns = Set<String>()
        func register(_ name: String) {
            if seenColumns.insert(name).inserted { columnOrder.append(name) }
        }

        var rowMaps: [[String: MValue]] = []
        for node in nodes {
            var map: [String: MValue] = [:]
            if node.children.isEmpty {
                let text = node.trimmedText
                if !text.isEmpty || node.attributes.isEmpty {
                    register("Element:Text")
                    map["Element:Text"] = text.isEmpty ? .null : .text(text)
                }
            } else {
                var childOrder: [String] = []
                var childGroups: [String: [ElementNode]] = [:]
                for child in node.children {
                    if childGroups[child.name] == nil { childOrder.append(child.name) }
                    childGroups[child.name, default: []].append(child)
                }
                for childName in childOrder {
                    let group = childGroups[childName] ?? []
                    register(childName)
                    if group.count == 1, let single = group.first, single.children.isEmpty, single.attributes.isEmpty {
                        let txt = single.trimmedText
                        map[childName] = txt.isEmpty ? .null : .text(txt)
                    } else {
                        map[childName] = .table(try groupTable(for: group))
                    }
                }
            }
            for attr in node.attributes {
                let colName = "Attribute:\(attr.name)"
                register(colName)
                map[colName] = .text(attr.value)
            }
            rowMaps.append(map)
        }

        if columnOrder.isEmpty {
            columnOrder = ["Element:Text"]
        }
        let rows: [[MValue]] = rowMaps.map { map in
            columnOrder.map { map[$0] ?? .null }
        }
        return try MTables.build(
            names: columnOrder,
            types: Array(repeating: nil, count: columnOrder.count),
            rows: rows
        )
    }

    /// `Xml.Tables`: bảng 2 cột `Name`, `Table` theo nhóm phần tử con của gốc.
    public static func tables(_ data: Data) throws -> TableData {
        let root = try parseRoot(data)
        if root.children.isEmpty {
            let tbl = try groupTable(for: [root])
            return try MTables.build(
                names: ["Name", "Table"],
                types: [MType(.text, isNullable: true), nil],
                rows: [[.text(root.name), .table(tbl)]]
            )
        }
        var childOrder: [String] = []
        var childGroups: [String: [ElementNode]] = [:]
        for child in root.children {
            if childGroups[child.name] == nil { childOrder.append(child.name) }
            childGroups[child.name, default: []].append(child)
        }
        // Desktop 2.160: khi mọi phần tử con trực tiếp của gốc đều duy nhất và là lá text không thuộc tính
        // (ví dụ <r><a>hello</a></r>), Xml.Tables trả bảng 1 dòng với các cột mang tên phần tử con (+ Attribute:* của gốc).
        // Khi có thẻ lặp lại hoặc có con lồng (ví dụ <r><a>1</a><a>2</a></r>), trả bảng (Name, Table).
        let allUniqueSimpleLeaves = childOrder.allSatisfy { name in
            guard let group = childGroups[name], group.count == 1, let child = group.first else { return false }
            return child.children.isEmpty && child.attributes.isEmpty
        }
        if allUniqueSimpleLeaves {
            return try groupTable(for: [root])
        }
        let rows: [[MValue]] = try childOrder.map { name in
            let tbl = try groupTable(for: childGroups[name] ?? [])
            return [.text(name), .table(tbl)]
        }
        return try MTables.build(
            names: ["Name", "Table"],
            types: [MType(.text, isNullable: true), nil],
            rows: rows
        )
    }
}

enum XmlLibrary {
    private static func xmlData(from value: MValue, function: String) throws -> Data {
        switch value {
        case .binary(let data): return data
        case .text(let text): return Data(text.utf8)
        default:
            throw MError.expression(lt("\(function): tham số phải có kiểu Text hoặc Binary, nhận \(value.kindName).",
                                       "The parameter is expected to be of type Text.Type or Binary.Type."))
        }
    }

    static let functions: [MFunction] = [
        MFunction(
            name: "Xml.Tables",
            parameters: [MParameter(name: "contentsOrXml"), MParameter(name: "options", isOptional: true), MParameter(name: "encoding", isOptional: true)],
            observed: true
        ) { args in
            let data = try xmlData(from: args[0], function: "Xml.Tables")
            return .table(try MXml.tables(data))
        },

        MFunction(
            name: "Xml.Document",
            parameters: [MParameter(name: "contentsOrXml"), MParameter(name: "options", isOptional: true), MParameter(name: "encoding", isOptional: true)],
            observed: true
        ) { args in
            let data = try xmlData(from: args[0], function: "Xml.Document")
            return .table(try MXml.document(data))
        },
    ]
}
