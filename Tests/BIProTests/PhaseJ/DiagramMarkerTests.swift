@testable import PBIXKit
import Testing
@testable import BIPro

/// Phase J (T030, FR-013, FR-014): ký hiệu đầu đường nối kiểu dbdiagram (chân chim), huy hiệu lọc hai chiều, nét đứt, kiểu dữ liệu.
@Suite("PhaseJ — Ký hiệu sơ đồ")
struct DiagramMarkerTests {
    private func relationship(_ cardinality: String, active: Bool = true, filtering: Int = 1) -> ModelMetadata.Relationship {
        ModelMetadata.Relationship(name: "r", fromTable: "F", fromColumn: "k", toTable: "D", toColumn: "k", isActive: active,
                                   cardinality: cardinality, crossFilteringBehavior: filtering)
    }

    @Test("Bản số sang ký hiệu hai đầu: nhiều = chân chim o<, một = vạch |", arguments: [
        ("M:1", DiagramEndMarker.many, DiagramEndMarker.one), ("1:M", .one, .many), ("1:1", .one, .one), ("M:M", .many, .many),
    ])
    func markers(cardinality: String, from: DiagramEndMarker, to: DiagramEndMarker) {
        let style = DiagramLineStyle(relationship(cardinality))
        #expect(style.from == from && style.to == to)
    }

    @Test("Lọc hai chiều có huy hiệu, quan hệ không hoạt động là nét đứt, nhãn rê chuột 1 và 0..*")
    func styleFlags() {
        #expect(!DiagramLineStyle(relationship("M:1")).bidirectional)
        #expect(DiagramLineStyle(relationship("M:1", filtering: 2)).bidirectional)
        #expect(DiagramLineStyle(relationship("M:1", active: false)).dashed)
        #expect(!DiagramLineStyle(relationship("M:1")).dashed)
        #expect(DiagramEndMarker.one.label == "1" && DiagramEndMarker.many.label == "0..*")
    }

    @Test("Kiểu dữ liệu ghi theo tên TMDL")
    func typeNames() {
        #expect(ModelMetadata.DataType.int64.tmdlName == "int64")
        #expect(ModelMetadata.DataType.dateTime.tmdlName == "dateTime")
        #expect(ModelMetadata.DataType.string.tmdlName == "string")
    }

    @Test("Thẻ cao đủ đầu 32 pt và các dòng 28 pt, tối đa 11 dòng")
    func cardMetrics() {
        #expect(DiagramMetrics.rowCenter(2) == 106)   // 32 + 4 + 2·28 + 14
        #expect(DiagramMetrics.cardHeight(rows: 3) == 124)   // 32 + 8 + 3·28
        #expect(DiagramMetrics.cardHeight(rows: 40) == DiagramMetrics.cardHeight(rows: 11))
    }
}
