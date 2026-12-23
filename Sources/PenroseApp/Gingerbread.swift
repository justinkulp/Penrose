import CoreGraphics
import Foundation

/// A screen-sized repeat, like the normal tabletop dots. Pan the paper
/// with the board, but leave the piping the same width at every zoom.
enum Gingerbread {
    private static let repeatSize = CGSize(width: 360, height: 264)
    private static let biscuit = CGColor(srgbRed: 0.86, green: 0.61, blue: 0.36, alpha: 1)

    static func draw(in context: CGContext, bounds: CGRect, anchor: CGPoint) {
        context.saveGState()
        defer { context.restoreGState() }
        // Keep the pattern quieter than the holly, even on small thin rhombs.
        context.setFillColor(CGColor(srgbRed: 1, green: 0.973, blue: 0.925, alpha: 1))
        context.fill(bounds)
        context.setAlpha(0.34)
        guard let paper else {
            context.setFillColor(biscuit)
            context.fill(bounds)
            return
        }
        context.clip(to: bounds)
        context.translateBy(x: anchor.x.truncatingRemainder(dividingBy: repeatSize.width),
                            y: anchor.y.truncatingRemainder(dividingBy: repeatSize.height))
        context.draw(paper, in: CGRect(origin: .zero, size: repeatSize), byTiling: true)
    }

    // Bake the whole repeat once at Retina resolution, including the crumbs.
    private static let paper: CGImage? = {
        let size = repeatSize
        guard let rgb = CGColorSpace(name: CGColorSpace.sRGB),
              let c = CGContext(data: nil, width: Int(size.width) * 2, height: Int(size.height) * 2,
                                bitsPerComponent: 8, bytesPerRow: 0, space: rgb,
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.scaleBy(x: 2, y: 2)
        c.setFillColor(biscuit)
        c.fill(CGRect(origin: .zero, size: size))

        var seed: UInt32 = 2412
        func sample() -> CGFloat {
            seed = seed &* 1664525 &+ 1013904223
            return CGFloat(seed >> 8) / 16777216
        }
        func bead(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
            c.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
        }
        for tint in [CGColor(srgbRed: 0.47, green: 0.23, blue: 0.08, alpha: 0.085),
                     CGColor(srgbRed: 1, green: 0.89, blue: 0.62, alpha: 0.12)] {
            c.setFillColor(tint)
            for _ in 0..<3000 {
                bead(sample() * size.width, sample() * size.height, 0.2 + 0.6 * sample())
            }
        }

        let icing = CGColor(srgbRed: 1, green: 0.96, blue: 0.82, alpha: 0.53)
        c.setFillColor(icing)
        c.setStrokeColor(icing)
        c.setLineJoin(.round)
        c.setLineCap(.round)
        c.setLineWidth(1.6)
        func stamp(_ x: CGFloat, _ y: CGFloat, _ tilt: CGFloat, _ draw: () -> Void) {
            c.saveGState()
            c.translateBy(x: x, y: y)
            c.rotate(by: tilt)
            draw()
            c.restoreGState()
        }

        func cookie() {
            // Mirror a piped half-figure, including the wrist and ankle frills.
            let half = CGMutablePath()
            half.move(to: CGPoint(x: 0, y: 22))
            half.addCurve(to: CGPoint(x: 5.4, y: 7.6), control1: CGPoint(x: 8, y: 22),
                          control2: CGPoint(x: 11.6, y: 12.5))
            half.addLine(to: CGPoint(x: 13, y: 9.5))
            half.addCurve(to: CGPoint(x: 16, y: 0.5), control1: CGPoint(x: 20, y: 11.5),
                          control2: CGPoint(x: 22, y: 2.5))
            half.addLine(to: CGPoint(x: 8, y: -1.6))
            half.addQuadCurve(to: CGPoint(x: 9, y: -7), control: CGPoint(x: 7.5, y: -4))
            half.addLine(to: CGPoint(x: 13, y: -14))
            half.addCurve(to: CGPoint(x: 4, y: -19), control1: CGPoint(x: 17, y: -21),
                          control2: CGPoint(x: 8, y: -25))
            half.addLine(to: CGPoint(x: 0, y: -12))
            half.addLines(between: [CGPoint(x: 12, y: 7.4), CGPoint(x: 11.4, y: 5),
                                    CGPoint(x: 13, y: 3.1)])
            half.addLines(between: [CGPoint(x: 6, y: -15.5), CGPoint(x: 7.3, y: -13.5),
                                    CGPoint(x: 10, y: -13.7)])
            let figure = CGMutablePath()
            figure.addPath(half)
            figure.addPath(half, transform: CGAffineTransform(scaleX: -1, y: 1))
            c.addPath(figure)
            c.move(to: CGPoint(x: -3, y: 12.3))
            c.addQuadCurve(to: CGPoint(x: 3, y: 12.3), control: CGPoint(x: 0, y: 9))
            c.strokePath()
            for x: CGFloat in [-2.9, 2.9] { bead(x, 15.6, 1.05) }
            for y: CGFloat in [3, -2, -7] { bead(0, y, 1.35) }
        }

        func flake() {
            for _ in 0..<6 {
                c.move(to: .zero)
                c.addLine(to: CGPoint(x: 0, y: 16))
                c.move(to: CGPoint(x: -4, y: 13))
                c.addLine(to: CGPoint(x: 0, y: 9))
                c.addLine(to: CGPoint(x: 4, y: 13))
                c.move(to: CGPoint(x: 0, y: 5))
                c.addLine(to: CGPoint(x: 5 * sin(CGFloat.pi / 3), y: 2.5))
                c.rotate(by: .pi / 3)
            }
            c.strokePath()
        }

        func star() {
            for i in 0..<10 {
                let a = CGFloat(i) * .pi / 5
                let r: CGFloat = i.isMultiple(of: 2) ? 13 : 6.5
                let p = CGPoint(x: r * sin(a), y: r * cos(a))
                if i == 0 { c.move(to: p) } else { c.addLine(to: p) }
            }
            c.closePath()
            c.strokePath()
            bead(0, 0, 1.7)
        }

        stamp(54, 61, -0.28, cookie)
        stamp(234, 195, 0.23, cookie)
        stamp(143, 164, 0.14, flake)
        stamp(316, 91, -0.22, flake)
        stamp(192, 55, -0.17, star)
        stamp(41, 201, 0.25, star)
        for p in [CGPoint(x: 113, y: 29), CGPoint(x: 64, y: 132), CGPoint(x: 224, y: 120),
                  CGPoint(x: 145, y: 228), CGPoint(x: 305, y: 183), CGPoint(x: 275, y: 34)] {
            bead(p.x, p.y, 1.65)
            bead(p.x + 6, p.y + 4, 1.15)
            bead(p.x + 7, p.y - 3, 0.85)
        }
        return c.makeImage()
    }()
}
