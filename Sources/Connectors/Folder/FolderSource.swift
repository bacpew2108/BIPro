// Phase K6-04: Nguồn thư mục (`FolderSource`) dùng cho Navigator và `Folder.Files` (REA `FolderFormula`, `ev_d93c0408ce8d591a`).

import ColumnStore
import Foundation
import PBIXKit

public struct FolderFileMetadata: Sendable, Equatable {
    public let url: URL
    public let name: String
    public let fileExtension: String
    public let folderPath: String
    public let dateAccessed: Double?
    public let dateModified: Double?
    public let dateCreated: Double?
    public let size: Int64
    public let isHidden: Bool
    public let isReadOnly: Bool

    public init(
        url: URL,
        name: String,
        fileExtension: String,
        folderPath: String,
        dateAccessed: Double?,
        dateModified: Double?,
        dateCreated: Double?,
        size: Int64,
        isHidden: Bool,
        isReadOnly: Bool
    ) {
        self.url = url
        self.name = name
        self.fileExtension = fileExtension
        self.folderPath = folderPath
        self.dateAccessed = dateAccessed
        self.dateModified = dateModified
        self.dateCreated = dateCreated
        self.size = size
        self.isHidden = isHidden
        self.isReadOnly = isReadOnly
    }
}

public struct FolderSource: DataSource {
    public let kind: SourceKind = .folder
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func items() async throws -> [any SourceItem] {
        let files = try Self.enumerateFiles(at: url)
        let folderName = url.lastPathComponent.isEmpty ? "Folder" : url.lastPathComponent
        return [FolderTableItem(name: folderName, rootURL: url, files: files)]
    }

    /// Quét đệ quy danh sách tệp trong thư mục `rootURL` (bỏ qua `.DS_Store`, sắp xếp ổn định theo đường dẫn).
    public static func enumerateFiles(at rootURL: URL) throws -> [FolderFileMetadata] {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: rootURL.path, isDirectory: &isDir), isDir.boolValue else {
            throw SourceError.unreadable(
                lt("Không tìm thấy thư mục \"\(rootURL.path)\".", "Couldn't find the folder \"\(rootURL.path)\".")
            )
        }
        let keys: [URLResourceKey] = [
            .isRegularFileKey, .isDirectoryKey, .nameKey,
            .contentAccessDateKey, .contentModificationDateKey, .creationDateKey,
            .fileSizeKey, .isHiddenKey, .isWritableKey,
        ]
        guard let enumerator = FileManager.default.enumerator(
            at: rootURL,
            includingPropertiesForKeys: keys,
            options: [],
            errorHandler: nil
        ) else {
            throw SourceError.unreadable(
                lt("Không đọc được nội dung thư mục \"\(rootURL.path)\".", "Couldn't read the folder \"\(rootURL.path)\".")
            )
        }
        var result: [FolderFileMetadata] = []
        while let entry = enumerator.nextObject() as? URL {
            let values = try? entry.resourceValues(forKeys: Set(keys))
            guard values?.isRegularFile == true else { continue }
            let fileName = values?.name ?? entry.lastPathComponent
            if fileName == ".DS_Store" { continue }
            let ext = entry.pathExtension.isEmpty ? "" : ".\(entry.pathExtension)"
            var parentPath = entry.deletingLastPathComponent().path
            if !parentPath.hasSuffix("/") { parentPath += "/" }
            let isHidden = (values?.isHidden == true) || fileName.hasPrefix(".")
            let isReadOnly = values?.isWritable == false
            result.append(FolderFileMetadata(
                url: entry,
                name: fileName,
                fileExtension: ext,
                folderPath: parentPath,
                dateAccessed: values?.contentAccessDate.map(oleSerial),
                dateModified: values?.contentModificationDate.map(oleSerial),
                dateCreated: values?.creationDate.map(oleSerial),
                size: Int64(values?.fileSize ?? 0),
                isHidden: isHidden,
                isReadOnly: isReadOnly
            ))
        }
        result.sort { lhs, rhs in
            if lhs.folderPath != rhs.folderPath { return lhs.folderPath.localizedStandardCompare(rhs.folderPath) == .orderedAscending }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
        return result
    }

    private static func oleSerial(_ date: Date) -> Double {
        // OLE Automation epoch: 1899-12-30 00:00:00 UTC = -2209161600s kể từ 1970-01-01
        let tzOffset = Double(TimeZone.current.secondsFromGMT(for: date))
        return (date.timeIntervalSince1970 + tzOffset + 2_209_161_600.0) / 86_400.0
    }
}

public struct FolderTableItem: SourceItem {
    public let name: String
    public let kind: SourceItemKind = .table
    public let rootURL: URL
    public let files: [FolderFileMetadata]

    public var columns: [SourceColumn]? {
        [
            SourceColumn(name: "Content", type: .string),
            SourceColumn(name: "Name", type: .string),
            SourceColumn(name: "Extension", type: .string),
            SourceColumn(name: "Date accessed", type: .dateTime),
            SourceColumn(name: "Date modified", type: .dateTime),
            SourceColumn(name: "Date created", type: .dateTime),
            SourceColumn(name: "Attributes", type: .string),
            SourceColumn(name: "Folder Path", type: .string),
        ]
    }

    public var rowCountHint: Int? { files.count }

    public func preview(limit: Int) async throws -> TableData {
        try buildTable(Array(files.prefix(max(limit, 0))))
    }

    public func load(progress: SourceProgress?) async throws -> TableData {
        progress?(1)
        return try buildTable(files)
    }

    private func buildTable(_ slice: [FolderFileMetadata]) throws -> TableData {
        try TableData(columns: [
            TableColumn(name: "Content", data: ColumnBuilder.strings(Array(repeating: "Binary", count: slice.count)), sourceType: .binary),
            TableColumn(name: "Name", data: ColumnBuilder.strings(slice.map(\.name))),
            TableColumn(name: "Extension", data: ColumnBuilder.strings(slice.map(\.fileExtension))),
            TableColumn(name: "Date accessed", data: ColumnBuilder.dateTimes(slice.map(\.dateAccessed))),
            TableColumn(name: "Date modified", data: ColumnBuilder.dateTimes(slice.map(\.dateModified))),
            TableColumn(name: "Date created", data: ColumnBuilder.dateTimes(slice.map(\.dateCreated))),
            TableColumn(name: "Attributes", data: ColumnBuilder.strings(Array(repeating: "Record", count: slice.count)), sourceType: .record),
            TableColumn(name: "Folder Path", data: ColumnBuilder.strings(slice.map(\.folderPath))),
        ])
    }
}
