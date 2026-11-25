import XCTest

/// Đếm nhanh các phần tử có mã (một truy vấn có điều kiện, không duyệt từng phần tử).
extension BIProTestCase {
    func canvasVisualCount() -> Int {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.canvas.visual.'")).count
    }

    func pageTabs() -> [XCUIElement] {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.pages.tab.'")).allElementsBoundByIndex
    }

    func pageTabCount() -> Int {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.pages.tab.'")).count
    }
}
