// Bảng làm bộ lọc khi bảng có cột dense (NB-012): `FILTER(KEEPFILTERS(Bảng), điều kiện)` trong CALCULATE và
// SUMMARIZECOLUMNS lọc theo bộ giá trị mọi cột của bảng. View as (RLS) của BI Pro sinh đúng dạng này.
// Dim_Date của MiniBank có full_date dense và date_key không đánh dấu khoá.
import Testing
import ColumnStore
import DAXTestSupport
@testable import DAXEngine

@Suite struct FFTableFilterDenseTests {
    @Test func filterCaBangCoCotDenseTrongCalculate() throws {
        let env = FFEnv()
        let theoCot = try env.value("CALCULATE ( COUNTROWS ( Dim_Date ), Dim_Date[year] = 2024 )")
        #expect(theoCot != .blank)
        #expect(try env.value("CALCULATE ( COUNTROWS ( Dim_Date ), FILTER ( KEEPFILTERS ( Dim_Date ), Dim_Date[year] = 2024 ) )") == theoCot)
        // Bộ lọc đi qua quan hệ tới bảng sự kiện.
        #expect(try env.value("CALCULATE ( [Trans Amount], FILTER ( KEEPFILTERS ( Dim_Date ), Dim_Date[year] = 2024 ) )")
                == env.value("CALCULATE ( [Trans Amount], Dim_Date[year] = 2024 )"))
    }
}
