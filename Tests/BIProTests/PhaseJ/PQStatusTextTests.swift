import Foundation
import Testing
@testable import BIPro

/// Phase J (T022, FR-007): thanh trạng thái Power Query hai đầu như Power BI ("14 COLUMNS, 999+ ROWS" … "PREVIEW DOWNLOADED AT 3:43 PM").
@Suite("PhaseJ — Chữ thanh trạng thái Power Query")
struct PQStatusTextTests {
    @Test("Đầu trái: số cột và dòng viết hoa, từ 1000 dòng thì 999+")
    func left() {
        #expect(QueryEditorFormat.statusLeft(columns: 14, rows: 1000, language: .en) == "14 COLUMNS, 999+ ROWS")
        #expect(QueryEditorFormat.statusLeft(columns: 3, rows: 7, language: .en) == "3 COLUMNS, 7 ROWS")
        #expect(QueryEditorFormat.statusLeft(columns: 3, rows: 7, language: .vi) == "3 CỘT, 7 DÒNG")
    }

    @Test("Đầu phải: giờ tải bản xem trước")
    func right() throws {
        var parts = DateComponents(); parts.year = 2026; parts.month = 11; parts.day = 26; parts.hour = 15; parts.minute = 43
        let date = try #require(Calendar.current.date(from: parts))
        #expect(QueryEditorFormat.previewStamp(date, language: .en) == "PREVIEW DOWNLOADED AT 3:43 PM")
        #expect(QueryEditorFormat.previewStamp(date, language: .vi) == "BẢN XEM TRƯỚC TẢI LÚC 15:43")
    }

    @Test("Biểu tượng kiểu ở tiêu đề cột như Power BI")
    func typeGlyphs() {
        #expect(QueryEditorFormat.typeGlyph(.integer) == .text("1²₃"))
        #expect(QueryEditorFormat.typeGlyph(.double) == .text("1.2"))
        #expect(QueryEditorFormat.typeGlyph(.currency) == .text("$"))
        #expect(QueryEditorFormat.typeGlyph(.string) == .text("Aᴮc"))
        #expect(QueryEditorFormat.typeGlyph(.dateTime) == .symbol("calendar"))
        #expect(QueryEditorFormat.typeGlyph(.boolean) == .text("T/F"))
    }
}
