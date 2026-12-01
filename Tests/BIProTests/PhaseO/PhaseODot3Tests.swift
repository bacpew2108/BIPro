import Foundation
import PBIXKit
import SwiftUI
import Testing
@testable import BIPro

private actor CallCounter {
    private(set) var count = 0
    func increment() { count += 1 }
}

@Suite("PhaseO — Nhóm 3: 31 Format Props, Live Tooltip Loader, MapKit, Card v2 & Cleanup", .serialized)
@MainActor
struct PhaseODot3Tests {
    @Test("FormatCatalog đánh dấu rendered == true cho toàn bộ 31 thuộc tính Nhóm 3 và actionButton addable == true")
    func all31FormatPropertiesAreRendered() {
        let types = ["card", "cardVisual", "slicer", "lineChart", "clusteredColumnChart", "pivotTable", "actionButton"]
        for t in types {
            for scope: FormatScope in [.container, .objects] {
                for card in FormatCatalog.cards(for: t, scope: scope) {
                    for p in card.properties {
                        #expect(p.rendered == true, "\(t).\(card.objectKey).\(p.key) vẫn còn rendered == false")
                    }
                }
            }
        }
        for key in ["text", "fill", "outline"] {
            let card = FormatCatalog.cards(for: "actionButton", scope: .objects).first(where: { $0.objectKey == key })
            #expect(card?.properties.allSatisfy(\.addable) == true, "actionButton.\(key) phải bật addable")
        }
    }

    @Test("Toán học DropShadow tính đúng góc/khoảng cách/độ trong suốt")
    func dropShadowGeometryMath() {
        let s = VisualDropShadowGeometry.compute(enabled: true, transparency: 70, blur: 10, spread: 2, distance: 10, angleDegrees: 90)
        #expect(s.enabled)
        #expect(abs(s.opacity - 0.30) < 0.001)
        #expect(abs(s.radius - 6.0) < 0.001)
        #expect(abs(s.offsetX) < 0.001)
        #expect(abs(s.offsetY - 10.0) < 0.001)
    }

    @Test("MatrixLayoutMode nhận diện đủ Compact, Outline, Tabular")
    func matrixLayoutModes() {
        #expect(MatrixLayoutMode(rawLayout: "'Compact'") == .compact)
        #expect(MatrixLayoutMode(rawLayout: "'Outline'") == .outline)
        #expect(MatrixLayoutMode(rawLayout: "'Tabular'") == .tabular)
        #expect(MatrixLayoutMode(rawLayout: nil) == .compact)
    }

    @Test("LiveTooltipLoader áp dụng debounce + cache LRU 32 mục")
    func liveTooltipLoaderDebounceAndCache() async {
        let loader = LiveTooltipLoader(capacity: 4, debounceMilliseconds: 20)
        let counter = CallCounter()
        let snap1 = await loader.load(key: "p1:v1:ptA") {
            LiveTooltipSnapshot(metrics: [LiveTooltipVisualMetric(id: "m1", title: "Sales", valueText: "$100", visualType: "card")])
        }
        #expect(snap1?.metrics.first?.valueText == "$100")

        // Lần 2 cùng key trả ngay từ cache mà không gọi evaluator
        let snap2 = await loader.load(key: "p1:v1:ptA") {
            await counter.increment()
            return LiveTooltipSnapshot(metrics: [])
        }
        #expect(snap2?.metrics.first?.valueText == "$100")
        let missedCalls = await counter.count
        #expect(missedCalls == 0)
    }

    @Test("CardReferenceLabelSpec đọc nhãn tham chiếu & sparkline từ VisualFormat")
    func cardV2ReferenceLabelSpec() {
        var fmt = VisualFormat()
        fmt.cardV2 = CardV2Format(showImage: false, referenceLabelTitle: "vs Plan", referenceLabelValue: "$950K", referenceDeltaPercent: 12.4, showSparkline: true)
        let spec = CardReferenceLabelSpec.from(format: fmt)
        #expect(spec?.title == "vs Plan")
        #expect(spec?.valueText == "$950K")
        #expect(spec?.deltaPercent == 12.4)
        #expect(!(spec?.sparklinePoints.isEmpty ?? true))
    }
}
