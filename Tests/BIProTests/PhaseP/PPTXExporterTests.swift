import Foundation
import PBIXKit
import Testing
@testable import BIPro

@Suite("Phase P Hướng C — Pure-Swift PowerPoint .pptx OOXML Exporter (P3-02)")
struct PPTXExporterTests {
    @Test func exportsMultiSlideWidescreenPPTXWithValidOOXMLStructure() throws {
        // Minimal valid 1x1 PNG header bytes
        let fakePNG = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D])
        let slides = [
            PPTXSlideSpec(title: "Tổng quan <Q1 & Q2>", notes: "Nguồn: BI Pro 0.5 Beta", pngData: fakePNG),
            PPTXSlideSpec(title: "Chi tiết sản phẩm", notes: "", pngData: fakePNG),
        ]

        let pptxBytes = try PPTXExporter.export(slides: slides, presentationTitle: "Báo cáo Bán hàng")
        let zip = try ZipArchive(data: pptxBytes)

        #expect(zip.entry("[Content_Types].xml") != nil)
        #expect(zip.entry("_rels/.rels") != nil)
        #expect(zip.entry("ppt/presentation.xml") != nil)
        #expect(zip.entry("ppt/slides/slide1.xml") != nil)
        #expect(zip.entry("ppt/slides/slide2.xml") != nil)
        #expect(zip.entry("ppt/notesSlides/notesSlide1.xml") != nil)
        #expect(zip.entry("ppt/media/image1.png") != nil)
        #expect(zip.entry("ppt/media/image2.png") != nil)

        let slide1XML = String(decoding: try zip.read(try #require(zip.entry("ppt/slides/slide1.xml"))), as: UTF8.self)
        #expect(slide1XML.contains("Tổng quan &lt;Q1 &amp; Q2&gt;"))
        #expect(slide1XML.contains("cx=\"\(PPTXExporter.slideWidthEMU)\""))
        #expect(try zip.read(try #require(zip.entry("ppt/media/image1.png"))) == fakePNG)
    }

    @Test func rejectsEmptySlideList() {
        #expect(throws: ExportError.noVisiblePages) {
            _ = try PPTXExporter.export(slides: [])
        }
    }
}
