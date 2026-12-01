// Phase P Hướng D (P4-02): Tổng hợp cột song song đa nhân (Apple Silicon) cho bảng quy mô lớn (>= 250.000 dòng).
// Thuần Swift + GCD `concurrentPerform`, không khóa contention, thứ tự cộng tất định (chunk order).
import Dispatch
import Foundation

public struct ParallelDoubleStats: Equatable, Sendable {
    public let count: Int
    public let sum: Double
    public let min: Double?
    public let max: Double?

    public var average: Double? { count > 0 ? sum / Double(count) : nil }
}

public enum ColumnParallelAgg {
    /// Ngưỡng kích hoạt đa luồng; nhỏ hơn ngưỡng này chạy vòng lặp đơn luồng tránh chi phí điều phối.
    public static let parallelThreshold = 250_000

    /// Tính đồng thời `count`, `sum`, `min`, `max` cho mảng `Double` (bỏ qua `NaN`) trên nhiều nhân Apple Silicon.
    public static func stats(of values: [Double]) -> ParallelDoubleStats {
        let n = values.count
        guard n > 0 else { return ParallelDoubleStats(count: 0, sum: 0, min: nil, max: nil) }
        if n < parallelThreshold {
            return singleChunkStats(values, range: 0..<n)
        }
        let cores = max(2, Swift.min(ProcessInfo.processInfo.activeProcessorCount, 8))
        let chunkSize = (n + cores - 1) / cores
        let chunkCount = (n + chunkSize - 1) / chunkSize

        let partials = UnsafeMutablePointer<ParallelDoubleStats>.allocate(capacity: chunkCount)
        partials.initialize(repeating: ParallelDoubleStats(count: 0, sum: 0, min: nil, max: nil), count: chunkCount)
        defer {
            partials.deinitialize(count: chunkCount)
            partials.deallocate()
        }

        values.withUnsafeBufferPointer { buf in
            nonisolated(unsafe) let base = buf.baseAddress!
            nonisolated(unsafe) let out = partials
            DispatchQueue.concurrentPerform(iterations: chunkCount) { idx in
                let lo = idx * chunkSize
                let hi = Swift.min(lo + chunkSize, n)
                var cnt = 0
                var sum = 0.0
                var loVal = Double.infinity
                var hiVal = -Double.infinity
                var i = lo
                while i < hi {
                    let v = base[i]
                    if !v.isNaN {
                        cnt += 1
                        sum += v
                        if v < loVal { loVal = v }
                        if v > hiVal { hiVal = v }
                    }
                    i += 1
                }
                out[idx] = ParallelDoubleStats(
                    count: cnt,
                    sum: sum,
                    min: cnt > 0 ? loVal : nil,
                    max: cnt > 0 ? hiVal : nil
                )
            }
        }

        var totalCount = 0
        var totalSum = 0.0
        var minVal: Double? = nil
        var maxVal: Double? = nil
        for c in 0..<chunkCount {
            let p = partials[c]
            totalCount += p.count
            totalSum += p.sum
            if let pm = p.min { minVal = minVal.map { Swift.min($0, pm) } ?? pm }
            if let px = p.max { maxVal = maxVal.map { Swift.max($0, px) } ?? px }
        }
        return ParallelDoubleStats(count: totalCount, sum: totalSum, min: minVal, max: maxVal)
    }

    /// Tính tổng `Int64` song song trên nhiều nhân cho mảng lớn (tất định theo thứ tự chunk).
    public static func sumIntegers(_ values: [Int64]) -> Int64 {
        let n = values.count
        guard n > 0 else { return 0 }
        if n < parallelThreshold {
            var acc: Int64 = 0
            for v in values { acc &+= v }
            return acc
        }
        let cores = max(2, Swift.min(ProcessInfo.processInfo.activeProcessorCount, 8))
        let chunkSize = (n + cores - 1) / cores
        let chunkCount = (n + chunkSize - 1) / chunkSize

        let partials = UnsafeMutablePointer<Int64>.allocate(capacity: chunkCount)
        partials.initialize(repeating: 0, count: chunkCount)
        defer {
            partials.deinitialize(count: chunkCount)
            partials.deallocate()
        }

        values.withUnsafeBufferPointer { buf in
            nonisolated(unsafe) let base = buf.baseAddress!
            nonisolated(unsafe) let out = partials
            DispatchQueue.concurrentPerform(iterations: chunkCount) { idx in
                let lo = idx * chunkSize
                let hi = Swift.min(lo + chunkSize, n)
                var acc: Int64 = 0
                var i = lo
                while i < hi {
                    acc &+= base[i]
                    i += 1
                }
                out[idx] = acc
            }
        }

        var total: Int64 = 0
        for c in 0..<chunkCount { total &+= partials[c] }
        return total
    }

    private static func singleChunkStats(_ values: [Double], range: Range<Int>) -> ParallelDoubleStats {
        var cnt = 0
        var sum = 0.0
        var loVal = Double.infinity
        var hiVal = -Double.infinity
        for i in range {
            let v = values[i]
            if !v.isNaN {
                cnt += 1
                sum += v
                if v < loVal { loVal = v }
                if v > hiVal { hiVal = v }
            }
        }
        return ParallelDoubleStats(count: cnt, sum: sum, min: cnt > 0 ? loVal : nil, max: cnt > 0 ? hiVal : nil)
    }
}
