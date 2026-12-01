// Phase O Nhóm 1 (O1-04): Bộ dữ liệu mẫu Financials chuẩn 16 cột Power BI Desktop 2.160.1151.0 (SampleData\Financial Sample.xlsx).
import ColumnStore
import Foundation
import MEngine
import PBIXKit

public struct SampleMeasureDef: Sendable, Equatable {
    public let name: String
    public let expression: String
    public let formatString: String

    public init(name: String, expression: String, formatString: String) {
        self.name = name
        self.expression = expression
        self.formatString = formatString
    }
}

public struct SampleDatasetResult: Sendable {
    public let tableName: String
    public let data: TableData
    public let measures: [SampleMeasureDef]

    public init(tableName: String, data: TableData, measures: [SampleMeasureDef]) {
        self.tableName = tableName
        self.data = data
        self.measures = measures
    }
}

/// Sinh bảng mẫu `Financials` (16 cột chuẩn Power BI Desktop) tất định bằng Swift thuần — 0 tệp nhị phân kèm bundle.
public enum SampleDatasetBuilder {
    public static let canonicalColumns: [String] = [
        "Segment", "Country", "Product", "Discount Band",
        "Units Sold", "Manufacturing Price", "Sale Price",
        "Gross Sales", "Discounts", "Sales", "COGS", "Profit",
        "Date", "Month Number", "Month Name", "Year",
    ]

    public static func buildFinancialsDataset() -> SampleDatasetResult {
        let segments = ["Government", "Midmarket", "Channel Partners", "Enterprise", "Small Business"]
        let countries = ["Canada", "France", "Germany", "Mexico", "United States of America"]
        let products: [(name: String, mfg: Double, baseSale: Double)] = [
            ("Carretera", 3, 20),
            ("Montana", 5, 125),
            ("Paseo", 10, 300),
            ("Velo", 120, 350),
            ("VTT", 250, 12),
            ("Amarilla", 260, 15),
        ]
        let discountBands: [(name: String, rate: Double)] = [
            ("None", 0.0),
            ("Low", 0.03),
            ("Medium", 0.07),
            ("High", 0.12),
        ]
        let monthNames = [
            "January", "February", "March", "April", "May", "June",
            "July", "August", "September", "October", "November", "December",
        ]
        let dates: [(year: Int, month: Int)] = [
            (2024, 1), (2024, 2), (2024, 3), (2024, 4), (2024, 5), (2024, 6),
            (2024, 7), (2024, 8), (2024, 9), (2024, 10), (2024, 11), (2024, 12),
            (2025, 1), (2025, 2), (2025, 3), (2025, 4),
        ]

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let epoch = cal.date(from: DateComponents(year: 1899, month: 12, day: 30)) ?? Date(timeIntervalSince1970: -2_209_161_600)

        var seed: UInt64 = 2_026_113_001
        func nextRand() -> UInt64 {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return seed >> 16
        }

        var rows: [[MValue]] = []
        rows.reserveCapacity(480)

        // 16 tháng × 5 quốc gia × 6 sản phẩm = 480 dòng tất định, đồng đều trên mọi chiều
        for (year, month) in dates {
            let dateObj = cal.date(from: DateComponents(year: year, month: month, day: 1)) ?? epoch
            let serial = floor(dateObj.timeIntervalSince(epoch) / 86_400.0)
            for (ci, country) in countries.enumerated() {
                for (pi, product) in products.enumerated() {
                    let segIdx = Int((nextRand() + UInt64(ci + pi)) % UInt64(segments.count))
                    let bandIdx = Int((nextRand() + UInt64(month + pi)) % UInt64(discountBands.count))
                    let seg = segments[segIdx]
                    let band = discountBands[bandIdx]
                    let units = Double(250 + Int(nextRand() % 2800))
                    let salePrice = product.baseSale
                    let gross = (units * salePrice).rounded()
                    let disc = (gross * band.rate).rounded()
                    let sales = gross - disc
                    let cogsRate = 0.55 + Double((pi + segIdx) % 4) * 0.06
                    let cogs = (units * salePrice * cogsRate).rounded()
                    let profit = sales - cogs

                    rows.append([
                        .text(seg),
                        .text(country),
                        .text(product.name),
                        .text(band.name),
                        .number(units),
                        .number(product.mfg),
                        .number(salePrice),
                        .number(gross),
                        .number(disc),
                        .number(sales),
                        .number(cogs),
                        .number(profit),
                        .date(serial),
                        .number(Double(month)),
                        .text(monthNames[month - 1]),
                        .number(Double(year)),
                    ])
                }
            }
        }

        let types: [MType?] = [
            MType(.text, isNullable: true),
            MType(.text, isNullable: true),
            MType(.text, isNullable: true),
            MType(.text, isNullable: true),
            MType(.number, isNullable: true),
            MType(.number, isNullable: true),
            MType(.number, isNullable: true),
            MType(.number, isNullable: true),
            MType(.number, isNullable: true),
            MType(.number, isNullable: true),
            MType(.number, isNullable: true),
            MType(.number, isNullable: true),
            MType(.date, isNullable: true),
            MType(.int64, isNullable: true),
            MType(.text, isNullable: true),
            MType(.int64, isNullable: true),
        ]
        let tableData: TableData
        if let built = try? MTables.build(names: canonicalColumns, types: types, rows: rows) {
            tableData = built
        } else if let empty = try? TableData(columns: []) {
            tableData = empty
        } else {
            preconditionFailure("Empty TableData should never fail")
        }
        let measures: [SampleMeasureDef] = [
            SampleMeasureDef(name: "Total Sales", expression: "SUM('Financials'[Sales])", formatString: "$#,0"),
            SampleMeasureDef(name: "Total Profit", expression: "SUM('Financials'[Profit])", formatString: "$#,0"),
            SampleMeasureDef(name: "Profit Margin %", expression: "DIVIDE([Total Profit], [Total Sales], 0)", formatString: "0.0%"),
        ]
        return SampleDatasetResult(tableName: "Financials", data: tableData, measures: measures)
    }
}

extension DocumentState {
    /// Nạp bộ dữ liệu mẫu `Financials` (16 cột + 3 measure mẫu) trực tiếp vào mô hình hiện tại (O1-04).
    @discardableResult
    func loadSampleFinancialsDataset() -> String? {
        guard getDataBlocker == nil else { return getDataBlocker }
        let sample = SampleDatasetBuilder.buildFinancialsDataset()
        let uniqueTableName = TableNaming.uniqueName(sample.tableName, taken: existingTableNames)
        if let reason = loadFromGetData([LoadedTable(name: uniqueTableName, data: sample.data)]) {
            return reason
        }
        let measureEdits: [ModelEdit] = sample.measures.map { m in
            let expr = uniqueTableName == sample.tableName
                ? m.expression
                : m.expression.replacingOccurrences(of: "'Financials'", with: "'\(uniqueTableName)'")
            return .addMeasure(NewMeasure(
                table: uniqueTableName,
                name: m.name,
                expression: expr,
                formatString: m.formatString
            ))
        }
        _ = modelEditor.apply(measureEdits)
        table = uniqueTableName
        showData = true
        return nil
    }
}
