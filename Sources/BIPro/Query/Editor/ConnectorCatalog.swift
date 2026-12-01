import Foundation
import Connectors

enum ConnectorCategory: CaseIterable {
    case all, file, database, web
}

struct ConnectorEntry: Identifiable {
    let kind: SourceKind
    let title: String
    let detail: String
    let category: ConnectorCategory
    let isDefault: Bool

    var id: SourceKind { kind }
    var isAvailable: Bool {
        ConnectorCatalog.availableKinds.contains(kind)
    }

    @MainActor var localizedTitle: String {
        switch kind {
        case .excel: bi(title, "Excel Workbook")
        case .csv: bi(title, "Text / CSV")
        case .json: bi(title, "JSON File")
        case .parquet: bi(title, "Apache Parquet")
        case .sqlite: bi(title, "SQLite Database")
        case .postgres: bi(title, "PostgreSQL Database")
        case .mysql: bi(title, "MySQL Database")
        case .sqlServer: bi(title, "SQL Server Database")
        case .web: bi(title, "Web / REST API")
        case .odata: bi(title, "OData Feed")
        case .folder: bi(title, "Folder")
        }
    }

    @MainActor var localizedDetail: String {
        switch kind {
        case .excel: bi(detail, "Microsoft Excel spreadsheet (.xlsx)")
        case .csv: bi(detail, "Comma- or tab-separated text files (.csv, .tsv, .txt)")
        case .json: bi(detail, "JavaScript Object Notation structured document (.json)")
        case .parquet: bi(detail, "Columnar binary storage format (.parquet)")
        case .sqlite: bi(detail, "Local embedded relational database (.sqlite, .db)")
        case .postgres: bi(detail, "Open-source relational database server")
        case .mysql: bi(detail, "MySQL / MariaDB relational database server (native wire protocol)")
        case .sqlServer: bi(detail, "Microsoft SQL Server database (native TDS 7.4)")
        case .web: bi(detail, "Load JSON, CSV, or XML from HTTP/HTTPS REST endpoints")
        case .odata: bi(detail, "Connect to OData v3/v4 feeds with $metadata discovery and paging")
        case .folder: bi(detail, "List and combine files from a local folder")
        }
    }
}

enum ConnectorCatalog {
    static var availableKinds: Set<SourceKind> = [.excel, .csv, .json, .parquet, .sqlite, .postgres, .mysql, .sqlServer, .web, .odata, .folder]

    static let entries: [ConnectorEntry] = [
        ConnectorEntry(
            kind: .excel,
            title: "Sổ làm việc Excel",
            detail: "Bảng tính Microsoft Excel (.xlsx)",
            category: .file,
            isDefault: true
        ),
        ConnectorEntry(
            kind: .csv,
            title: "Văn bản / CSV",
            detail: "Tệp văn bản phân cách bằng dấu phẩy hoặc tab (.csv, .tsv, .txt)",
            category: .file,
            isDefault: false
        ),
        ConnectorEntry(
            kind: .json,
            title: "Tệp JSON",
            detail: "Tài liệu cấu trúc JavaScript Object Notation (.json)",
            category: .file,
            isDefault: false
        ),
        ConnectorEntry(
            kind: .parquet,
            title: "Apache Parquet",
            detail: "Định dạng lưu trữ nhị phân dạng cột tối ưu (.parquet)",
            category: .file,
            isDefault: false
        ),
        ConnectorEntry(
            kind: .folder,
            title: "Thư mục",
            detail: "Liệt kê và gộp tệp từ một thư mục cục bộ",
            category: .file,
            isDefault: false
        ),
        ConnectorEntry(
            kind: .sqlite,
            title: "Cơ sở dữ liệu SQLite",
            detail: "Cơ sở dữ liệu quan hệ nhúng cục bộ (.sqlite, .db)",
            category: .database,
            isDefault: false
        ),
        ConnectorEntry(
            kind: .postgres,
            title: "Cơ sở dữ liệu PostgreSQL",
            detail: "Hệ quản trị cơ sở dữ liệu quan hệ mã nguồn mở",
            category: .database,
            isDefault: false
        ),
        ConnectorEntry(
            kind: .mysql,
            title: "Cơ sở dữ liệu MySQL",
            detail: "Máy chủ MySQL / MariaDB (giao thức gốc v10)",
            category: .database,
            isDefault: false
        ),
        ConnectorEntry(
            kind: .sqlServer,
            title: "Cơ sở dữ liệu SQL Server",
            detail: "Microsoft SQL Server (giao thức gốc TDS 7.4)",
            category: .database,
            isDefault: false
        ),
        ConnectorEntry(
            kind: .web,
            title: "Web / REST API",
            detail: "Nạp JSON, CSV hoặc XML từ địa chỉ HTTP/HTTPS kèm xác thực Keychain",
            category: .web,
            isDefault: false
        ),
        ConnectorEntry(
            kind: .odata,
            title: "Nguồn cấp OData",
            detail: "Kết nối nguồn OData v3/v4, tự đọc $metadata và phân trang @odata.nextLink",
            category: .web,
            isDefault: false
        )
    ]

    static func visible(category: ConnectorCategory, query: String) -> [ConnectorEntry] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        return entries.filter { entry in
            if category != .all && entry.category != category {
                return false
            }
            if trimmed.isEmpty {
                return true
            }
            let searchTarget = "\(entry.title) \(entry.detail) \(entry.kind.rawValue)"
            return searchTarget.range(of: trimmed, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }

    static func count(for category: ConnectorCategory, query: String) -> Int {
        visible(category: category, query: query).count
    }
}
