// Phase O Nhóm 4 (O4-02): Xuất trực tiếp dữ liệu sang tệp Excel OOXML `.xlsx` thuần Swift (tái sử dụng `PBIXKit.ZipWriter`).
import ColumnStore
import Foundation
import PBIXKit

public enum XLSXCellValue: Equatable, Sendable {
    case empty
    case text(String)
    case number(Double)
    case bool(Bool)
    case dateSerial(Double)
}

public struct XLSXWorksheetSpec: Equatable, Sendable {
    public var sheetName: String
    public var headers: [String]
    public var rows: [[XLSXCellValue]]

    public init(sheetName: String = "Data", headers: [String], rows: [[XLSXCellValue]]) {
        self.sheetName = Self.sanitizeSheetName(sheetName)
        self.headers = headers
        self.rows = rows
    }

    public static func sanitizeSheetName(_ raw: String) -> String {
        let forbidden = CharacterSet(charactersIn: "\\/?*[]:")
        let cleaned = String(raw.unicodeScalars.map { forbidden.contains($0) ? "_" : Character($0) })
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let nonEmpty = cleaned.isEmpty ? "Sheet1" : cleaned
        return String(nonEmpty.prefix(31))
    }
}

public enum XLSXExporter {
    /// Tạo tệp `.xlsx` chuẩn OOXML (ZIP) bằng Swift thuần — mở sạch trên Microsoft Excel, Apple Numbers và `ExcelSource`.
    public static func export(spec: XLSXWorksheetSpec) throws -> Data {
        var sharedStrings: [String] = []
        var sharedIndex: [String: Int] = [:]

        func intern(_ s: String) -> Int {
            if let idx = sharedIndex[s] { return idx }
            let idx = sharedStrings.count
            sharedStrings.append(s)
            sharedIndex[s] = idx
            return idx
        }

        // 1. Build sheet1.xml
        var sheetXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
        <sheetData>
        """
        // Header row (style s="1" bold)
        if !spec.headers.isEmpty {
            sheetXML += "<row r=\"1\">"
            for (cIdx, h) in spec.headers.enumerated() {
                let ref = "\(columnLetters(cIdx))1"
                let sIdx = intern(h)
                sheetXML += "<c r=\"\(ref)\" t=\"s\" s=\"1\"><v>\(sIdx)</v></c>"
            }
            sheetXML += "</row>"
        }

        // Data rows
        let rowOffset = spec.headers.isEmpty ? 1 : 2
        for (rIdx, row) in spec.rows.enumerated() {
            let excelRow = rIdx + rowOffset
            sheetXML += "<row r=\"\(excelRow)\">"
            for (cIdx, cell) in row.enumerated() {
                let ref = "\(columnLetters(cIdx))\(excelRow)"
                switch cell {
                case .empty:
                    break
                case .text(let s):
                    let sIdx = intern(s)
                    sheetXML += "<c r=\"\(ref)\" t=\"s\"><v>\(sIdx)</v></c>"
                case .number(let n):
                    if n.isFinite {
                        let numStr = n.rounded() == n && abs(n) < 1e15 ? String(Int64(n)) : String(n)
                        sheetXML += "<c r=\"\(ref)\"><v>\(numStr)</v></c>"
                    }
                case .bool(let b):
                    sheetXML += "<c r=\"\(ref)\" t=\"b\"><v>\(b ? 1 : 0)</v></c>"
                case .dateSerial(let serial):
                    if serial.isFinite {
                        sheetXML += "<c r=\"\(ref)\" s=\"2\"><v>\(serial)</v></c>"
                    }
                }
            }
            sheetXML += "</row>"
        }
        sheetXML += "</sheetData></worksheet>"

        // 2. sharedStrings.xml
        var ssXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" count="\(sharedStrings.count)" uniqueCount="\(sharedStrings.count)">
        """
        for s in sharedStrings {
            ssXML += "<si><t xml:space=\"preserve\">\(xmlEscape(s))</t></si>"
        }
        ssXML += "</sst>"

        // 3. styles.xml (0 = default, 1 = bold header, 2 = date yyyy-mm-dd numFmtId=14)
        let stylesXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
        <fonts count="2">
          <font><sz val="11"/><name val="Calibri"/></font>
          <font><b/><sz val="11"/><name val="Calibri"/></font>
        </fonts>
        <fills count="1"><fill><patternFill patternType="none"/></fill></fills>
        <borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>
        <cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
        <cellXfs count="3">
          <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
          <xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>
          <xf numFmtId="14" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>
        </cellXfs>
        </styleSheet>
        """

        // 4. workbook.xml, rels, [Content_Types].xml
        let workbookXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
        <sheets><sheet name="\(xmlEscape(spec.sheetName))" sheetId="1" r:id="rId1"/></sheets>
        </workbook>
        """

        let workbookRelsXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
          <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
          <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/sharedStrings" Target="sharedStrings.xml"/>
        </Relationships>
        """

        let rootRelsXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
        </Relationships>
        """

        let contentTypesXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
          <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
          <Default Extension="xml" ContentType="application/xml"/>
          <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
          <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
          <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
          <Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/>
        </Types>
        """

        let members: [(path: String, source: ZipWriter.Source)] = [
            ("[Content_Types].xml", .bytes(Data(contentTypesXML.utf8), method: 8)),
            ("_rels/.rels", .bytes(Data(rootRelsXML.utf8), method: 8)),
            ("xl/workbook.xml", .bytes(Data(workbookXML.utf8), method: 8)),
            ("xl/_rels/workbook.xml.rels", .bytes(Data(workbookRelsXML.utf8), method: 8)),
            ("xl/styles.xml", .bytes(Data(stylesXML.utf8), method: 8)),
            ("xl/sharedStrings.xml", .bytes(Data(ssXML.utf8), method: 8)),
            ("xl/worksheets/sheet1.xml", .bytes(Data(sheetXML.utf8), method: 8)),
        ]
        return try ZipWriter.write(members)
    }

    /// Xuất trực tiếp một `TableData` (Power Query hoặc Model) sang `.xlsx`.
    public static func export(table: TableData, sheetName: String = "Data") throws -> Data {
        let headers = table.columns.map(\.name)
        var rows: [[XLSXCellValue]] = []
        rows.reserveCapacity(table.rowCount)
        for r in 0..<table.rowCount {
            var line: [XLSXCellValue] = []
            line.reserveCapacity(table.columns.count)
            for c in 0..<table.columns.count {
                if table.error(row: r, column: c) != nil {
                    line.append(.empty)
                } else {
                    switch table.value(row: r, column: c) {
                    case .blank: line.append(.empty)
                    case .integer(let i): line.append(.number(Double(i)))
                    case .double(let d): line.append(.number(d))
                    case .currency(let scaled): line.append(.number(Double(scaled) / 10_000.0))
                    case .boolean(let b): line.append(.bool(b))
                    case .string(let s): line.append(.text(s))
                    case .dateTime(let serial): line.append(.dateSerial(serial))
                    }
                }
            }
            rows.append(line)
        }
        return try export(spec: XLSXWorksheetSpec(sheetName: sheetName, headers: headers, rows: rows))
    }

    /// Xuất `DataView` của một visual sang `.xlsx` (tái dùng `VisualCSVExporter.tabularRows`).
    static func export(dataView: DataView, sheetName: String = "Visual") throws -> Data {
        let (headers, strRows) = try VisualCSVExporter.tabularRows(from: dataView)
        let rows: [[XLSXCellValue]] = strRows.map { line in
            line.map { text -> XLSXCellValue in
                if text.isEmpty { return .empty }
                if let n = Double(text), n.isFinite { return .number(n) }
                return .text(text)
            }
        }
        return try export(spec: XLSXWorksheetSpec(sheetName: sheetName, headers: headers, rows: rows))
    }

    private static func columnLetters(_ index: Int) -> String {
        var n = index + 1
        var out = ""
        while n > 0 {
            let rem = (n - 1) % 26
            out = String(UnicodeScalar(65 + rem)!) + out
            n = (n - 1) / 26
        }
        return out
    }

    private static func xmlEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}
