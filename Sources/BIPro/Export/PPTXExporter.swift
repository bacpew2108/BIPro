// Phase P Hướng C (P3-02): Xuất bài thuyết trình PowerPoint (`.pptx`) OOXML widescreen 16:9 thuần Swift.
// Tái sử dụng `PBIXKit.ZipWriter` — mở trực tiếp trên Microsoft PowerPoint, Apple Keynote và Google Slides.
import Foundation
import PBIXKit

public struct PPTXSlideSpec: Equatable, Sendable {
    public var title: String
    public var notes: String
    public var pngData: Data

    public init(title: String, notes: String = "", pngData: Data) {
        self.title = title
        self.notes = notes
        self.pngData = pngData
    }
}

public enum PPTXExporter {
    /// Kích thước widescreen 16:9 chuẩn PowerPoint: 13.333" × 7.5" (12192000 × 6858000 EMU).
    public static let slideWidthEMU = 12_192_000
    public static let slideHeightEMU = 6_858_000

    public static func export(slides: [PPTXSlideSpec], presentationTitle: String = "BI Pro Report") throws -> Data {
        guard !slides.isEmpty else {
            throw ExportError.noVisiblePages
        }

        var members: [(path: String, source: ZipWriter.Source)] = []

        // 1. [Content_Types].xml
        var ctOverrides: [String] = [
            #"<Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>"#,
            #"<Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>"#,
            #"<Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>"#,
            #"<Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>"#,
            #"<Override PartName="/ppt/notesMasters/notesMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.notesMaster+xml"/>"#,
            #"<Override PartName="/ppt/theme/theme2.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>"#,
        ]
        for idx in 1...slides.count {
            ctOverrides.append(#"<Override PartName="/ppt/slides/slide\#(idx).xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>"#)
            ctOverrides.append(#"<Override PartName="/ppt/notesSlides/notesSlide\#(idx).xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.notesSlide+xml"/>"#)
        }
        let contentTypes = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
          <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
          <Default Extension="xml" ContentType="application/xml"/>
          <Default Extension="png" ContentType="image/png"/>
          \(ctOverrides.joined(separator: "\n  "))
        </Types>
        """
        members.append(("[Content_Types].xml", .bytes(Data(contentTypes.utf8), method: 8)))

        // 2. _rels/.rels
        let rootRels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/>
        </Relationships>
        """
        members.append(("_rels/.rels", .bytes(Data(rootRels.utf8), method: 8)))

        // 3. ppt/presentation.xml & ppt/_rels/presentation.xml.rels
        var sldIdEntries: [String] = []
        var presRelsEntries: [String] = [
            #"<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="slideMasters/slideMaster1.xml"/>"#,
        ]
        for idx in 1...slides.count {
            let rId = "rId\(idx + 1)"
            sldIdEntries.append(#"<p:sldId id="\#(255 + idx)" r:id="\#(rId)"/>"#)
            presRelsEntries.append(#"<Relationship Id="\#(rId)" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide\#(idx).xml"/>"#)
        }
        // Mỗi notesSlide bắt buộc dựa trên một notesMaster (ECMA-376 §13.3.5); thiếu thì PowerPoint đòi Repair.
        let notesMasterRId = "rId\(slides.count + 2)"
        presRelsEntries.append(#"<Relationship Id="\#(notesMasterRId)" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/notesMaster" Target="notesMasters/notesMaster1.xml"/>"#)
        let presentationXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:presentation xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
                        xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"
                        xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
          <p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>
          <p:notesMasterIdLst><p:notesMasterId r:id="\(notesMasterRId)"/></p:notesMasterIdLst>
          <p:sldIdLst>\(sldIdEntries.joined())</p:sldIdLst>
          <p:sldSz cx="\(slideWidthEMU)" cy="\(slideHeightEMU)"/>
          <p:notesSz cx="6858000" cy="9144000"/>
        </p:presentation>
        """
        let presRelsXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          \(presRelsEntries.joined(separator: "\n  "))
        </Relationships>
        """
        members.append(("ppt/presentation.xml", .bytes(Data(presentationXML.utf8), method: 8)))
        members.append(("ppt/_rels/presentation.xml.rels", .bytes(Data(presRelsXML.utf8), method: 8)))

        // 4. Minimal slideMaster1, slideLayout1 & theme1
        let slideMasterXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:sldMaster xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
                     xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"
                     xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
          <p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/></p:spTree></p:cSld>
          <p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>
          <p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst>
        </p:sldMaster>
        """
        let slideMasterRels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>
          <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="../theme/theme1.xml"/>
        </Relationships>
        """
        let slideLayoutXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:sldLayout xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
                     xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"
                     xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" type="blank">
          <p:cSld name="Blank"><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/></p:spTree></p:cSld>
        </p:sldLayout>
        """
        let slideLayoutRels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="../slideMasters/slideMaster1.xml"/>
        </Relationships>
        """
        let themeXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="BI Pro">
          <a:themeElements>
            <a:clrScheme name="BI Pro">
              <a:dk1><a:srgbClr val="1F2937"/></a:dk1><a:lt1><a:srgbClr val="FFFFFF"/></a:lt1>
              <a:dk2><a:srgbClr val="374151"/></a:dk2><a:lt2><a:srgbClr val="F3F4F6"/></a:lt2>
              <a:accent1><a:srgbClr val="118DFF"/></a:accent1><a:accent2><a:srgbClr val="12239E"/></a:accent2>
              <a:accent3><a:srgbClr val="E66C37"/></a:accent3><a:accent4><a:srgbClr val="6B007B"/></a:accent4>
              <a:accent5><a:srgbClr val="E044A7"/></a:accent5><a:accent6><a:srgbClr val="744EC2"/></a:accent6>
              <a:hlink><a:srgbClr val="118DFF"/></a:hlink><a:folHlink><a:srgbClr val="6B007B"/></a:folHlink>
            </a:clrScheme>
            <a:fontScheme name="BI Pro">
              <a:majorFont><a:latin typeface="Helvetica Neue"/><a:ea typeface=""/><a:cs typeface=""/></a:majorFont>
              <a:minorFont><a:latin typeface="Helvetica Neue"/><a:ea typeface=""/><a:cs typeface=""/></a:minorFont>
            </a:fontScheme>
            <a:fmtScheme name="BI Pro">
              <a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:fillStyleLst>
              <a:lnStyleLst><a:ln w="6350"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln><a:ln w="12700"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln><a:ln w="19050"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln></a:lnStyleLst>
              <a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle></a:effectStyleLst>
              <a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:bgFillStyleLst>
            </a:fmtScheme>
          </a:themeElements>
        </a:theme>
        """
        members.append(("ppt/slideMasters/slideMaster1.xml", .bytes(Data(slideMasterXML.utf8), method: 8)))
        members.append(("ppt/slideMasters/_rels/slideMaster1.xml.rels", .bytes(Data(slideMasterRels.utf8), method: 8)))
        members.append(("ppt/slideLayouts/slideLayout1.xml", .bytes(Data(slideLayoutXML.utf8), method: 8)))
        members.append(("ppt/slideLayouts/_rels/slideLayout1.xml.rels", .bytes(Data(slideLayoutRels.utf8), method: 8)))
        members.append(("ppt/theme/theme1.xml", .bytes(Data(themeXML.utf8), method: 8)))

        let notesMasterXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:notesMaster xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
                       xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"
                       xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
          <p:cSld>
            <p:spTree>
              <p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
              <p:grpSpPr/>
              <p:sp>
                <p:nvSpPr><p:cNvPr id="2" name="Slide Image Placeholder 1"/><p:cNvSpPr><a:spLocks noGrp="1" noRot="1" noChangeAspect="1"/></p:cNvSpPr><p:nvPr><p:ph type="sldImg" idx="2"/></p:nvPr></p:nvSpPr>
                <p:spPr><a:xfrm><a:off x="381000" y="685800"/><a:ext cx="6096000" cy="3429000"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr>
              </p:sp>
              <p:sp>
                <p:nvSpPr><p:cNvPr id="3" name="Notes Placeholder 2"/><p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr><p:nvPr><p:ph type="body" sz="quarter" idx="3"/></p:nvPr></p:nvSpPr>
                <p:spPr><a:xfrm><a:off x="685800" y="4343400"/><a:ext cx="5486400" cy="4114800"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr>
                <p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:endParaRPr lang="en-US"/></a:p></p:txBody>
              </p:sp>
            </p:spTree>
          </p:cSld>
          <p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>
        </p:notesMaster>
        """
        let notesMasterRels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="../theme/theme2.xml"/>
        </Relationships>
        """
        members.append(("ppt/notesMasters/notesMaster1.xml", .bytes(Data(notesMasterXML.utf8), method: 8)))
        members.append(("ppt/notesMasters/_rels/notesMaster1.xml.rels", .bytes(Data(notesMasterRels.utf8), method: 8)))
        members.append(("ppt/theme/theme2.xml", .bytes(Data(themeXML.utf8), method: 8)))

        // 5. Slides + PNG media + Speaker notes
        for (zeroIdx, slide) in slides.enumerated() {
            let idx = zeroIdx + 1
            let picName = xmlEscape(slide.title.isEmpty ? "Page \(idx)" : slide.title)
            let slideXML = """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
                   xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"
                   xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
              <p:cSld name="\(picName)">
                <p:spTree>
                  <p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
                  <p:grpSpPr/>
                  <p:pic>
                    <p:nvPicPr>
                      <p:cNvPr id="2" name="\(picName)"/>
                      <p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr>
                      <p:nvPr/>
                    </p:nvPicPr>
                    <p:blipFill>
                      <a:blip r:embed="rId2"/>
                      <a:stretch><a:fillRect/></a:stretch>
                    </p:blipFill>
                    <p:spPr>
                      <a:xfrm><a:off x="0" y="0"/><a:ext cx="\(slideWidthEMU)" cy="\(slideHeightEMU)"/></a:xfrm>
                      <a:prstGeom prst="rect"><a:avLst/></a:prstGeom>
                    </p:spPr>
                  </p:pic>
                </p:spTree>
              </p:cSld>
            </p:sld>
            """
            let slideRels = """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
              <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>
              <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/image\(idx).png"/>
              <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/notesSlide" Target="../notesSlides/notesSlide\(idx).xml"/>
            </Relationships>
            """
            let noteText = xmlEscape(slide.notes.isEmpty ? "\(presentationTitle) — \(slide.title)" : slide.notes)
            let notesXML = """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <p:notes xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
                     xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"
                     xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
              <p:cSld>
                <p:spTree>
                  <p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
                  <p:grpSpPr/>
                  <p:sp>
                    <p:nvSpPr><p:cNvPr id="2" name="Notes"/><p:cNvSpPr/><p:nvPr><p:ph type="body" idx="3"/></p:nvPr></p:nvSpPr>
                    <p:spPr/>
                    <p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:t>\(noteText)</a:t></a:r></a:p></p:txBody>
                  </p:sp>
                </p:spTree>
              </p:cSld>
            </p:notes>
            """
            let notesRels = """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
              <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/notesMaster" Target="../notesMasters/notesMaster1.xml"/>
              <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="../slides/slide\(idx).xml"/>
            </Relationships>
            """
            members.append(("ppt/slides/slide\(idx).xml", .bytes(Data(slideXML.utf8), method: 8)))
            members.append(("ppt/slides/_rels/slide\(idx).xml.rels", .bytes(Data(slideRels.utf8), method: 8)))
            members.append(("ppt/notesSlides/notesSlide\(idx).xml", .bytes(Data(notesXML.utf8), method: 8)))
            members.append(("ppt/notesSlides/_rels/notesSlide\(idx).xml.rels", .bytes(Data(notesRels.utf8), method: 8)))
            // PNG đã nén sẵn -> method 0 (stored) cho tốc độ cao
            members.append(("ppt/media/image\(idx).png", .bytes(slide.pngData, method: 0)))
        }

        return try ZipWriter.write(members)
    }

    private static func xmlEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}
