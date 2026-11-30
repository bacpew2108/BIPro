import AppKit
import PBIXKit
import SwiftUI

/// Phân loại cú nhấn trên visual trong chế độ Sửa (Spike R-02, T052):
/// dịch chuyển < 4 pt (theo điểm màn hình) là cú bấm chọn + lọc chéo; ≥ 4 pt là cú kéo di chuyển visual (không lọc chéo).
enum EditClickOutcome: Equatable, Sendable {
    case click
    case drag
}

enum EditClickPolicy {
    static let dragThreshold: CGFloat = 4

    static func classify(start: CGPoint, end: CGPoint, scale: Double) -> EditClickOutcome {
        let distance = hypot(end.x - start.x, end.y - start.y) * CGFloat(max(scale, 0.01))
        return distance >= dragThreshold ? .drag : .click
    }

    /// Thực thi cú nhấn hoặc cú kéo trên một visual trong chế độ Sửa (dùng cho Spike R-02 và kiểm thử đơn vị).
    @MainActor
    static func handleInteraction(
        start: CGPoint,
        end: CGPoint,
        scale: Double,
        visual: ReportVisual,
        page: ReportPage,
        editor: LayoutEditor,
        interaction: ReportInteraction,
        spec: VisualQuerySpec,
        point: DataPointID,
        additive: Bool = false
    ) -> EditClickOutcome {
        let outcome = classify(start: start, end: end, scale: scale)
        switch outcome {
        case .click:
            editor.select(visual.id, extend: additive)
            interaction.select(page: page, visual: visual, spec: spec, point: point, additive: additive)
        case .drag:
            if !editor.selection.contains(visual.id) {
                editor.select(visual.id)
            }
            let dx = Int((end.x - start.x).rounded())
            let dy = Int((end.y - start.y).rounded())
            let moved = LayoutGeometry.move([Frame(visual)], dx: dx, dy: dy, page: PageBounds(page), snap: false, grid: 8)
            if let frame = moved.first {
                editor.apply(frames: [visual.id: frame])
            }
        }
        return outcome
    }
}

private let editCanvasSpace = "editPage"

/// Khung tạm của các visual đang bị kéo/đổi cỡ. Là đối tượng quan sát riêng để chỉ những view đọc nó (từng visual
/// và lớp viền chọn) được vẽ lại mỗi sự kiện chuột, không dựng lại cả trang.
@MainActor @Observable
final class CanvasPreview {
    var frames: [String: Frame] = [:]
}

private enum EditDrag {
    /// `select`: bấm vào con khi nhóm đang chọn: nếu không kéo thì khi thả chọn con (như Desktop, D7).
    case move(startFrames: [(id: String, frame: Frame)], select: String?)
    case marquee(origin: CGPoint, base: Set<String>, extend: Bool)
    case ignored
}

/// Trạng thái cử chỉ của lớp sửa. Chỉ `marquee` được quan sát (lớp viền vẽ nó); phần còn lại chỉ cử chỉ đọc.
@MainActor @Observable
private final class EditCanvasModel {
    @ObservationIgnored var drag: EditDrag?
    var marquee: Frame?
    @ObservationIgnored var customCursorActive = false
}

/// View chạy `build` trong thân của chính nó: view cha không đăng ký phụ thuộc vào các thuộc tính quan sát được đọc
/// trong `build`, nên cha (chứa lớp visual) không bị dựng lại mỗi khung hình kéo.
private struct ObservingBuilder<V: View>: View {
    @ViewBuilder let build: () -> V
    var body: some View { build() }
}

/// Lớp phủ chế độ Sửa trên một trang: chọn, kéo di chuyển, khung chọn, và tám tay nắm đổi cỡ.
///
/// Mọi toạ độ là điểm của trang (chưa nhân tỷ lệ). Trong lúc kéo chỉ đổi `preview` (khung tạm); thả chuột thì
/// `LayoutEditor.apply(frames:)` ghi đúng một bước hoàn tác.
struct EditCanvasOverlay<Content: View>: View {
    let editor: LayoutEditor
    let page: ReportPage
    let scale: Double
    let isHidden: (ReportVisual) -> Bool
    let preview: CanvasPreview
    /// Gọi sau mỗi thay đổi vùng chọn (để đồng bộ `DocumentState.visualID`).
    var onSelectionChange: () -> Void = {}
    /// Gọi khi người dùng bấm vào canvas (để canvas nhận phím).
    var onInteract: () -> Void = {}
    /// Lớp visual của trang. Cử chỉ kéo phải nằm trên cha của các visual: lớp phủ trong suốt không có vùng bấm
    /// nên cử chỉ gắn riêng trên nó không bao giờ nhận cú kéo thân visual (lỗi BUG-05, 2026-11-24).
    @ViewBuilder let content: () -> Content

    @State private var model = EditCanvasModel()

    private var bounds: PageBounds { PageBounds(page) }
    private var snapEnabled: Bool { AppPreferences.shared.snapToGrid && !NSEvent.modifierFlags.contains(.option) }
    private var gridSize: Int { AppPreferences.shared.gridSize }

    var body: some View {
        ZStack(alignment: .topLeading) {
            content()
            if editor.isFormatPainterActive {
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(canvasGesture)
            }
            ObservingBuilder {
                ZStack(alignment: .topLeading) {
                    chrome
                    if let marquee = model.marquee {
                        Rectangle()
                            .fill(DS.Palette.accent.opacity(0.10))
                            .overlay(Rectangle().strokeBorder(DS.Palette.accent, lineWidth: 1 / scale))
                            .frame(width: CGFloat(marquee.width), height: CGFloat(marquee.height))
                            .offset(x: CGFloat(marquee.x), y: CGFloat(marquee.y))
                            .allowsHitTesting(false)
                    }
                    if editor.isEditingInteractions {
                        interactionBadges
                    }
                }
            }
        }
        .frame(width: page.width, height: page.height, alignment: .topLeading)
        .coordinateSpace(name: editCanvasSpace)
        .simultaneousGesture(editor.isFormatPainterActive ? nil : dragOnlyGesture)
        .onContinuousHover { phase in
            switch phase {
            case .active(let point): updateCursor(at: point)
            case .ended: resetCursor()
            }
        }
        .contextMenu { arrangeMenu }
    }

    /// Căn lề, phân bố, nhóm cho vùng chọn hiện tại (D7); mục không dùng được thì mờ, `Text` nêu lý do ở menu chính.
    @ViewBuilder private var arrangeMenu: some View {
        Menu(bi("Căn lề", "Align")) {
            ForEach(AlignCommand.allCases, id: \.self) { command in
                Button(command.title) { align(command) }
                    .disabled(editor.alignBlocker(command) != nil)
            }
        }
        Button(bi("Nhóm visual", "Group")) { editor.group(); onSelectionChange() }
            .disabled(editor.groupBlocker() != nil)
        Button(bi("Bỏ nhóm", "Ungroup")) { editor.ungroup(); onSelectionChange() }
            .disabled(editor.ungroupBlocker() != nil)
        Button(bi("Gộp vào nhóm", "Merge into group")) { editor.mergeIntoGroup(); onSelectionChange() }
            .disabled(editor.mergeBlocker() != nil)
    }

    private func align(_ command: AlignCommand) {
        editor.align(command)
        onSelectionChange()
    }

    // MARK: Khung chọn và tay nắm

    private func frame(of visual: ReportVisual) -> Frame { preview.frames[visual.id] ?? Frame(visual) }

    /// Visual và nhóm của trang (D7): nhóm không vẽ nhưng chọn được, có khung chọn.
    private var items: [ReportVisual] { page.visuals + page.groups }

    private var selectedVisuals: [ReportVisual] {
        items.filter { editor.selection.contains($0.id) && !isHidden($0) }
    }

    @ViewBuilder private var chrome: some View {
        let selected = selectedVisuals
        let line = 1.5 / scale
        ForEach(selected) { visual in
            let f = frame(of: visual)
            Rectangle()
                .strokeBorder(DS.Palette.accent, lineWidth: line)
                .frame(width: CGFloat(f.width), height: CGFloat(f.height))
                .offset(x: CGFloat(f.x), y: CGFloat(f.y))
                .allowsHitTesting(false)
        }
        if selected.count > 1, let box = LayoutGeometry.boundingBox(selected.map(frame(of:))) {
            Rectangle()
                .strokeBorder(DS.Palette.accent.opacity(0.7), style: StrokeStyle(lineWidth: line, dash: [4 / scale, 3 / scale]))
                .frame(width: CGFloat(box.width), height: CGFloat(box.height))
                .offset(x: CGFloat(box.x), y: CGFloat(box.y))
                .allowsHitTesting(false)
        }
        if selected.count == 1, let visual = selected.first, !editor.isObjectsLocked, !editor.isLockedByGroup(visual.id) {
            handles(for: visual)
        }
    }

    // MARK: - Edit Interactions badges (Wave 3A, VM-V11B)

    @ViewBuilder private var interactionBadges: some View {
        if selectedVisuals.count == 1, let source = selectedVisuals.first,
           InteractionRules.canSelect(visualType: source.type) {
            let overrides = editor.visualInteractions(on: page.id).map { item -> InteractionOverride in
                let eff: InteractionEffect = switch item.type {
                case .dataFilter: .filter
                case .highlightFilter: .highlight
                case .noFilter: .none
                }
                return InteractionOverride(sourceID: item.source, targetID: item.target, effect: eff)
            }
            let srcTarget = InteractionTarget(visualID: source.id, visualType: source.type)
            ForEach(page.visuals.filter { $0.id != source.id && !isHidden($0) }) { target in
                let f = frame(of: target)
                let tgt = InteractionTarget(visualID: target.id, visualType: target.type)
                let current = InteractionRules.effect(of: srcTarget, on: tgt, overrides: overrides)
                let canHighlight = InteractionRules.supportsHighlight(visualType: target.type)
                HStack(spacing: 3 / scale) {
                    interactionPill(symbol: "line.3.horizontal.decrease.circle", active: current == .filter,
                                    tip: bi("Lọc (Filter)", "Filter"), id: AXID.canvasInteraction(target: target.id, effect: "filter")) {
                        editor.setVisualInteraction(source: source.id, target: target.id, type: .dataFilter, on: page.id)
                    }
                    if canHighlight {
                        interactionPill(symbol: "chart.pie", active: current == .highlight,
                                        tip: bi("Tô sáng (Highlight)", "Highlight"), id: AXID.canvasInteraction(target: target.id, effect: "highlight")) {
                            editor.setVisualInteraction(source: source.id, target: target.id, type: .highlightFilter, on: page.id)
                        }
                    }
                    interactionPill(symbol: "nosign", active: current == .none,
                                    tip: bi("Không tương tác (None)", "None"), id: AXID.canvasInteraction(target: target.id, effect: "none")) {
                        editor.setVisualInteraction(source: source.id, target: target.id, type: .noFilter, on: page.id)
                    }
                }
                .padding(.horizontal, 4 / scale)
                .padding(.vertical, 2 / scale)
                .background(Capsule().fill(Color.white.opacity(0.95)).shadow(color: .black.opacity(0.18), radius: 2 / scale))
                .position(x: CGFloat(f.x + f.width) - CGFloat(canHighlight ? 38 : 26) / scale,
                          y: max(CGFloat(12 / scale), CGFloat(f.y) - CGFloat(10 / scale)))
            }
        }
    }

    private func interactionPill(symbol: String, active: Bool, tip: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: CGFloat(11 / scale), weight: active ? .bold : .regular))
                .foregroundStyle(active ? Color.white : Color.secondary)
                .frame(width: CGFloat(18 / scale), height: CGFloat(18 / scale))
                .background(Circle().fill(active ? DS.Palette.accent : Color.clear))
        }
        .buttonStyle(.plain).biHover()
        .help(tip)
        .accessibilityLabel(tip)
        .accessibilityValue(active ? tr(.a11ySelected) : "")
        .axID(id)
    }

    private func handles(for visual: ReportVisual) -> some View {
        let f = frame(of: visual)
        return ForEach(ResizeHandle.allCases, id: \.self) { handle in
            let p = Self.anchor(handle, in: f)
            Circle()
                .fill(Color.white)
                .overlay(Circle().strokeBorder(DS.Palette.accent, lineWidth: 1.5 / scale))
                .frame(width: 7 / scale, height: 7 / scale)
                .padding(4 / scale)              // vùng bấm lớn hơn nút
                .contentShape(Rectangle())
                .position(x: CGFloat(p.x), y: CGFloat(p.y))
                .gesture(resizeGesture(visual: visual, handle: handle))
                .axID(AXID.canvasHandle(String(describing: handle)))
        }
    }

    static func anchor(_ handle: ResizeHandle, in f: Frame) -> (x: Int, y: Int) {
        let x = handle.movesLeft ? f.x : handle.movesRight ? f.right : f.x + f.width / 2
        let y = handle.movesTop ? f.y : handle.movesBottom ? f.bottom : f.y + f.height / 2
        return (x, y)
    }

    // MARK: Cử chỉ

    /// Cử chỉ kéo ≥ 4 pt màn hình (R-02): không nuốt cú bấm ngắn (< 4 pt) để visual bên dưới nhận lọc chéo.
    private var dragOnlyGesture: some Gesture {
        let minDist = EditClickPolicy.dragThreshold / CGFloat(max(scale, 0.1))
        return DragGesture(minimumDistance: minDist, coordinateSpace: .named(editCanvasSpace))
            .onChanged { value in
                if model.drag == nil { begin(at: value.startLocation) }
                update(to: value.location, from: value.startLocation)
            }
            .onEnded { value in
                update(to: value.location, from: value.startLocation)
                finish()
            }
    }

    private var canvasGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(editCanvasSpace))
            .onChanged { value in
                if model.drag == nil { begin(at: value.startLocation) }
                update(to: value.location, from: value.startLocation)
            }
            .onEnded { value in
                update(to: value.location, from: value.startLocation)
                finish()
            }
    }

    /// Tay nắm đổi cỡ (nếu có) tại điểm này của trang: vùng bấm 15 pt màn hình quanh mỗi tay nắm.
    private func handle(at point: CGPoint) -> ResizeHandle? {
        guard !editor.isObjectsLocked else { return nil }
        let selected = selectedVisuals
        guard selected.count == 1, let visual = selected.first, !editor.isLockedByGroup(visual.id) else { return nil }
        // Khung đã ghi, không phải khung tạm (NB-014): cử chỉ kéo của canvas dò điểm **bắt đầu** kéo, có thể chạy sau khi cử chỉ
        // tay nắm đã co khung tạm (app chậm, sự kiện dồn); dò theo khung tạm thì trượt tay nắm và biến đổi cỡ thành di chuyển.
        let f = Frame(visual)
        let reach = 7.5 / CGFloat(max(scale, 0.05))
        return ResizeHandle.allCases.first { handle in
            let a = Self.anchor(handle, in: f)
            return abs(point.x - CGFloat(a.x)) <= reach && abs(point.y - CGFloat(a.y)) <= reach
        }
    }

    // MARK: Con trỏ chỉ hướng (UX-01)

    private func updateCursor(at point: CGPoint) {
        guard !editor.isFormatPainterActive else { return }
        if let handle = handle(at: point) {
            EditCursors.resize(handle).set(); model.customCursorActive = true
        } else {
            resetCursor()
        }
    }

    private func resetCursor() {
        guard model.customCursorActive else { return }
        NSCursor.arrow.set(); model.customCursorActive = false
    }

    private func begin(at point: CGPoint) {
        onInteract()
        if handle(at: point) != nil { model.drag = .ignored; return }
        let extend = NSEvent.modifierFlags.contains(.shift)
        let hit = editor.hitTarget(x: Int(point.x), y: Int(point.y), isHidden: isHidden)
        if editor.isFormatPainterActive {
            if let hit {
                _ = editor.applyFormatPainter(to: hit)
                editor.select(hit)
                onSelectionChange()
            } else {
                editor.cancelFormatPainter()
            }
            model.drag = .ignored
            return
        }
        if var hit {
            var deferred: String?
            // Nhóm đang chọn (và chỉ nhóm đó): bấm vào phần tử bên trong thì kéo vẫn dời nhóm, chọn phần tử đó khi thả nếu
            // không kéo. Nhóm lồng nhau: nhóm đang chọn có thể là tổ tiên ở bất kỳ cấp nào của phần tử bấm trúng.
            if !extend, let group = editor.ancestorIDs(of: hit).first(where: { editor.selection == [$0] }) {
                deferred = hit
                hit = group
            }
            if extend {
                editor.select(hit, extend: true)
            } else if !editor.selection.contains(hit) {
                editor.select(hit)
            }
            onSelectionChange()
            if editor.selection.contains(hit) {
                model.drag = .move(startFrames: dragStart(), select: deferred)
            } else {
                model.drag = .ignored
            }
        } else {
            let base = extend ? editor.selection : []
            if !extend { editor.clearSelection(); onSelectionChange() }
            model.drag = .marquee(origin: point, base: base, extend: extend)
        }
    }

    /// Khung đầu của các phần tử đang chọn khi bắt đầu kéo: nhóm kéo theo khung các con để canvas dời chúng theo.
    private func dragStart() -> [(id: String, frame: Frame)] {
        let selected = items.filter { editor.selection.contains($0.id) && !isHidden($0) }
        var out = selected.map { (id: $0.id, frame: Frame($0)) }
        var seen = Set(out.map(\.id))
        // Mọi hậu duệ của nhóm đang chọn (kể cả nhóm lồng và con của nó) đi theo khi kéo.
        for group in selected where group.isGroup {
            for inner in editor.descendants(ofGroup: group.id) where seen.insert(inner.id).inserted {
                out.append((id: inner.id, frame: Frame(inner)))
            }
        }
        return out
    }

    private func update(to point: CGPoint, from start: CGPoint) {
        PerfSignpost.dragEvent { applyDrag(to: point, from: start) }
    }

    private func applyDrag(to point: CGPoint, from start: CGPoint) {
        switch model.drag {
        case .move(let frames, _)?:
            guard !editor.isObjectsLocked else {
                editor.lockedReason = LayoutEditor.objectsLockedMessage
                return
            }
            let dx = Int((point.x - start.x).rounded()), dy = Int((point.y - start.y).rounded())
            // Chưa kéo đủ ngưỡng 4 pt màn hình (R-02) thì chưa tạo khung tạm.
            guard EditClickPolicy.classify(start: start, end: point, scale: scale) == .drag || !preview.frames.isEmpty else { return }
            let movable = frames.filter { !editor.isLockedByGroup($0.id) }
            guard !movable.isEmpty else { return }
            let moved = LayoutGeometry.move(movable.map(\.frame), dx: dx, dy: dy, page: bounds, snap: snapEnabled, grid: gridSize)
            var next: [String: Frame] = [:]
            for (item, frame) in zip(movable, moved) { next[item.id] = frame }
            preview.frames = next
        case .marquee(let origin, let base, let extend)?:
            let rect = Frame(x: Int(min(origin.x, point.x).rounded()), y: Int(min(origin.y, point.y).rounded()),
                             width: Int(abs(point.x - origin.x).rounded()), height: Int(abs(point.y - origin.y).rounded()))
            model.marquee = rect
            let known = Set(page.groups.map(\.id))
            // Khung chọn chỉ lấy phần tử cấp ngoài cùng: visual ngoài nhóm và nhóm không nằm trong nhóm khác.
            let top = (page.visuals + page.groups).filter { $0.parentGroup.map { !known.contains($0) } ?? true }
            let ids = LayoutGeometry.marquee(rect, visuals: top, isHidden: isHidden)
            editor.setSelection(Array(base) + ids, extend: false)
            _ = extend
            onSelectionChange()
        default:
            break
        }
    }

    private func finish() {
        // Cú kéo tay nắm (`.ignored`) do `resizeGesture` tự kết thúc: không được xoá khung tạm của nó ở đây,
        // vì cử chỉ ở lớp cha kết thúc trước và sẽ làm mất kết quả đổi cỡ.
        switch model.drag {
        case .move(_, let deferred)?:
            if !preview.frames.isEmpty {
                editor.apply(frames: preview.frames)
            } else if let deferred {
                editor.select(deferred)
            }
            preview.frames = [:]
        case .marquee?:
            model.marquee = nil
        case .ignored?, nil:
            break
        }
        model.drag = nil
        onSelectionChange()
    }

    /// Đổi cỡ trực tiếp: khung tạm đi thẳng vào `preview` nên nội dung visual co giãn theo từng bước kéo.
    private func resizeGesture(visual: ReportVisual, handle: ResizeHandle) -> some Gesture {
        let start = Frame(visual)
        return DragGesture(minimumDistance: 0, coordinateSpace: .named(editCanvasSpace))
            .onChanged { value in
                PerfSignpost.dragEvent {
                    onInteract()
                    let dx = Int((value.location.x - value.startLocation.x).rounded())
                    let dy = Int((value.location.y - value.startLocation.y).rounded())
                    let next = LayoutGeometry.resize(start, handle: handle, dx: dx, dy: dy, page: bounds, snap: snapEnabled, grid: gridSize)
                    if preview.frames[visual.id] != next { preview.frames = [visual.id: next] }
                }
            }
            .onEnded { _ in
                PerfSignpost.dragEvent {
                    if !preview.frames.isEmpty { editor.apply(frames: preview.frames) }
                    preview.frames = [:]
                }
            }
    }
}

/// Con trỏ chuột chỉ hướng đổi cỡ khi rê lên tay nắm của visual đang chọn (không đổi con trỏ khi rê lên thân visual).
@MainActor
enum EditCursors {
    static func resize(_ handle: ResizeHandle) -> NSCursor {
        let position: NSCursor.FrameResizePosition = switch handle {
        case .n: .top
        case .s: .bottom
        case .e: .right
        case .w: .left
        case .ne: .topRight
        case .nw: .topLeft
        case .se: .bottomRight
        case .sw: .bottomLeft
        }
        return NSCursor.frameResize(position: position, directions: .all)
    }
}
