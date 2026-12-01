import Foundation
import PBIXKit
import Testing
@testable import BIPro

@Suite("Phase P Hướng A — Incremental Refresh Policy (P1-02)")
struct IncrementalRefreshTests {
    @Test func validatesRangeStartRangeEndAndComputesDeterministicWindow() throws {
        let policy = IncrementalRefreshPolicy(
            tableName: "FactSales",
            dateColumn: "OrderDate",
            archivePeriods: 3,
            archiveUnit: .year,
            refreshPeriods: 14,
            refreshUnit: .day,
            onlyRefreshCompletePeriods: true
        )

        #expect(policy.validate(availableParameters: ["Region"]) != nil)
        #expect(policy.validate(availableParameters: ["RangeStart", "RangeEnd"]) == nil)

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = cal.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 14, minute: 30))!
        let window = policy.computeWindow(relativeTo: now, calendar: cal)

        let expectedEnd = cal.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 0, minute: 0))!
        let expectedRefreshStart = cal.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 0, minute: 0))!
        let expectedArchiveStart = cal.date(from: DateComponents(year: 2023, month: 6, day: 15, hour: 0, minute: 0))!

        #expect(window.refreshEnd == expectedEnd)
        #expect(window.refreshStart == expectedRefreshStart)
        #expect(window.archiveStart == expectedArchiveStart)
    }

    @Test func encodesAndDecodesPolicyMapRoundTrip() throws {
        let policy = IncrementalRefreshPolicy(tableName: "Orders", dateColumn: "Date", archivePeriods: 2, archiveUnit: .quarter, refreshPeriods: 7, refreshUnit: .day)
        let encoded = try #require(IncrementalRefreshPolicy.encodeMap(["Orders": policy]))
        let decoded = IncrementalRefreshPolicy.decodeMap(from: encoded)
        #expect(decoded["Orders"] == policy)
    }
}
