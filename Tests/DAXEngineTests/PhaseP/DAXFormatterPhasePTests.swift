import Testing
@testable import DAXEngine

@Suite("Phase P Hướng B — DAX Auto-Formatter Idempotence & Comment Preservation (P2-03)")
struct DAXFormatterPhasePTests {
    @Test func formatsComplexDAXIdempotentlyWhilePreservingCommentsAndLiterals() throws {
        let raw = """
        // Doanh thu năm nay
        DEFINE MEASURE 'Sales'[Net Sales] = VAR gross = SUM('Sales'[Amount]) VAR disc = SUM('Sales'[Discount]) RETURN CALCULATE(gross - disc, 'Sales'[Region] = "Hà Nội")
        EVALUATE SUMMARIZECOLUMNS('Sales'[Region], "Net", [Net Sales])
        """
        let once = DAXEngine.format(raw)
        let twice = DAXEngine.format(once)

        #expect(once == twice)
        #expect(once.contains("// Doanh thu năm nay"))
        #expect(once.contains(#""Hà Nội""#))
        #expect(once.contains("VAR"))
        #expect(once.contains("RETURN"))
        #expect(once.contains("EVALUATE"))
    }
}
