import AppKit
import CoreGraphics
import SwiftUI

/// Parses SVG path `d` strings into `CGPath` in a 24×24 coordinate space (Y-down).
enum SVGPathParser {
    static func parse(_ d: String) -> CGPath {
        let path = CGMutablePath()
        let tokens = tokenize(d)
        var index = 0

        var current = CGPoint.zero
        var subpathStart = CGPoint.zero
        var lastCubicControl: CGPoint?
        var lastQuadControl: CGPoint?
        var activeCommand: Character?

        func hasNumber() -> Bool {
            index < tokens.count && tokens[index].number != nil
        }

        func nextNumber() -> CGFloat {
            guard index < tokens.count, let value = tokens[index].number else { return 0 }
            index += 1
            return CGFloat(value)
        }

        func nextFlag() -> Bool {
            nextNumber() != 0
        }

        while index < tokens.count {
            if let cmd = tokens[index].command {
                activeCommand = cmd
                index += 1
            }

            guard let cmd = activeCommand else { break }

            switch cmd {
            case "M", "m":
                let rel = cmd == "m"
                let x = nextNumber() + (rel ? current.x : 0)
                let y = nextNumber() + (rel ? current.y : 0)
                current = CGPoint(x: x, y: y)
                subpathStart = current
                path.move(to: current)
                lastCubicControl = nil
                lastQuadControl = nil
                // Subsequent coordinate pairs after M/m are treated as L/l
                activeCommand = rel ? "l" : "L"

            case "L", "l":
                let rel = cmd == "l"
                let x = nextNumber() + (rel ? current.x : 0)
                let y = nextNumber() + (rel ? current.y : 0)
                current = CGPoint(x: x, y: y)
                path.addLine(to: current)
                lastCubicControl = nil
                lastQuadControl = nil

            case "H", "h":
                let rel = cmd == "h"
                let x = nextNumber() + (rel ? current.x : 0)
                current = CGPoint(x: x, y: current.y)
                path.addLine(to: current)
                lastCubicControl = nil
                lastQuadControl = nil

            case "V", "v":
                let rel = cmd == "v"
                let y = nextNumber() + (rel ? current.y : 0)
                current = CGPoint(x: current.x, y: y)
                path.addLine(to: current)
                lastCubicControl = nil
                lastQuadControl = nil

            case "C", "c":
                let rel = cmd == "c"
                let c1 = CGPoint(x: nextNumber() + (rel ? current.x : 0),
                                 y: nextNumber() + (rel ? current.y : 0))
                let c2 = CGPoint(x: nextNumber() + (rel ? current.x : 0),
                                 y: nextNumber() + (rel ? current.y : 0))
                let end = CGPoint(x: nextNumber() + (rel ? current.x : 0),
                                  y: nextNumber() + (rel ? current.y : 0))
                path.addCurve(to: end, control1: c1, control2: c2)
                lastCubicControl = c2
                lastQuadControl = nil
                current = end

            case "S", "s":
                let rel = cmd == "s"
                let c1: CGPoint
                if let prev = lastCubicControl {
                    c1 = CGPoint(x: 2 * current.x - prev.x, y: 2 * current.y - prev.y)
                } else {
                    c1 = current
                }
                let c2 = CGPoint(x: nextNumber() + (rel ? current.x : 0),
                                 y: nextNumber() + (rel ? current.y : 0))
                let end = CGPoint(x: nextNumber() + (rel ? current.x : 0),
                                  y: nextNumber() + (rel ? current.y : 0))
                path.addCurve(to: end, control1: c1, control2: c2)
                lastCubicControl = c2
                lastQuadControl = nil
                current = end

            case "Q", "q":
                let rel = cmd == "q"
                let c = CGPoint(x: nextNumber() + (rel ? current.x : 0),
                                y: nextNumber() + (rel ? current.y : 0))
                let end = CGPoint(x: nextNumber() + (rel ? current.x : 0),
                                  y: nextNumber() + (rel ? current.y : 0))
                path.addQuadCurve(to: end, control: c)
                lastQuadControl = c
                lastCubicControl = nil
                current = end

            case "T", "t":
                let rel = cmd == "t"
                let c: CGPoint
                if let prev = lastQuadControl {
                    c = CGPoint(x: 2 * current.x - prev.x, y: 2 * current.y - prev.y)
                } else {
                    c = current
                }
                let end = CGPoint(x: nextNumber() + (rel ? current.x : 0),
                                  y: nextNumber() + (rel ? current.y : 0))
                path.addQuadCurve(to: end, control: c)
                lastQuadControl = c
                lastCubicControl = nil
                current = end

            case "A", "a":
                let rel = cmd == "a"
                let rx = abs(nextNumber())
                let ry = abs(nextNumber())
                let xAxisRotation = nextNumber()
                let largeArc = nextFlag()
                let sweep = nextFlag()
                let end = CGPoint(x: nextNumber() + (rel ? current.x : 0),
                                  y: nextNumber() + (rel ? current.y : 0))
                addArc(
                    to: path,
                    from: current,
                    to: end,
                    rx: rx,
                    ry: ry,
                    xAxisRotationDegrees: xAxisRotation,
                    largeArc: largeArc,
                    sweep: sweep
                )
                current = end
                lastCubicControl = nil
                lastQuadControl = nil

            case "Z", "z":
                path.closeSubpath()
                current = subpathStart
                lastCubicControl = nil
                lastQuadControl = nil
                activeCommand = nil

            default:
                break
            }

            // If we hit a non-number token next, clear activeCommand only when the loop consumes it.
            if activeCommand != nil && !hasNumber() && index < tokens.count && tokens[index].command == nil {
                break
            }
        }

        return path
    }

    private struct Token {
        let command: Character?
        let number: Double?
    }

    private static func tokenize(_ d: String) -> [Token] {
        var tokens: [Token] = []
        let chars = Array(d)
        let n = chars.count
        var i = 0
        var lastCmd: Character?
        var arcArgIndex = 0

        while i < n {
            let c = chars[i]
            if c.isWhitespace || c == "," {
                i += 1
                continue
            }

            if c.isLetter && c != "e" && c != "E" {
                tokens.append(Token(command: c, number: nil))
                lastCmd = c
                arcArgIndex = 0
                i += 1
                continue
            }

            // SVG arc flags (3rd and 4th arguments of A/a) can be concatenated as 0/1 without separators.
            if (lastCmd == "A" || lastCmd == "a") && (arcArgIndex % 7 == 3 || arcArgIndex % 7 == 4) {
                if c == "0" || c == "1" {
                    tokens.append(Token(command: nil, number: c == "1" ? 1 : 0))
                    arcArgIndex += 1
                    i += 1
                    continue
                }
            }

            let start = i
            if chars[i] == "+" || chars[i] == "-" {
                i += 1
            }
            var hasDot = false
            while i < n {
                let ch = chars[i]
                if ch.isNumber {
                    i += 1
                } else if ch == "." && !hasDot {
                    hasDot = true
                    i += 1
                } else {
                    break
                }
            }
            if i < n && (chars[i] == "e" || chars[i] == "E") {
                i += 1
                if i < n && (chars[i] == "+" || chars[i] == "-") {
                    i += 1
                }
                while i < n && chars[i].isNumber {
                    i += 1
                }
            }

            if i > start, let num = Double(String(chars[start..<i])) {
                tokens.append(Token(command: nil, number: num))
                if lastCmd == "A" || lastCmd == "a" {
                    arcArgIndex += 1
                }
            } else {
                i += 1
            }
        }
        return tokens
    }

    /// Converts an SVG elliptical arc to cubic Bezier segments per SVG 1.1 F.6.5–F.6.6.
    private static func addArc(
        to path: CGMutablePath,
        from p1: CGPoint,
        to p2: CGPoint,
        rx rawRx: CGFloat,
        ry rawRy: CGFloat,
        xAxisRotationDegrees: CGFloat,
        largeArc: Bool,
        sweep: Bool
    ) {
        if p1 == p2 { return }
        if rawRx == 0 || rawRy == 0 {
            path.addLine(to: p2)
            return
        }

        let phi = xAxisRotationDegrees * .pi / 180.0
        let cosPhi = cos(phi)
        let sinPhi = sin(phi)

        let dx2 = (p1.x - p2.x) / 2.0
        let dy2 = (p1.y - p2.y) / 2.0
        let x1p = cosPhi * dx2 + sinPhi * dy2
        let y1p = -sinPhi * dx2 + cosPhi * dy2

        var rx = rawRx
        var ry = rawRy
        let lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
        if lambda > 1.0 {
            let scale = sqrt(lambda)
            rx *= scale
            ry *= scale
        }

        let rx2 = rx * rx
        let ry2 = ry * ry
        let x1p2 = x1p * x1p
        let y1p2 = y1p * y1p

        let num = max(0, rx2 * ry2 - rx2 * y1p2 - ry2 * x1p2)
        let den = rx2 * y1p2 + ry2 * x1p2
        let factor = (largeArc == sweep ? -1.0 : 1.0) * (den == 0 ? 0 : sqrt(num / den))

        let cxp = factor * (rx * y1p / ry)
        let cyp = factor * (-ry * x1p / rx)

        let cx = cosPhi * cxp - sinPhi * cyp + (p1.x + p2.x) / 2.0
        let cy = sinPhi * cxp + cosPhi * cyp + (p1.y + p2.y) / 2.0

        func vectorAngle(ux: CGFloat, uy: CGFloat, vx: CGFloat, vy: CGFloat) -> CGFloat {
            let dot = ux * vx + uy * vy
            let len = sqrt((ux * ux + uy * uy) * (vx * vx + vy * vy))
            guard len > 0 else { return 0 }
            let clamped = max(-1.0, min(1.0, dot / len))
            let sign: CGFloat = (ux * vy - uy * vx) < 0 ? -1.0 : 1.0
            return sign * acos(clamped)
        }

        let ux = (x1p - cxp) / rx
        let uy = (y1p - cyp) / ry
        let vx = (-x1p - cxp) / rx
        let vy = (-y1p - cyp) / ry

        let theta1 = vectorAngle(ux: 1, uy: 0, vx: ux, vy: uy)
        var dTheta = vectorAngle(ux: ux, uy: uy, vx: vx, vy: vy)
        if !sweep && dTheta > 0 {
            dTheta -= 2 * .pi
        } else if sweep && dTheta < 0 {
            dTheta += 2 * .pi
        }

        let segments = max(1, Int(ceil(abs(dTheta) / (.pi / 2.0))))
        let delta = dTheta / CGFloat(segments)
        let alpha = (4.0 / 3.0) * tan(delta / 4.0)

        for seg in 0..<segments {
            let t1 = theta1 + CGFloat(seg) * delta
            let t2 = t1 + delta

            let cos1 = cos(t1), sin1 = sin(t1)
            let cos2 = cos(t2), sin2 = sin(t2)

            let e1x = cos1 - alpha * sin1
            let e1y = sin1 + alpha * cos1
            let e2x = cos2 + alpha * sin2
            let e2y = sin2 - alpha * cos2

            func mapPoint(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(
                    x: cosPhi * (rx * x) - sinPhi * (ry * y) + cx,
                    y: sinPhi * (rx * x) + cosPhi * (ry * y) + cy
                )
            }

            let cp1 = mapPoint(e1x, e1y)
            let cp2 = mapPoint(e2x, e2y)
            let endPt = mapPoint(cos2, sin2)
            path.addCurve(to: endPt, control1: cp1, control2: cp2)
        }
    }
}

/// Renders authentic Kubai line icons into crisp Retina `NSImage`s and SwiftUI `Image`s.
enum KubaiIcon {
    /// Renders an icon as a crisp vector-backed `NSImage`.
    /// When `tint` is nil, `isTemplate` is `true` so AppKit automatically adapts it to light/dark/active states.
    static func image(
        _ name: KubaiIconName,
        size: CGFloat = 17,
        strokeWidth: CGFloat = 1.75,
        tint: NSColor? = nil
    ) -> NSImage {
        struct ParsedCutout {
            let path: CGPath
            let isStroked: Bool
            let isFilled: Bool
            let strokeWidth: CGFloat
        }
        struct ParsedPrimitive {
            let path: CGPath
            let isStroked: Bool
            let isFilled: Bool
            let strokeWidthMultiplier: CGFloat
            let scaleAroundCenter: CGFloat
            let maskCutouts: [ParsedCutout]
        }

        let parsed = name.primitives.map { prim in
            ParsedPrimitive(
                path: SVGPathParser.parse(prim.pathData),
                isStroked: prim.isStroked,
                isFilled: prim.isFilled,
                strokeWidthMultiplier: prim.strokeWidthMultiplier,
                scaleAroundCenter: prim.scaleAroundCenter,
                maskCutouts: prim.maskCutouts.map { cutout in
                    ParsedCutout(
                        path: SVGPathParser.parse(cutout.pathData),
                        isStroked: cutout.isStroked,
                        isFilled: cutout.isFilled,
                        strokeWidth: cutout.strokeWidth
                    )
                }
            )
        }

        let img = NSImage(size: NSSize(width: size, height: size), flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.saveGState()

            let scale = min(rect.width, rect.height) / 24.0
            ctx.translateBy(x: rect.minX, y: rect.minY)
            ctx.scaleBy(x: scale, y: scale)

            let color = tint ?? NSColor.labelColor
            ctx.setStrokeColor(color.cgColor)
            ctx.setFillColor(color.cgColor)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)

            func drawShape(_ path: CGPath, isStroked: Bool, isFilled: Bool, lineWidth: CGFloat) {
                ctx.setLineWidth(lineWidth)
                ctx.addPath(path)
                if isFilled && isStroked {
                    ctx.drawPath(using: .fillStroke)
                } else if isFilled {
                    ctx.fillPath()
                } else if isStroked {
                    ctx.strokePath()
                }
            }

            for prim in parsed {
                let hasCutouts = !prim.maskCutouts.isEmpty
                if hasCutouts {
                    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
                }

                ctx.saveGState()
                if prim.scaleAroundCenter != 1.0 {
                    ctx.translateBy(x: 12, y: 12)
                    ctx.scaleBy(x: prim.scaleAroundCenter, y: prim.scaleAroundCenter)
                    ctx.translateBy(x: -12, y: -12)
                }
                drawShape(
                    prim.path,
                    isStroked: prim.isStroked,
                    isFilled: prim.isFilled,
                    lineWidth: strokeWidth * prim.strokeWidthMultiplier
                )
                ctx.restoreGState()

                if hasCutouts {
                    ctx.saveGState()
                    ctx.setBlendMode(.clear)
                    let cutoutScale = strokeWidth / 1.75
                    for cutout in prim.maskCutouts {
                        drawShape(
                            cutout.path,
                            isStroked: cutout.isStroked,
                            isFilled: cutout.isFilled,
                            lineWidth: cutout.strokeWidth * cutoutScale
                        )
                    }
                    ctx.restoreGState()
                    ctx.endTransparencyLayer()
                }
            }

            ctx.restoreGState()
            return true
        }
        img.isTemplate = (tint == nil)
        return img
    }
}

struct KubaiIconView: View {
    let name: KubaiIconName
    var size: CGFloat = 16
    var strokeWidth: CGFloat = 1.75

    var body: some View {
        Image(nsImage: KubaiIcon.image(name, size: size, strokeWidth: strokeWidth))
            .renderingMode(.template)
            .resizable()
            .frame(width: size, height: size)
    }
}
