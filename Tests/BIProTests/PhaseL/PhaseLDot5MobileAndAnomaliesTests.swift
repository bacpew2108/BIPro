import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// Phase L Đợt 5 (T042): Mobile Layout (`L5-06`) & Find Anomalies (`L5-07`).
@Suite("Phase L Đợt 5 — Mobile Layout & Find Anomalies")
struct PhaseLDot5MobileAndAnomaliesTests {

    // MARK: L5-06 — MobileLayoutState

    @Test @MainActor func mobileLayoutIsIndependentOfDesktopCoordinatesAndRoundTripsPBIR() throws {
        let blank = try NewDocument.blank()
        let workspace = try Workspace(data: blank)
        let state = DocumentState(workspace: workspace, fileName: "Mobile.pbix")
        state.editMode = true
        let pageID = try #require(state.pageID)
        let vID = try #require(state.insertVisual("card"))
        let visBefore = try #require(state.page?.visuals.first(where: { $0.id == vID }))
        let desktopPosBefore = (visBefore.x, visBefore.y, visBefore.width, visBefore.height)

        let mobile = MobileLayoutState(gridColumns: 12, placements: [
            MobileVisualPlacement(visualID: vID, row: 2, col: 0, rowSpan: 5, colSpan: 12, zOrder: 0),
        ])
        state.layout.setMobileLayout(mobile, on: pageID)

        // Toạ độ Desktop tuyệt đối không đổi
        let visAfter = try #require(state.page?.visuals.first(where: { $0.id == vID }))
        #expect((visAfter.x, visAfter.y, visAfter.width, visAfter.height) == desktopPosBefore)

        // Đọc lại từ page.annotations đang mở (chuẩn page_2.1.0)
        let liveMobile = PBIRPagePatch.readPageMobileState(from: try #require(state.page))
        #expect(liveMobile == mobile)

        // Round-trip lưu .pbix -> mở lại
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-mobile-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let src = dir.appendingPathComponent("src.pbix")
        let dst = dir.appendingPathComponent("dst.pbix")
        try blank.write(to: src)
        let changes = try state.layout.makeChanges(archive: workspace.pbix.archive)
        _ = try PBIXWriter.save(source: src, to: dst, changes: changes)

        let reopened = try Workspace(data: Data(contentsOf: dst))
        let reopenedPage = try #require(reopened.report.pages.first(where: { $0.id == pageID }))
        #expect(PBIRPagePatch.readPageMobileState(from: reopenedPage) == mobile)
        let reopenedVis = try #require(reopenedPage.visuals.first(where: { $0.id == vID }))
        #expect((reopenedVis.x, reopenedVis.y, reopenedVis.width, reopenedVis.height) == desktopPosBefore)
    }

    // MARK: L5-07 — AnomalyDetector

    @Test func anomalyDetectorHandlesSpikesSensitivityShortAndFlatSeries() throws {
        // 1. Chuỗi có điểm ngoại lai rõ ràng tại index 5 (500 so với ~100)
        let series = [100.0, 102.0, 98.0, 101.0, 99.0, 500.0, 103.0, 97.0, 100.0, 101.0]
        let detected = AnomalyDetector.detect(values: series, sensitivity: 70)
        #expect(detected.count == series.count)
        #expect(detected[5].isAnomaly == true)
        #expect(!detected[5].explanations.isEmpty)
        #expect(detected[0].isAnomaly == false)

        // 2. Độ nhạy cao hơn (95) tạo dải hẹp hơn độ nhạy thấp (20)
        let sensitive = AnomalyDetector.detect(values: series, sensitivity: 95)
        let tolerant = AnomalyDetector.detect(values: series, sensitivity: 20)
        #expect((sensitive[5].upperBound - sensitive[5].lowerBound) < (tolerant[5].upperBound - tolerant[5].lowerBound))

        // 3. Chuỗi ngắn (< 4 điểm) -> không đánh dấu ngoại lai, không NaN/Inf
        let short = AnomalyDetector.detect(values: [10, 500, 12], sensitivity: 90)
        #expect(short.allSatisfy { !$0.isAnomaly && $0.expected.isFinite && $0.lowerBound.isFinite && $0.upperBound.isFinite })

        // 4. Chuỗi phẳng (std == 0) -> không đánh dấu ngoại lai, không NaN/Inf
        let flat = AnomalyDetector.detect(values: [42, 42, 42, 42, 42, 42], sensitivity: 95)
        #expect(flat.allSatisfy { !$0.isAnomaly && $0.expected == 42 && $0.lowerBound == 42 && $0.upperBound == 42 })

        // 5. PBIR round-trip AnomalyDetectionConfig
        let cfg = AnomalyDetectionConfig(isEnabled: true, sensitivity: 85)
        let json = try #require(AnomalyDetectionConfig.encodePBIRArrayJSON(cfg))
        let decoded = AnomalyDetectionConfig.load(from: ObjectProperties(try JSONValue.parse(Data("{\"anomalies\":\(json)}".utf8))))
        #expect(decoded.isEnabled == true)
        #expect(decoded.sensitivity == 85)
    }
}
