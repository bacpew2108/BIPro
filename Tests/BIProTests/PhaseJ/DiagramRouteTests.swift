import CoreGraphics
import Testing
@testable import BIPro

/// Phase J (T029, FR-014): đường nối sơ đồ Model gấp khúc vuông góc như dbdiagram.io (`docs/phase-j-evidence/dbdiagram/`),
/// ra từ cạnh thẻ đúng dòng cột, vào cạnh thẻ đích đúng dòng cột.
@Suite("PhaseJ — Lộ trình đường nối sơ đồ")
struct DiagramRouteTests {
    let a = CGRect(x: 0, y: 0, width: 200, height: 160)

    private func orthogonal(_ points: [CGPoint]) -> Bool {
        zip(points, points.dropFirst()).allSatisfy { abs($0.x - $1.x) < 0.5 || abs($0.y - $1.y) < 0.5 }
    }

    @Test("Thẻ đích bên phải: ra cạnh phải, vào cạnh trái, mọi đoạn ngang hoặc dọc")
    func targetOnRight() throws {
        let b = CGRect(x: 400, y: 200, width: 200, height: 160)
        let points = DiagramRoute.points(a: a, ay: 50, b: b, by: 260)
        #expect(points.first == CGPoint(x: 200, y: 50) && points.last == CGPoint(x: 400, y: 260))
        #expect(orthogonal(points) && points.count == 4)
        let trunk = points[1].x
        #expect(trunk >= 200 + DiagramRoute.exit && trunk <= 400 - DiagramRoute.exit)
        #expect(DiagramRoute.sides(a: a, b: b) == (1, -1))
    }

    @Test("Thẻ đích bên trái: đối xứng")
    func targetOnLeft() {
        let b = CGRect(x: -400, y: 200, width: 200, height: 160)
        let points = DiagramRoute.points(a: a, ay: 50, b: b, by: 260)
        #expect(points.first == CGPoint(x: 0, y: 50) && points.last == CGPoint(x: -200, y: 260))
        #expect(orthogonal(points))
        #expect(DiagramRoute.sides(a: a, b: b) == (-1, 1))
    }

    @Test("Hai thẻ chồng theo chiều ngang (hoặc sát nhau): vòng ra cùng phía phải")
    func overlapping() {
        for b in [CGRect(x: 60, y: 300, width: 200, height: 160), CGRect(x: 220, y: 300, width: 200, height: 160)] {
            let points = DiagramRoute.points(a: a, ay: 50, b: b, by: 360)
            #expect(points.first == CGPoint(x: 200, y: 50) && points.last == CGPoint(x: b.maxX, y: 360))
            #expect(orthogonal(points))
            #expect(points[1].x >= max(a.maxX, b.maxX) + DiagramRoute.exit - 0.5)
            #expect(DiagramRoute.sides(a: a, b: b) == (1, 1))
        }
    }

    @Test("Cùng dòng: đường thẳng, không có đoạn dài bằng 0")
    func straight() {
        let b = CGRect(x: 400, y: 0, width: 200, height: 160)
        let points = DiagramRoute.points(a: a, ay: 50, b: b, by: 50)
        #expect(points == [CGPoint(x: 200, y: 50), CGPoint(x: 400, y: 50)])
    }

    @Test("Các đường chung một cột nguồn dùng chung trục dọc")
    func sharedTrunk() {
        let near = CGRect(x: 300, y: 0, width: 200, height: 160), far = CGRect(x: 600, y: 300, width: 200, height: 160)
        let trunk = DiagramRoute.sharedTrunk(source: a, target: near, targets: [near, far])
        let one = DiagramRoute.points(a: a, ay: 50, b: near, by: 120, trunkX: trunk)
        let two = DiagramRoute.points(a: a, ay: 50, b: far, by: 360, trunkX: trunk)
        #expect(one[1].x == two[1].x)
        #expect(one[1].x >= a.maxX + DiagramRoute.exit - 0.5 && one[1].x <= near.minX - DiagramRoute.exit + 0.5)
    }

    @Test("Đích ở hai phía: mỗi phía có trục chung riêng, nằm giữa cạnh nguồn và đích gần nhất phía đó")
    func trunkPerSide() {
        let right = CGRect(x: 600, y: 0, width: 200, height: 160), left = CGRect(x: -500, y: 0, width: 200, height: 160)
        #expect(DiagramRoute.sharedTrunk(source: a, target: right, targets: [left, right]) == 400)
        #expect(DiagramRoute.sharedTrunk(source: a, target: left, targets: [left, right]) == -150)
        let points = DiagramRoute.points(a: a, ay: 50, b: left, by: 120,
                                         trunkX: DiagramRoute.sharedTrunk(source: a, target: left, targets: [left, right]))
        #expect(points[1].x == -150)
        let below = CGRect(x: 60, y: 300, width: 200, height: 160)
        #expect(DiagramRoute.sharedTrunk(source: a, target: below, targets: [below, right]) == nil)
    }

    @Test("Cuộn trong thẻ: đường bám theo dòng; dòng khuất dừng ở mép vùng cuộn")
    func rowFollowsCardScroll() {
        // Đầu thẻ 32, đệm 4, dòng 28: tâm dòng 7 cách mép trên 246; thẻ 11 dòng cao 348.
        #expect(DiagramMetrics.rowOffset(7, cardHeight: 348, scroll: 0) == 246)
        #expect(DiagramMetrics.rowOffset(7, cardHeight: 348, scroll: 140) == 106)
        #expect(DiagramMetrics.rowOffset(0, cardHeight: 348, scroll: 140) == 40)    // khuất phía trên: ngay dưới đầu thẻ
        #expect(DiagramMetrics.rowOffset(20, cardHeight: 348, scroll: 0) == 340)    // khuất phía dưới: sát đáy thẻ
        #expect(DiagramMetrics.rowOffset(3, cardHeight: 36, scroll: 0) == 40)       // thẻ thấp hơn vùng dòng: không âm, không lộn
    }

    @Test("Khoảng cách từ điểm tới đường gấp khúc (để rê chuột trúng đường)")
    func distance() {
        let points = [CGPoint(x: 0, y: 0), CGPoint(x: 100, y: 0), CGPoint(x: 100, y: 100)]
        #expect(DiagramRoute.distance(CGPoint(x: 50, y: 4), to: points) == 4)
        #expect(DiagramRoute.distance(CGPoint(x: 103, y: 50), to: points) == 3)
        #expect(DiagramRoute.distance(CGPoint(x: 0, y: 100), to: points) == 100)
        #expect(DiagramRoute.midpoint(points) == CGPoint(x: 100, y: 0))
    }
}
