import SwiftUI

/// Crisp vector note glyphs for 1/1, 1/2, 1/4, 1/8, 1/8T, and 1/16,
/// optically matched to the 46 pt visual height of the 60 pt BPM and Gap numerals.
@MainActor
struct NoteGlyph: View {
    let subdivision: Int
    let scale: CGFloat
    let color: Color

    var body: some View {
        let height = 46 * scale
        let width = glyphWidth * scale
        Canvas { context, size in
            let s = scale
            switch subdivision {
            case -2:
                drawWhole(in: &context, size: size, s: s)
            case -1:
                drawSingleStemmed(in: &context, size: size, s: s, hollow: true)
            case 2:
                drawBeamed(in: &context, size: size, s: s, count: 2, beams: 1, pitch: 26, headW: 15.5, headH: 11.2, topInset: 0)
            case 3:
                let beamCenterX = drawBeamed(in: &context, size: size, s: s, count: 3, beams: 1, pitch: 22, headW: 14.8, headH: 10.8, topInset: 14)
                let label = Text("3")
                    .font(.system(size: 13 * s, weight: .semibold))
                    .foregroundColor(color)
                context.draw(label, at: CGPoint(x: beamCenterX, y: 5 * s), anchor: .center)
            case 4:
                drawBeamed(in: &context, size: size, s: s, count: 4, beams: 2, pitch: 20, headW: 13.8, headH: 10.0, topInset: 0)
            default:
                drawSingleStemmed(in: &context, size: size, s: s, hollow: false)
            }
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }

    private var glyphWidth: CGFloat {
        switch subdivision {
        case -2: return 32
        case -1, 1: return 22
        case 2: return 46
        case 3: return 64
        case 4: return 78
        default: return 22
        }
    }

    private func drawWhole(in context: inout GraphicsContext, size: CGSize, s: CGFloat) {
        let cx = size.width / 2
        let cy = size.height / 2
        var path = Path()
        let outer = CGRect(x: cx - 14.5 * s, y: cy - 10 * s, width: 29 * s, height: 20 * s)
        path.addEllipse(in: outer)
        let inner = CGRect(x: -6.8 * s, y: -5.8 * s, width: 13.6 * s, height: 11.6 * s)
        let transform = CGAffineTransform(translationX: cx, y: cy).rotated(by: 0.52)
        path.addPath(Path(ellipseIn: inner).applying(transform))
        context.fill(path, with: .color(color), style: FillStyle(eoFill: true))
    }

    private func drawSingleStemmed(in context: inout GraphicsContext, size: CGSize, s: CGFloat, hollow: Bool) {
        let headW: CGFloat = hollow ? 16.5 : 16.0
        let headH: CGFloat = hollow ? 11.8 : 11.4
        let stemW: CGFloat = 2.6
        let cx = size.width / 2 - 1 * s
        let cy = size.height - 6.8 * s
        drawNotehead(in: &context, center: CGPoint(x: cx, y: cy), w: headW * s, h: headH * s, hollow: hollow)
        let stemX = cx + (headW / 2 - stemW - 0.3) * s
        let stem = Path(roundedRect: CGRect(x: stemX, y: 0, width: stemW * s, height: cy - 0.8 * s),
                        cornerRadius: (stemW / 2) * s)
        context.fill(stem, with: .color(color))
    }

    @discardableResult
    private func drawBeamed(in context: inout GraphicsContext, size: CGSize, s: CGFloat,
                            count: Int, beams: Int, pitch: CGFloat,
                            headW: CGFloat, headH: CGFloat, topInset: CGFloat) -> CGFloat {
        let stemW: CGFloat = 2.4
        let span = CGFloat(count - 1) * pitch
        let startX = (size.width - span) / 2 - 0.5 * s
        let cy = size.height - (headH * 0.58) * s
        let beamTop = topInset * s
        let beamH: CGFloat = (beams == 2 ? 4.2 : 5.0) * s
        let beamGap: CGFloat = 3.2 * s

        var firstStemX: CGFloat = 0
        var lastStemRight: CGFloat = 0

        for i in 0..<count {
            let cx = startX + CGFloat(i) * pitch * s
            drawNotehead(in: &context, center: CGPoint(x: cx, y: cy), w: headW * s, h: headH * s, hollow: false)
            let stemX = cx + (headW / 2 - stemW - 0.3) * s
            if i == 0 { firstStemX = stemX }
            if i == count - 1 { lastStemRight = stemX + stemW * s }
            let stem = CGRect(x: stemX, y: beamTop, width: stemW * s, height: cy - beamTop - 0.6 * s)
            context.fill(Path(stem), with: .color(color))
        }

        for b in 0..<beams {
            let y = beamTop + CGFloat(b) * (beamH + beamGap)
            let rect = CGRect(x: firstStemX, y: y, width: lastStemRight - firstStemX, height: beamH)
            context.fill(Path(roundedRect: rect, cornerRadius: 0.8 * s), with: .color(color))
        }
        return (firstStemX + lastStemRight) / 2
    }

    private func drawNotehead(in context: inout GraphicsContext, center: CGPoint, w: CGFloat, h: CGFloat, hollow: Bool) {
        let angle: CGFloat = -0.42
        let transform = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: angle)
        var path = Path()
        path.addPath(Path(ellipseIn: CGRect(x: -w / 2, y: -h / 2, width: w, height: h)).applying(transform))
        if hollow {
            let iw = w * 0.72
            let ih = h * 0.44
            path.addPath(Path(ellipseIn: CGRect(x: -iw / 2, y: -ih / 2, width: iw, height: ih)).applying(transform))
            context.fill(path, with: .color(color), style: FillStyle(eoFill: true))
        } else {
            context.fill(path, with: .color(color))
        }
    }
}
