import ColumnStore
import Connectors
import Foundation
import SQLite3
import Testing
@testable import BIPro

@Suite("Phase P Hướng B — DirectQuery Router & Options #14/22 (P2-02)")
struct DirectQueryRouterTests {
    @Test func executesLiveDirectQueryAgainstSQLiteWithCacheAndFreshReadOnUpdate() async throws {
        let dbURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("bipro-dq-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: dbURL) }

        var db: OpaquePointer?
        #expect(sqlite3_open(dbURL.path, &db) == SQLITE_OK)
        #expect(sqlite3_exec(db, "CREATE TABLE Sales (Region TEXT, Amount REAL); INSERT INTO Sales VALUES ('North', 100.5), ('North', 49.5), ('South', 200.0);", nil, nil, nil) == SQLITE_OK)
        sqlite3_close(db)

        let router = DirectQueryRouter(config: DirectQueryConfig(maxRows: 500, timeoutSeconds: 15, cacheTTLSeconds: 60))
        let endpoint = DirectQueryEndpoint(dialect: .sqlite, location: dbURL.path, table: "Sales")

        // 1. Chạy lần đầu: đọc trực tiếp từ SQLite (không qua VertiPaq)
        let res1 = try await router.execute(
            endpoint: endpoint,
            groupBy: ["Region"],
            aggregates: [SQLAggregateSpec(alias: "Total", column: "Amount", kind: .sum)],
            orderBy: [SQLSortSpec(column: "Region", ascending: true)]
        )
        #expect(res1.fromCache == false)
        #expect(res1.table.rowCount == 2)
        #expect(res1.table.value(row: 0, column: 0) == .string("North"))
        #expect(res1.table.value(row: 0, column: 1) == .double(150.0))

        // 2. Chạy lần hai: lấy từ cache TTL
        let res2 = try await router.execute(
            endpoint: endpoint,
            groupBy: ["Region"],
            aggregates: [SQLAggregateSpec(alias: "Total", column: "Amount", kind: .sum)],
            orderBy: [SQLSortSpec(column: "Region", ascending: true)]
        )
        #expect(res2.fromCache == true)

        // 3. Cập nhật dữ liệu trực tiếp ngoài SQLite + bypassCache -> thấy số mới ngay!
        var db2: OpaquePointer?
        #expect(sqlite3_open(dbURL.path, &db2) == SQLITE_OK)
        #expect(sqlite3_exec(db2, "INSERT INTO Sales VALUES ('North', 50.0);", nil, nil, nil) == SQLITE_OK)
        sqlite3_close(db2)

        let res3 = try await router.execute(
            endpoint: endpoint,
            groupBy: ["Region"],
            aggregates: [SQLAggregateSpec(alias: "Total", column: "Amount", kind: .sum)],
            orderBy: [SQLSortSpec(column: "Region", ascending: true)],
            bypassCache: true
        )
        #expect(res3.fromCache == false)
        #expect(res3.table.value(row: 0, column: 1) == .double(200.0))
    }

    @Test @MainActor func optionsDialogUnlocksDirectQueryAsFourteenthLocalSection() {
        let dq = OptionsSection.global.first { $0.id == "global.directQuery" }
        #expect(dq?.available == true)
        #expect(TableStorageMode(partitionModeValue: 1) == .directQuery)
        #expect(TableStorageMode.directQuery.partitionModeValue == 1)
    }
}
