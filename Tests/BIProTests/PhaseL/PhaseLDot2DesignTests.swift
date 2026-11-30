import Foundation
import PBIXKit
import Testing
@testable import BIPro

@Suite("Phase L — Đợt 2: Hoàn thiện Tab Design (5 mục)")
struct PhaseLDot2DesignTests {
    @Test("PBIRPagePatch.setPageSize và setPageObjectBackground ghi đúng schema page_2.1.0")
    func pbirPagePatchSizeBackgroundWallpaper() throws {
        let base = PBIRPagePatch.newPageJSON(id: "p1", displayName: "Trang 1", schema: nil)
        let resized = try PBIRPagePatch.setPageSize(width: 960, height: 720, displayOption: "FitToWidth", in: base)
        let resizedVal = try JSONValue.parse(resized)
        #expect(resizedVal["width"]?.number == 960)
        #expect(resizedVal["height"]?.number == 720)
        #expect(resizedVal["displayOption"]?.string == "FitToWidth")

        let withBg = try PBIRPagePatch.setPageObjectBackground(
            objectKey: "background",
            colorHex: "#E8F4FD",
            transparency: 25,
            imageResourceName: nil,
            imageScaling: nil,
            in: resized
        )
        let withWp = try PBIRPagePatch.setPageObjectBackground(
            objectKey: "outspace",
            colorHex: "#1E222A",
            transparency: 10,
            imageResourceName: "bg_01.png",
            imageScaling: "Fill",
            in: withBg
        )
        let parsed = try JSONValue.parse(withWp)
        let objects = ObjectProperties(parsed["objects"])
        #expect(objects.color("background", "color") == .string("#E8F4FD"))
        #expect(objects.number("background", "transparency") == 25)
        #expect(objects.color("outspace", "color") == .string("#1E222A"))
        #expect(objects.number("outspace", "transparency") == 10)
        #expect(objects.raw("outspace", "image")?["image"]?["url"]?["expr"]?["ResourcePackageItem"]?["ItemName"]?.string == "bg_01.png")

        // Reset removes object cleanly
        let cleared = try PBIRPagePatch.setPageObjectBackground(objectKey: "background", colorHex: nil, transparency: nil, in: withWp)
        let clearedVal = try JSONValue.parse(cleared)
        #expect(clearedVal["objects"]?["background"] == nil)
        #expect(clearedVal["objects"]?["outspace"] != nil)
    }

    @Test("LayoutEditor sửa Page Size, Background, Wallpaper có Undo/Redo và lưu PBIX round-trip")
    @MainActor
    func layoutEditorPageDesignUndoAndRoundTrip() throws {
        let blank = try NewDocument.blank()
        let workspace = try Workspace(data: blank)
        let state = DocumentState(workspace: workspace, fileName: "DesignTest.pbix")
        let pageID = try #require(state.pageID)
        let origWidth = try #require(state.page?.width)
        let origHeight = try #require(state.page?.height)

        // 1. Page Size
        state.layout.setPageSize(width: 816, height: 1056, on: pageID)
        #expect(state.page?.width == 816)
        #expect(state.page?.height == 1056)

        // 2. Page Background
        state.layout.setPageBackground(PageBackgroundEdit(colorHex: "#FAF9F5", transparency: 15), on: pageID)
        #expect(state.page?.objects.color("background", "color") == .string("#FAF9F5"))

        // 3. Wallpaper
        state.layout.setPageWallpaper(PageBackgroundEdit(colorHex: "#222428", transparency: 0), on: pageID)
        #expect(state.page?.objects.color("outspace", "color") == .string("#222428"))

        // 4. Save PBIX & reopen
        let src = FileManager.default.temporaryDirectory.appendingPathComponent("design-src-\(UUID().uuidString).pbix")
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("design-rt-\(UUID().uuidString).pbix")
        defer {
            try? FileManager.default.removeItem(at: src)
            try? FileManager.default.removeItem(at: tmp)
        }
        try blank.write(to: src)
        let changes = try state.layout.makeChanges(archive: workspace.pbix.archive)
        _ = try PBIXWriter.save(source: src, to: tmp, changes: changes)
        let reopened = try Workspace(data: Data(contentsOf: tmp))
        let reopenedPage = try #require(reopened.report.pages.first(where: { $0.id == pageID }))
        #expect(reopenedPage.width == 816)
        #expect(reopenedPage.height == 1056)
        #expect(reopenedPage.objects.color("background", "color") == .string("#FAF9F5"))
        #expect(reopenedPage.objects.color("outspace", "color") == .string("#222428"))

        // 5. Undo back to original
        state.layout.undo() // undo wallpaper
        #expect(state.page?.objects.color("outspace", "color") == nil)
        state.layout.undo() // undo background
        #expect(state.page?.objects.color("background", "color") == nil)
        state.layout.undo() // undo size
        #expect(state.page?.width == origWidth)
        #expect(state.page?.height == origHeight)
    }

    @Test("ThemeCatalog có >= 16 chủ đề dựng sẵn hợp lệ và LocalThemeStore lưu/đọc/xoá ổn định")
    @MainActor
    func themeCatalogAndLocalStore() throws {
        #expect(ThemeCatalog.presets.count >= 16)
        for preset in ThemeCatalog.presets {
            #expect(ThemeCatalog.validateThemeJSON(preset.jsonData) == nil, "Preset \(preset.id) JSON phải hợp lệ")
            #expect(preset.swatches.count == 8)
        }

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-themes-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let draft = CustomThemeDraft(
            name: "Boardroom",
            dataColors: ["#118DFF", "#12239E", "#E66C37", "#6B007B", "#E044A7", "#744EC2", "#D9B300", "#D64550"],
            background: "#FFFFFF",
            foreground: "#111111",
            tableAccent: "#118DFF",
            good: "#1AAB40",
            neutral: "#D9B300",
            bad: "#D64554",
            fontFamily: "SF Pro",
            labelFontSize: 11,
            titleFontSize: 14,
            visualBorderRadius: 6,
            pageBackground: "#F8FAFC"
        )
        let data = draft.toThemeJSONData()
        #expect(ThemeCatalog.validateThemeJSON(data) == nil)

        let saved = try LocalThemeStore.save(name: "Boardroom", data: data, in: dir)
        #expect(saved.fileName == "Boardroom.json")
        #expect(LocalThemeStore.list(in: dir).count == 1)

        try LocalThemeStore.delete(fileName: saved.fileName, in: dir)
        #expect(LocalThemeStore.list(in: dir).isEmpty)
    }

    @Test("RibbonActions mở Theme gallery và Customize theme sheets")
    @MainActor
    func ribbonDesignActionsOpenSheets() throws {
        let state = DocumentState(workspace: try Workspace(data: try NewDocument.blank()), fileName: "DesignActions.pbix")
        #expect(RibbonActions.perform(.themeGallery, state: state) == .performed)
        #expect(state.showThemeGallerySheet == true)
        #expect(RibbonActions.perform(.customizeTheme, state: state) == .performed)
        #expect(state.showCustomizeThemeSheet == true)
    }
}
