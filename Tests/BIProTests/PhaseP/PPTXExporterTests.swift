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

    /// PresentationML (ECMA-376 Part 1 §13.3.5): mỗi `notesSlide` bắt buộc có quan hệ tới một `notesMaster`,
    /// và `presentation.xml` khai báo master đó trong `notesMasterIdLst`. Thiếu thì PowerPoint đòi Repair.
    @Test func notesSlidesAreBackedByADeclaredNotesMaster() throws {
        let zip = try ZipArchive(data: try PPTXExporter.export(slides: Self.twoSlides))
        let notesRels = try Self.xml(zip, "ppt/notesSlides/_rels/notesSlide1.xml.rels")
        let masterTarget = try #require(
            try notesRels.nodes(forXPath: "//*[local-name()='Relationship'][contains(@Type,'/notesMaster')]/@Target").first?.stringValue
        )
        #expect(zip.entry(Self.resolve(masterTarget, from: "ppt/notesSlides/")) != nil)

        let presentation = try Self.xml(zip, "ppt/presentation.xml")
        let masterRId = try #require(
            try presentation.nodes(forXPath: "//*[local-name()='notesMasterId']/@*[local-name()='id']").first?.stringValue
        )
        let presRels = try Self.xml(zip, "ppt/_rels/presentation.xml.rels")
        let presTarget = try presRels.nodes(forXPath: "//*[local-name()='Relationship'][@Id='\(masterRId)']/@Target").first?.stringValue
        #expect(presTarget.map { Self.resolve($0, from: "ppt/") } == Self.resolve(masterTarget, from: "ppt/notesSlides/"))
    }

    /// DrawingML (ECMA-376 Part 1 §20.1.4.1.x, `CT_FillStyleList`… `minOccurs="3"`): mỗi danh sách kiểu của
    /// `fmtScheme` phải có ít nhất 3 mục, ở mọi theme trong gói.
    @Test func everyThemeFormatSchemeListHasAtLeastThreeStyles() throws {
        let zip = try ZipArchive(data: try PPTXExporter.export(slides: Self.twoSlides))
        let themes = zip.entries.map(\.path).filter { $0.hasPrefix("ppt/theme/") && $0.hasSuffix(".xml") }
        #expect(!themes.isEmpty)
        for path in themes {
            let doc = try Self.xml(zip, path)
            for list in ["fillStyleLst", "lnStyleLst", "effectStyleLst", "bgFillStyleLst"] {
                let count = try doc.nodes(forXPath: "//*[local-name()='\(list)']/*").count
                #expect(count >= 3, "\(path) \(list) có \(count) mục")
            }
        }
    }

    private static let twoSlides = [
        PPTXSlideSpec(title: "A", notes: "ghi chú", pngData: Data([0x89, 0x50, 0x4E, 0x47])),
        PPTXSlideSpec(title: "B", pngData: Data([0x89, 0x50, 0x4E, 0x47])),
    ]

    private static func xml(_ zip: ZipArchive, _ path: String) throws -> XMLDocument {
        try XMLDocument(data: try zip.read(try #require(zip.entry(path))))
    }

    /// Đổi đích tương đối của quan hệ (`../x/y.xml`) thành đường dẫn trong gói, tính từ thư mục `base`.
    private static func resolve(_ target: String, from base: String) -> String {
        var parts = base.split(separator: "/").map(String.init)
        for seg in target.split(separator: "/").map(String.init) {
            if seg == ".." { _ = parts.popLast() } else if seg != "." { parts.append(seg) }
        }
        return parts.joined(separator: "/")
    }

    @Test func rejectsEmptySlideList() {
        #expect(throws: ExportError.noVisiblePages) {
            _ = try PPTXExporter.export(slides: [])
        }
    }
}
