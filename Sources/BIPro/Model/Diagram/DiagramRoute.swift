import CoreGraphics

/// Lộ trình đường nối của sơ đồ Model (Phase J, US5), kiểu dbdiagram.io: gấp khúc vuông góc, ra khỏi cạnh thẻ đúng dòng cột,
/// đi theo một trục dọc, vào cạnh thẻ đích đúng dòng cột. Hàm thuần để test được.
enum DiagramRoute {
    /// Đoạn ngang tối thiểu rời thẻ trước khi rẽ.
    static let exit: CGFloat = 24

    /// Phía ra của hai thẻ: `1` = cạnh phải, `-1` = cạnh trái. Hai thẻ chồng theo chiều ngang (hoặc quá sát) thì cùng ra phải.
    static func sides(a: CGRect, b: CGRect) -> (CGFloat, CGFloat) {
        if b.minX - a.maxX >= 2 * exit { return (1, -1) }
        if a.minX - b.maxX >= 2 * exit { return (-1, 1) }
        return (1, 1)
    }

    /// Các điểm gấp khúc từ dòng `ay` của thẻ `a` tới dòng `by` của thẻ `b`. `trunkX`: trục dọc dùng chung của các đường cùng cột nguồn.
    static func points(a: CGRect, ay: CGFloat, b: CGRect, by: CGFloat, trunkX: CGFloat? = nil) -> [CGPoint] {
        let (sa, sb) = sides(a: a, b: b)
        let start = CGPoint(x: sa > 0 ? a.maxX : a.minX, y: ay)
        let end = CGPoint(x: sb > 0 ? b.maxX : b.minX, y: by)
        if sa == sb {
            let trunk = max(a.maxX, b.maxX) + exit
            return [start, CGPoint(x: trunk, y: ay), CGPoint(x: trunk, y: by), end]
        }
        if abs(ay - by) < 0.5 { return [start, end] }
        let low = min(start.x, end.x) + exit, high = max(start.x, end.x) - exit
        let trunk = min(max(trunkX ?? (start.x + end.x) / 2, low), high)
        return [start, CGPoint(x: trunk, y: ay), CGPoint(x: trunk, y: by), end]
    }

    /// Trục dọc chung cho các đích nằm cùng phía với `target` so với thẻ nguồn: giữa cạnh nguồn và cạnh đích gần nhất phía đó.
    /// Đích chồng ngang với nguồn (đường vòng) không dùng trục chung.
    static func sharedTrunk(source: CGRect, target: CGRect, targets: [CGRect]) -> CGFloat? {
        let side = sides(a: source, b: target)
        guard side.0 != side.1 else { return nil }
        let same = targets.filter { sides(a: source, b: $0) == side }
        if side.0 > 0 { return same.map(\.minX).min().map { (source.maxX + $0) / 2 } }
        return same.map(\.maxX).max().map { (source.minX + $0) / 2 }
    }

    /// Khoảng cách từ `point` tới đường gấp khúc.
    static func distance(_ point: CGPoint, to points: [CGPoint]) -> CGFloat {
        zip(points, points.dropFirst()).map { a, b in
            let dx = b.x - a.x, dy = b.y - a.y
            let length = dx * dx + dy * dy
            let t = length > 0 ? min(1, max(0, ((point.x - a.x) * dx + (point.y - a.y) * dy) / length)) : 0
            return hypot(point.x - a.x - t * dx, point.y - a.y - t * dy)
        }.min() ?? .infinity
    }

    /// Điểm giữa theo chiều dài đường (đặt huy hiệu và phần tử trợ năng).
    static func midpoint(_ points: [CGPoint]) -> CGPoint {
        let segments = Array(zip(points, points.dropFirst()))
        var remaining = segments.reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) } / 2
        for (a, b) in segments {
            let length = hypot(b.x - a.x, b.y - a.y)
            if length >= remaining, length > 0 {
                let t = remaining / length
                return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
            }
            remaining -= length
        }
        return points.first ?? .zero
    }
}
