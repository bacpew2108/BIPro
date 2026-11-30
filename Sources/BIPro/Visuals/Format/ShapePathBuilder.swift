import SwiftUI

/// Bộ vẽ đường dẫn hình học SwiftUI cho đủ 23 hình khối trong `Insert ▸ Shapes ▾` (Phase L Đợt 3 — L3-02).
enum ShapePathBuilder {
    static let allSupportedKinds: [String] = [
        // 6 Rectangles
        "rectangle", "roundedRectangle", "snipSingleCorner", "snipTopCorners", "roundSingleCorner", "roundTopCorners",
        // 11 Basic shapes + Line
        "oval", "pill", "triangle", "rightTriangle", "parallelogram", "trapezoid",
        "pentagon", "hexagon", "octagon", "heart", "speechBubble", "line",
        // 6 Block Arrows
        "arrowRight", "arrowLeft", "arrowUp", "arrowDown", "pentagonArrow", "chevronArrow",
    ]

    static func path(for rawKind: String, in rect: CGRect, cornerRadius: CGFloat = 0) -> Path {
        let kind = rawKind.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let w = max(1, rect.width)
        let h = max(1, rect.height)
        let x0 = rect.minX
        let y0 = rect.minY
        let x1 = rect.maxX
        let y1 = rect.maxY
        let cx = rect.midX
        let cy = rect.midY
        let m = min(w, h)

        switch kind {
        case "oval", "ellipse":
            return Path(ellipseIn: rect)

        case "line":
            return Path { p in
                p.move(to: CGPoint(x: x0, y: cy))
                p.addLine(to: CGPoint(x: x1, y: cy))
            }

        case "pill":
            let r = m / 2
            return Path(roundedRect: rect, cornerRadius: r)

        case "roundedrectangle":
            let r = cornerRadius > 0 ? min(cornerRadius, m / 2) : min(m * 0.16, 20)
            return Path(roundedRect: rect, cornerRadius: r)

        case "snipsinglecorner":
            let c = min(m * 0.22, 36)
            return Path { p in
                p.move(to: CGPoint(x: x0, y: y0))
                p.addLine(to: CGPoint(x: x1 - c, y: y0))
                p.addLine(to: CGPoint(x: x1, y: y0 + c))
                p.addLine(to: CGPoint(x: x1, y: y1))
                p.addLine(to: CGPoint(x: x0, y: y1))
                p.closeSubpath()
            }

        case "sniptopcorners", "snipsamesidecornerrectangle":
            let c = min(m * 0.22, 36)
            return Path { p in
                p.move(to: CGPoint(x: x0 + c, y: y0))
                p.addLine(to: CGPoint(x: x1 - c, y: y0))
                p.addLine(to: CGPoint(x: x1, y: y0 + c))
                p.addLine(to: CGPoint(x: x1, y: y1))
                p.addLine(to: CGPoint(x: x0, y: y1))
                p.addLine(to: CGPoint(x: x0, y: y0 + c))
                p.closeSubpath()
            }

        case "roundsinglecorner":
            let r = min(m * 0.22, 36)
            return Path { p in
                p.move(to: CGPoint(x: x0, y: y0))
                p.addLine(to: CGPoint(x: x1 - r, y: y0))
                p.addQuadCurve(to: CGPoint(x: x1, y: y0 + r), control: CGPoint(x: x1, y: y0))
                p.addLine(to: CGPoint(x: x1, y: y1))
                p.addLine(to: CGPoint(x: x0, y: y1))
                p.closeSubpath()
            }

        case "roundtopcorners", "roundsamesidecornerrectangle":
            let r = min(m * 0.22, 36)
            return Path { p in
                p.move(to: CGPoint(x: x0 + r, y: y0))
                p.addLine(to: CGPoint(x: x1 - r, y: y0))
                p.addQuadCurve(to: CGPoint(x: x1, y: y0 + r), control: CGPoint(x: x1, y: y0))
                p.addLine(to: CGPoint(x: x1, y: y1))
                p.addLine(to: CGPoint(x: x0, y: y1))
                p.addLine(to: CGPoint(x: x0, y: y0 + r))
                p.addQuadCurve(to: CGPoint(x: x0 + r, y: y0), control: CGPoint(x: x0, y: y0))
                p.closeSubpath()
            }

        case "triangle", "isoscelestriangle":
            return Path { p in
                p.move(to: CGPoint(x: cx, y: y0))
                p.addLine(to: CGPoint(x: x1, y: y1))
                p.addLine(to: CGPoint(x: x0, y: y1))
                p.closeSubpath()
            }

        case "righttriangle":
            return Path { p in
                p.move(to: CGPoint(x: x0, y: y0))
                p.addLine(to: CGPoint(x: x1, y: y1))
                p.addLine(to: CGPoint(x: x0, y: y1))
                p.closeSubpath()
            }

        case "parallelogram":
            let skew = w * 0.22
            return Path { p in
                p.move(to: CGPoint(x: x0 + skew, y: y0))
                p.addLine(to: CGPoint(x: x1, y: y0))
                p.addLine(to: CGPoint(x: x1 - skew, y: y1))
                p.addLine(to: CGPoint(x: x0, y: y1))
                p.closeSubpath()
            }

        case "trapezoid":
            let inset = w * 0.20
            return Path { p in
                p.move(to: CGPoint(x: x0 + inset, y: y0))
                p.addLine(to: CGPoint(x: x1 - inset, y: y0))
                p.addLine(to: CGPoint(x: x1, y: y1))
                p.addLine(to: CGPoint(x: x0, y: y1))
                p.closeSubpath()
            }

        case "pentagon":
            return regularPolygon(sides: 5, in: rect, startAngle: -.pi / 2)

        case "hexagon":
            return regularPolygon(sides: 6, in: rect, startAngle: 0)

        case "octagon":
            return regularPolygon(sides: 8, in: rect, startAngle: .pi / 8)

        case "heart":
            return Path { p in
                let topDip = CGPoint(x: cx, y: y0 + h * 0.28)
                let bottom = CGPoint(x: cx, y: y1)
                p.move(to: bottom)
                p.addCurve(
                    to: CGPoint(x: x0, y: y0 + h * 0.30),
                    control1: CGPoint(x: x0 + w * 0.12, y: y0 + h * 0.72),
                    control2: CGPoint(x: x0, y: y0 + h * 0.52)
                )
                p.addCurve(
                    to: topDip,
                    control1: CGPoint(x: x0, y: y0),
                    control2: CGPoint(x: cx - w * 0.04, y: y0)
                )
                p.addCurve(
                    to: CGPoint(x: x1, y: y0 + h * 0.30),
                    control1: CGPoint(x: cx + w * 0.04, y: y0),
                    control2: CGPoint(x: x1, y: y0)
                )
                p.addCurve(
                    to: bottom,
                    control1: CGPoint(x: x1, y: y0 + h * 0.52),
                    control2: CGPoint(x: x1 - w * 0.12, y: y0 + h * 0.72)
                )
                p.closeSubpath()
            }

        case "speechbubble":
            let bodyH = h * 0.78
            let r = min(w, bodyH) * 0.14
            return Path { p in
                p.move(to: CGPoint(x: x0 + r, y: y0))
                p.addLine(to: CGPoint(x: x1 - r, y: y0))
                p.addQuadCurve(to: CGPoint(x: x1, y: y0 + r), control: CGPoint(x: x1, y: y0))
                p.addLine(to: CGPoint(x: x1, y: y0 + bodyH - r))
                p.addQuadCurve(to: CGPoint(x: x1 - r, y: y0 + bodyH), control: CGPoint(x: x1, y: y0 + bodyH))
                p.addLine(to: CGPoint(x: x0 + w * 0.36, y: y0 + bodyH))
                p.addLine(to: CGPoint(x: x0 + w * 0.18, y: y1))
                p.addLine(to: CGPoint(x: x0 + w * 0.22, y: y0 + bodyH))
                p.addLine(to: CGPoint(x: x0 + r, y: y0 + bodyH))
                p.addQuadCurve(to: CGPoint(x: x0, y: y0 + bodyH - r), control: CGPoint(x: x0, y: y0 + bodyH))
                p.addLine(to: CGPoint(x: x0, y: y0 + r))
                p.addQuadCurve(to: CGPoint(x: x0 + r, y: y0), control: CGPoint(x: x0, y: y0))
                p.closeSubpath()
            }

        case "arrowright":
            let shaftTop = y0 + h * 0.25
            let shaftBot = y0 + h * 0.75
            let headX = x0 + w * 0.58
            return Path { p in
                p.move(to: CGPoint(x: x0, y: shaftTop))
                p.addLine(to: CGPoint(x: headX, y: shaftTop))
                p.addLine(to: CGPoint(x: headX, y: y0))
                p.addLine(to: CGPoint(x: x1, y: cy))
                p.addLine(to: CGPoint(x: headX, y: y1))
                p.addLine(to: CGPoint(x: headX, y: shaftBot))
                p.addLine(to: CGPoint(x: x0, y: shaftBot))
                p.closeSubpath()
            }

        case "arrowleft":
            let shaftTop = y0 + h * 0.25
            let shaftBot = y0 + h * 0.75
            let headX = x0 + w * 0.42
            return Path { p in
                p.move(to: CGPoint(x: x1, y: shaftTop))
                p.addLine(to: CGPoint(x: headX, y: shaftTop))
                p.addLine(to: CGPoint(x: headX, y: y0))
                p.addLine(to: CGPoint(x: x0, y: cy))
                p.addLine(to: CGPoint(x: headX, y: y1))
                p.addLine(to: CGPoint(x: headX, y: shaftBot))
                p.addLine(to: CGPoint(x: x1, y: shaftBot))
                p.closeSubpath()
            }

        case "arrowup":
            let shaftL = x0 + w * 0.25
            let shaftR = x0 + w * 0.75
            let headY = y0 + h * 0.42
            return Path { p in
                p.move(to: CGPoint(x: shaftL, y: y1))
                p.addLine(to: CGPoint(x: shaftL, y: headY))
                p.addLine(to: CGPoint(x: x0, y: headY))
                p.addLine(to: CGPoint(x: cx, y: y0))
                p.addLine(to: CGPoint(x: x1, y: headY))
                p.addLine(to: CGPoint(x: shaftR, y: headY))
                p.addLine(to: CGPoint(x: shaftR, y: y1))
                p.closeSubpath()
            }

        case "arrowdown":
            let shaftL = x0 + w * 0.25
            let shaftR = x0 + w * 0.75
            let headY = y0 + h * 0.58
            return Path { p in
                p.move(to: CGPoint(x: shaftL, y: y0))
                p.addLine(to: CGPoint(x: shaftL, y: headY))
                p.addLine(to: CGPoint(x: x0, y: headY))
                p.addLine(to: CGPoint(x: cx, y: y1))
                p.addLine(to: CGPoint(x: x1, y: headY))
                p.addLine(to: CGPoint(x: shaftR, y: headY))
                p.addLine(to: CGPoint(x: shaftR, y: y0))
                p.closeSubpath()
            }

        case "pentagonarrow":
            let notchX = x0 + w * 0.74
            return Path { p in
                p.move(to: CGPoint(x: x0, y: y0))
                p.addLine(to: CGPoint(x: notchX, y: y0))
                p.addLine(to: CGPoint(x: x1, y: cy))
                p.addLine(to: CGPoint(x: notchX, y: y1))
                p.addLine(to: CGPoint(x: x0, y: y1))
                p.closeSubpath()
            }

        case "chevronarrow":
            let notch = w * 0.25
            return Path { p in
                p.move(to: CGPoint(x: x0, y: y0))
                p.addLine(to: CGPoint(x: x1 - notch, y: y0))
                p.addLine(to: CGPoint(x: x1, y: cy))
                p.addLine(to: CGPoint(x: x1 - notch, y: y1))
                p.addLine(to: CGPoint(x: x0, y: y1))
                p.addLine(to: CGPoint(x: x0 + notch, y: cy))
                p.closeSubpath()
            }

        default:
            return Path(roundedRect: rect, cornerRadius: max(0, min(cornerRadius, m / 2)))
        }
    }

    private static func regularPolygon(sides: Int, in rect: CGRect, startAngle: Double) -> Path {
        let cx = rect.midX
        let cy = rect.midY
        let rx = rect.width / 2
        let ry = rect.height / 2
        return Path { p in
            for i in 0..<sides {
                let angle = startAngle + (2.0 * .pi * Double(i) / Double(sides))
                let pt = CGPoint(x: cx + rx * CGFloat(cos(angle)), y: cy + ry * CGFloat(sin(angle)))
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.closeSubpath()
        }
    }
}

/// SwiftUI `Shape` bọc `ShapePathBuilder` để tô màu và vẽ viền mượt cho cả 23 loại hình khối.
struct ReportGeometryShape: Shape {
    let kind: String
    var cornerRadius: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        ShapePathBuilder.path(for: kind, in: rect, cornerRadius: cornerRadius)
    }
}
