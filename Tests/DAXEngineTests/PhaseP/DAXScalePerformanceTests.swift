import ColumnStore
import Foundation
import Testing

@Suite("Phase P Hướng D — Multi-Core ColumnStore Scale Benchmarks (P4-02)")
struct DAXScalePerformanceTests {
    @Test func parallelAggregationMatchesExactFormulaOnThreeHundredThousandRows() {
        let n = 300_000
        var doubles = [Double](repeating: 0, count: n)
        var ints = [Int64](repeating: 0, count: n)
        for i in 0..<n {
            doubles[i] = Double(i + 1)
            ints[i] = Int64(i + 1)
        }

        let dStats = ColumnParallelAgg.stats(of: doubles)
        let expectedSum = Double(n) * Double(n + 1) / 2.0
        #expect(dStats.count == n)
        #expect(abs(dStats.sum - expectedSum) < 1e-3)
        #expect(dStats.min == 1.0)
        #expect(dStats.max == Double(n))

        let iSum = ColumnParallelAgg.sumIntegers(ints)
        #expect(iSum == Int64(n) * Int64(n + 1) / 2)
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["BIPRO_HEAVY"] == "1"))
    func oneMillionRowParallelScanFinishesUnderBudget() {
        let n = 1_000_000
        let values = (0..<n).map { Double($0 % 1000) * 1.25 }
        let start = ContinuousClock.now
        let stats = ColumnParallelAgg.stats(of: values)
        let elapsed = ContinuousClock.now - start
        #expect(stats.count == n)
        #expect(elapsed < .milliseconds(250), "1M-row parallel scan took \(elapsed)")
    }
}
