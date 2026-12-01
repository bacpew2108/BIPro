import ColumnStore
import Foundation
import SQLite3
import Testing
@testable import Connectors

@Suite("Phase P Hướng A — SQL Query Folding Engine (P1-01)")
struct SQLFoldingEngineTests {
    @Test func foldsPostgresPipelineAndStopsAtNonFoldableStep() throws {
        let steps: [(name: String, expression: String)] = [
            ("Source", #"PostgreSQL.Database("localhost:5432", "salesdb")"#),
            ("public_orders", #"Source{[Schema="public",Item="orders"]}[Data]"#),
            ("Filtered Rows", #"Table.SelectRows(public_orders, each [Region] = "O'Brien" and [Amount] >= 100)"#),
            ("Removed Other Columns", #"Table.SelectColumns(#"Filtered Rows", {"Region", "Amount"})"#),
            ("Renamed Columns", #"Table.RenameColumns(#"Removed Other Columns", {{"Amount", "Sales"}})"#),
            ("Sorted Rows", #"Table.Sort(#"Renamed Columns", {{"Amount", Order.Descending}})"#),
            ("Kept First Rows", #"Table.FirstN(#"Sorted Rows", 50)"#),
            ("Run Python script", #"Python.Execute("output = dataset", [dataset = #"Kept First Rows"])"#),
        ]

        let analysis = try #require(SQLFoldingEngine.analyze(steps: steps))
        #expect(analysis.dialect == .postgres)
        #expect(analysis.foldedStepCount == 7)
        #expect(analysis.statuses.count == 8)
        #expect(analysis.statuses[6].isFolded == true)
        #expect(analysis.statuses[7].isFolded == false)

        let sql = analysis.nativeSQL
        #expect(sql.contains(#"SELECT "Region", "Amount" AS "Sales""#))
        #expect(sql.contains(#"FROM "public"."orders""#))
        #expect(sql.contains(#"'O''Brien'"#)) // SQL injection safe escaping
        #expect(sql.contains(#""Amount" >= 100"#))
        #expect(sql.contains(#"ORDER BY "Amount" DESC"#))
        #expect(sql.contains("LIMIT 50"))
    }

    @Test func rendersDialectSpecificSyntaxForSQLServerMySQLAndSQLite() {
        let tsqlPlan = SQLSelectPlan(
            dialect: .sqlServer,
            schema: "dbo",
            table: "Sales",
            selectedColumns: ["Country", "Revenue"],
            filters: [.compare(column: "Country", op: .startsWith, value: .string("Vi"))],
            orderBy: [SQLSortSpec(column: "Revenue", ascending: false)],
            limit: 10
        )
        let tsql = tsqlPlan.renderSQL()
        #expect(tsql.contains("SELECT TOP (10) [Country], [Revenue]"))
        #expect(tsql.contains("FROM [dbo].[Sales]"))
        #expect(tsql.contains("LIKE N'Vi%'"))
        #expect(!tsql.contains("LIMIT"))

        let mysqlPlan = SQLSelectPlan(
            dialect: .mysql,
            schema: "shop",
            table: "items",
            isDistinct: true,
            groupBy: ["Category"],
            aggregates: [SQLAggregateSpec(alias: "Total", column: "Price", kind: .sum)],
            limit: 20
        )
        let mysql = mysqlPlan.renderSQL()
        #expect(mysql.contains("SELECT DISTINCT `Category`, SUM(`Price`) AS `Total`"))
        #expect(mysql.contains("FROM `shop`.`items`"))
        #expect(mysql.contains("GROUP BY `Category`"))
        #expect(mysql.contains("LIMIT 20"))
    }

    @Test func foldedSQLiteQueryExecutesDirectlyAgainstRealSQLiteDatabase() throws {
        let steps: [(name: String, expression: String)] = [
            ("Source", #"Odbc.DataSource("driver=SQLite3;database=/tmp/demo.sqlite", [HierarchicalNavigation=true])"#),
            ("main_Database", #"Source{[Name="main",Kind="Database"]}[Data]"#),
            ("Orders_Table", #"main_Database{[Name="Orders",Kind="Table"]}[Data]"#),
            ("Filtered", #"Table.SelectRows(Orders_Table, each [Qty] > 2)"#),
            ("Grouped", #"Table.Group(Filtered, {"Region"}, {{"TotalQty", each List.Sum([Qty]), type number}})"#),
            ("Sorted", #"Table.Sort(Grouped, {{"Region", Order.Ascending}})"#),
        ]
        let analysis = try #require(SQLFoldingEngine.analyze(steps: steps))
        #expect(analysis.dialect == .sqlite)
        #expect(analysis.foldedStepCount == 6)

        // Execute generated SQL directly in an in-memory SQLite database!
        var db: OpaquePointer?
        #expect(sqlite3_open(":memory:", &db) == SQLITE_OK)
        defer { sqlite3_close(db) }
        #expect(sqlite3_exec(db, "CREATE TABLE Orders (Region TEXT, Qty INT); INSERT INTO Orders VALUES ('North', 5), ('North', 1), ('South', 4), ('North', 3);", nil, nil, nil) == SQLITE_OK)

        var stmt: OpaquePointer?
        #expect(sqlite3_prepare_v2(db, analysis.nativeSQL, -1, &stmt, nil) == SQLITE_OK)
        defer { sqlite3_finalize(stmt) }
        var results: [(String, Int64)] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let region = String(cString: sqlite3_column_text(stmt, 0))
            let total = sqlite3_column_int64(stmt, 1)
            results.append((region, total))
        }
        #expect(results.count == 2)
        #expect(results[0].0 == "North" && results[0].1 == 8)
        #expect(results[1].0 == "South" && results[1].1 == 4)
    }
}
