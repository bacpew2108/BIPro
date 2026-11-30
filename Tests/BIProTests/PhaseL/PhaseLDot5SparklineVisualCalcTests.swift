import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// Phase L Đợt 5 (T040): Sparkline (`L5-01`) & Visual Calculations (`L5-02` — đủ 11 hàm cửa sổ & phân cấp).
@Suite("Phase L Đợt 5 — Sparkline & Visual Calculations")
struct PhaseLDot5SparklineVisualCalcTests {

    // MARK: L5-01 — SparklineSpec

    @Test func sparklineMaxFiveLimitAndPBIRRoundTrip() throws {
        let specs = (1...7).map { i in
            SparklineSpec(
                id: "sp-\(i)",
                yTable: "Sales",
                yField: "Metric\(i)",
                yIsMeasure: true,
                aggregation: "sum",
                xTable: "Date",
                xField: "Month",
                chartType: i % 2 == 0 ? .column : .line,
                colorHex: "#118DFF",
                highlightPoints: [.min, .max]
            )
        }
        let jsonStr = try #require(SparklineSpec.encodePBIRArrayJSON(specs))
        let rawObj = try JSONValue.parse(Data("{\"sparkline\":\(jsonStr)}".utf8))
        let decoded = SparklineSpec.loadAll(from: ObjectProperties(rawObj))
        #expect(decoded.count == SparklineSpec.maxPerVisual) // giới hạn tối đa 5
        #expect(decoded[0].id == "sp-1")
        #expect(decoded[0].chartType == .line)
        #expect(decoded[1].chartType == .column)
        #expect(decoded[4].id == "sp-5")

        // Lọc NaN/Inf an toàn
        let clean = SparklineSpec.sanitizedSeries([10, .nan, 20, .infinity, nil, -5])
        #expect(clean == [10, nil, 20, nil, nil, -5])
    }

    // MARK: L5-02 — VisualCalculationEvaluator (đủ 11 hàm cửa sổ & phân cấp)

    @Test func visualCalcEvaluatesAllElevenWindowAndHierarchyFunctions() throws {
        // Bảng phẳng có BLANK ở hàng index 2
        let flat = VisualCalculationMatrix(
            columns: ["Sales"],
            rows: [[10], [20], [nil], [40], [50]]
        )

        // 1. RUNNINGSUM (bỏ qua BLANK, cộng dồn)
        let running = try VisualCalculationEvaluator.evaluate(VisualCalculationSpec(name: "RS", expression: "RUNNINGSUM([Sales])"), on: flat)
        #expect(running == [10, 30, 30, 70, 120])

        // 2. MOVINGAVERAGE (window = 3, bỏ qua BLANK)
        let ma = try VisualCalculationEvaluator.evaluate(VisualCalculationSpec(name: "MA", expression: "MOVINGAVERAGE([Sales], 3)"), on: flat)
        #expect(ma[0] == 10)
        #expect(ma[1] == 15)
        #expect(ma[2] == 15) // (10 + 20) / 2
        #expect(ma[3] == 30) // (20 + 40) / 2
        #expect(ma[4] == 45) // (40 + 50) / 2

        // 3. PREVIOUS
        let prev = try VisualCalculationEvaluator.evaluate(VisualCalculationSpec(name: "Prev", expression: "PREVIOUS([Sales])"), on: flat)
        #expect(prev == [nil, 10, 20, nil, 40])

        // 4. NEXT
        let next = try VisualCalculationEvaluator.evaluate(VisualCalculationSpec(name: "Next", expression: "NEXT([Sales])"), on: flat)
        #expect(next == [20, nil, 40, 50, nil])

        // 5. FIRST & 6. LAST
        let first = try VisualCalculationEvaluator.evaluate(VisualCalculationSpec(name: "First", expression: "FIRST([Sales])"), on: flat)
        #expect(first == [10, 10, 10, 10, 10])
        let last = try VisualCalculationEvaluator.evaluate(VisualCalculationSpec(name: "Last", expression: "LAST([Sales])"), on: flat)
        #expect(last == [50, 50, 50, 50, 50])

        // 7. INDEX (1-based dương & âm)
        let idx2 = try VisualCalculationEvaluator.evaluate(VisualCalculationSpec(name: "Idx", expression: "INDEX([Sales], 2)"), on: flat)
        #expect(idx2 == [20, 20, 20, 20, 20])
        let idxNeg = try VisualCalculationEvaluator.evaluate(VisualCalculationSpec(name: "IdxNeg", expression: "INDEX([Sales], -1)"), on: flat)
        #expect(idxNeg == [50, 50, 50, 50, 50])

        // 8. RANGE (steps = 1 => tổng [row-1 ... row])
        let range = try VisualCalculationEvaluator.evaluate(VisualCalculationSpec(name: "Range", expression: "RANGE([Sales], 1)"), on: flat)
        #expect(range == [10, 30, 20, 40, 90])

        // 9. COLLAPSE, 10. EXPAND, 11. ISATLEVEL trên ma trận phân cấp (Year -> Month)
        // Row 0: Year 2024 (level 0, parent nil) = 300
        // Row 1: Jan (level 1, parent 0) = 100
        // Row 2: Feb (level 1, parent 0) = 200
        // Row 3: Year 2025 (level 0, parent nil) = 500
        // Row 4: Jan (level 1, parent 3) = 500
        let hierarchical = VisualCalculationMatrix(
            columns: ["Sales"],
            rows: [[300], [100], [200], [500], [500]],
            levelNames: ["Year", "Month"],
            rowLevels: [0, 1, 1, 0, 1],
            parentIndices: [nil, 0, 0, nil, 3]
        )

        let collapsed = try VisualCalculationEvaluator.evaluate(VisualCalculationSpec(name: "Col", expression: "COLLAPSE([Sales], ROWS)"), on: hierarchical)
        #expect(collapsed == [800, 300, 300, 800, 500])

        let expanded = try VisualCalculationEvaluator.evaluate(VisualCalculationSpec(name: "Exp", expression: "EXPAND([Sales], ROWS)"), on: hierarchical)
        #expect(expanded == [300, 100, 200, 500, 500])

        let atMonth = try VisualCalculationEvaluator.evaluate(VisualCalculationSpec(name: "IsM", expression: "ISATLEVEL([Month])"), on: hierarchical)
        #expect(atMonth == [0, 1, 1, 0, 1])

        // Biểu thức kết hợp % tỷ trọng so với cha
        let share = try VisualCalculationEvaluator.evaluate(VisualCalculationSpec(name: "Pct", expression: "DIVIDE([Sales], COLLAPSE([Sales], ROWS))"), on: hierarchical)
        #expect(abs((share[1] ?? 0) - (100.0 / 300.0)) < 1e-9)
        #expect(abs((share[2] ?? 0) - (200.0 / 300.0)) < 1e-9)
    }
}
