// Phase L Đợt 5 (L5-06): Chế độ bố cục di động (`View ▸ Mobile layout`) với khung điện thoại 320×568, lưới 12 cột.
import PBIXKit
import SwiftUI

struct MobileLayoutCanvas: View {
    @Bindable var state: DocumentState
    let page: ReportPage
    let onExit: () -> Void

    private static let phoneWidth: CGFloat = 320
    private static let phoneHeight: CGFloat = 568
    private static let gridCols: Int = 12
    private static let rowUnit: CGFloat = 24

    @State private var selectedPlacementID: String?

    private var mobileState: MobileLayoutState {
        PBIRPagePatch.readPageMobileState(from: page) ?? MobileLayoutState()
    }

    private var placedIDs: Set<String> {
        Set(mobileState.placements.map(\.visualID))
    }

    var body: some View {
        HStack(spacing: 0) {
            // Khu vực khung điện thoại 320×568 có lưới 12 cột
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "iphone")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(DS.Palette.accentBrand)
                    Text(bi("Bố cục di động (320 × 568) — Độc lập với toạ độ Desktop", "Mobile layout (320 × 568) — Independent of Desktop positions"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DS.Palette.label)
                    Spacer()
                    Button(bi("Tự động xếp", "Auto-create layout")) {
                        autoCreateLayout()
                    }
                    .controlSize(.small)
                    Button(bi("Xoá bố cục", "Clear canvas")) {
                        state.layout.setMobileLayout(MobileLayoutState(), on: page.id)
                    }
                    .controlSize(.small)
                    .disabled(mobileState.isEmpty)
                    Button(bi("Quay lại Desktop", "Exit mobile layout")) {
                        onExit()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(DS.Palette.chrome)
                .hairline(.bottom)

                ScrollView([.horizontal, .vertical]) {
                    ZStack(alignment: .topLeading) {
                        // Khung điện thoại
                        RoundedRectangle(cornerRadius: 24)
                            .fill(Color.white)
                            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(DS.Palette.separator, lineWidth: 2))
                            .shadow(color: .black.opacity(0.1), radius: 10, y: 4)

                        // Lưới 12 cột
                        gridOverlay
                            .clipShape(RoundedRectangle(cornerRadius: 22))

                        // Các visual đã đặt trên Mobile canvas
                        let colWidth = Self.phoneWidth / CGFloat(Self.gridCols)
                        ForEach(mobileState.placements) { placement in
                            if let visual = page.visuals.first(where: { $0.id == placement.visualID }) {
                                mobileTile(visual: visual, placement: placement, colWidth: colWidth)
                            }
                        }

                        if mobileState.placements.isEmpty {
                            VStack(spacing: 8) {
                                Image(systemName: "iphone.gen3")
                                    .font(.system(size: 28))
                                    .foregroundStyle(DS.Palette.secondaryLabel)
                                Text(bi("Chọn visual ở danh sách bên phải hoặc bấm \"Tự động xếp\"", "Pick visuals from the right pane or click \"Auto-create layout\""))
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(DS.Palette.paperSecondaryLabel)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 24)
                            }
                            .frame(width: Self.phoneWidth, height: Self.phoneHeight)
                        }
                    }
                    .frame(width: Self.phoneWidth, height: max(Self.phoneHeight, contentHeight))
                    .padding(24)
                    .accessibilityIdentifier("bipro.mobile.canvas")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(DS.Palette.canvasWell)

            // Danh sách visual trên trang bên phải (`bipro.mobile.visualList`)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(bi("Visual trên trang (\(page.visuals.count))", "Page visuals (\(page.visuals.count))"))
                        .font(DS.Typeface.headlineSmall)
                        .foregroundStyle(DS.Palette.label)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .hairline(.bottom)

                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(page.visuals, id: \.id) { vis in
                            let isPlaced = placedIDs.contains(vis.id)
                            let visTitle = VisualCatalog.displayTitle(vis)
                            HStack(spacing: 8) {
                                Image(systemName: isPlaced ? "checkmark.circle.fill" : "plus.circle")
                                    .font(.system(size: 12))
                                    .foregroundStyle(isPlaced ? DS.Palette.accentBrand : DS.Palette.secondaryLabel)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(visTitle)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(DS.Palette.label)
                                        .lineLimit(1)
                                    Text(vis.type)
                                        .font(.system(size: 10))
                                        .foregroundStyle(DS.Palette.secondaryLabel)
                                }
                                Spacer()
                                Button(isPlaced ? bi("Gỡ", "Remove") : bi("Thêm", "Add")) {
                                    if isPlaced {
                                        removePlacement(visualID: vis.id)
                                    } else {
                                        addPlacement(visualID: vis.id)
                                    }
                                }
                                .controlSize(.mini)
                            }
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 6).fill(DS.Palette.chrome))
                        }
                    }
                    .padding(10)
                }
            }
            .frame(width: 240)
            .background(DS.Palette.canvas)
            .hairline(.leading)
            .accessibilityIdentifier("bipro.mobile.visualList")
        }
    }

    private var contentHeight: CGFloat {
        let maxRow = mobileState.placements.map { $0.row + $0.rowSpan }.max() ?? 0
        return CGFloat(maxRow) * Self.rowUnit + 48
    }

    private var gridOverlay: some View {
        Canvas { ctx, size in
            let stepX = size.width / CGFloat(Self.gridCols)
            var path = Path()
            for c in 1..<Self.gridCols {
                let x = CGFloat(c) * stepX
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
            }
            var y = Self.rowUnit
            while y < size.height {
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
                y += Self.rowUnit
            }
            ctx.stroke(path, with: .color(Color.gray.opacity(0.14)), lineWidth: 0.5)
        }
    }

    private func mobileTile(visual: ReportVisual, placement: MobileVisualPlacement, colWidth: CGFloat) -> some View {
        let x = CGFloat(placement.col) * colWidth + 4
        let y = CGFloat(placement.row) * Self.rowUnit + 12
        let w = max(colWidth * 2, CGFloat(placement.colSpan) * colWidth - 8)
        let h = max(Self.rowUnit * 2, CGFloat(placement.rowSpan) * Self.rowUnit - 6)
        let isSel = selectedPlacementID == placement.visualID
        let tileTitle = VisualCatalog.displayTitle(visual)
        let fillColor: Color = Color(hex: "#F8FAFC") ?? Color.white
        let borderColor: Color = isSel ? DS.Palette.accentBrand : DS.Palette.paperBorder

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(tileTitle)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DS.Palette.paperLabel)
                    .lineLimit(1)
                Spacer()
                Button {
                    adjustSpan(visualID: placement.visualID, dCol: placement.colSpan == 12 ? -6 : 6, dRow: 0)
                } label: {
                    Image(systemName: placement.colSpan == 12 ? "rectangle.split.2x1" : "rectangle")
                        .font(.system(size: 10))
                        .foregroundStyle(DS.Palette.paperSecondaryLabel)
                }
                .buttonStyle(.plain).biHover()
                Button {
                    removePlacement(visualID: placement.visualID)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(DS.Palette.paperSecondaryLabel)
                }
                .buttonStyle(.plain).biHover()
            }
            Text("\(visual.type) · \(placement.colSpan)/12 × \(placement.rowSpan)")
                .font(.system(size: 9.5, design: .monospaced))
                .foregroundStyle(DS.Palette.paperSecondaryLabel)
            Spacer()
        }
        .padding(8)
        .frame(width: w, height: h, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 6).fill(fillColor))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(borderColor, lineWidth: isSel ? 1.5 : 0.8))
        .offset(x: x, y: y)
        .biHover()
        .onTapGesture { selectedPlacementID = placement.visualID }
        .gesture(
            DragGesture()
                .onEnded { value in
                    let dCol = Int((value.translation.width / colWidth).rounded())
                    let dRow = Int((value.translation.height / Self.rowUnit).rounded())
                    movePlacement(visualID: placement.visualID, dCol: dCol, dRow: dRow)
                }
        )
    }

    private func addPlacement(visualID: String) {
        var next = mobileState
        let nextRow = next.placements.map { $0.row + $0.rowSpan }.max() ?? 0
        next.placements.append(MobileVisualPlacement(visualID: visualID, row: nextRow, col: 0, rowSpan: 6, colSpan: 12, zOrder: next.placements.count))
        state.layout.setMobileLayout(next, on: page.id)
    }

    private func removePlacement(visualID: String) {
        var next = mobileState
        next.placements.removeAll { $0.visualID == visualID }
        state.layout.setMobileLayout(next, on: page.id)
    }

    private func movePlacement(visualID: String, dCol: Int, dRow: Int) {
        var next = mobileState
        guard let idx = next.placements.firstIndex(where: { $0.visualID == visualID }) else { return }
        let p = next.placements[idx]
        let maxCol = max(0, Self.gridCols - p.colSpan)
        next.placements[idx].col = max(0, min(maxCol, p.col + dCol))
        next.placements[idx].row = max(0, p.row + dRow)
        state.layout.setMobileLayout(next, on: page.id)
    }

    private func adjustSpan(visualID: String, dCol: Int, dRow: Int) {
        var next = mobileState
        guard let idx = next.placements.firstIndex(where: { $0.visualID == visualID }) else { return }
        let p = next.placements[idx]
        let newColSpan = max(3, min(Self.gridCols, p.colSpan + dCol))
        next.placements[idx].colSpan = newColSpan
        next.placements[idx].col = min(p.col, Self.gridCols - newColSpan)
        next.placements[idx].rowSpan = max(2, p.rowSpan + dRow)
        state.layout.setMobileLayout(next, on: page.id)
    }

    private func autoCreateLayout() {
        let sorted = page.visuals.sorted { (lhs: ReportVisual, rhs: ReportVisual) -> Bool in
            if abs(lhs.y - rhs.y) > 40 { return lhs.y < rhs.y }
            return lhs.x < rhs.x
        }
        var row = 0
        var placements: [MobileVisualPlacement] = []
        for (idx, vis) in sorted.enumerated() {
            let span = vis.type == "card" || vis.type == "kpi" ? 4 : 7
            placements.append(MobileVisualPlacement(visualID: vis.id, row: row, col: 0, rowSpan: span, colSpan: 12, zOrder: idx))
            row += span
        }
        state.layout.setMobileLayout(MobileLayoutState(gridColumns: Self.gridCols, placements: placements), on: page.id)
    }
}
