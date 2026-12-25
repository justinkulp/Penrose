import AppKit
import PenroseCore

/// One stamp at one orientation. Only the position changes between pointer events.
@MainActor final class StampArtwork {
    private struct Frame: Equatable {
        let scale, pixelsPerUnit, angle: CGFloat
        let style: TileStyle
        let marks, bars, redBars, blueBars, refined, cheer, allowed: Bool
        let verdict: Verdict
        let outline: NSColor
        // Re-rasterize at an exact socket to match the subpixel phase of its neighbors.
        let snappedOrigin: Vertex?
    }

    private var cache: (frame: Frame, offset: CGPoint, image: CGImage)?
    private var relativeBounds = CGRect.null

    func draw(_ drop: PatchStamp.Placement, in c: CGContext, scale: CGFloat, angle: CGFloat,
              style: TileStyle, flags: Workspace, grid: [AmmannGrid.Decoration]?,
              cheer: Bool, allowed: Bool, good: NSColor, red: NSColor) {
        guard let first = drop.tiles.first, scale > 0 else { return }
        let outline = drop.verdict == .legal ? good : red
        func paint(_ target: CGContext) {
            target.saveGState()
            defer { target.restoreGState() }
            target.setAlpha(allowed ? 0.56 : 0.26)
            target.beginTransparencyLayer(auxiliaryInfo: nil)
            TileArt.draw(drop.tiles, in: target, scale: scale, marks: flags.marks, bars: flags.bars,
                         style: style, refined: flags.refined, grid: grid, redBars: flags.redBars,
                         blueBars: flags.blueBars, cheer: cheer)
            target.endTransparencyLayer()
            target.setAlpha(1)
            target.setLineCap(.round)
            target.setLineJoin(.round)
            target.setStrokeColor(outline.cgColor)
            target.setLineWidth(1.8 / scale)
            target.setLineDash(phase: 0, lengths: [5 / scale, 3 / scale])
            for tile in drop.tiles {
                target.addPath(tile.path)
                target.strokePath()
            }
        }

        c.saveGState()
        defer { c.restoreGState() }
        let pad = max(0.2, 4 / scale)
        if drop.tiles.count == 1 {
            c.clip(to: first.path.boundingBoxOfPath.insetBy(dx: -pad, dy: -pad))
            paint(c)
            return
        }

        // The incoming context already includes the board rotation. Bake that
        // rotation into the image so the final blit follows the pixel axes.
        c.rotate(by: -angle)
        let rotation = CGAffineTransform(rotationAngle: angle)
        let anchor = first.origin.point.applying(rotation)
        let device = c.userSpaceToDeviceSpaceTransform
        let pixelsPerUnit = hypot(device.a, device.b)
        let frame = Frame(scale: scale, pixelsPerUnit: pixelsPerUnit, angle: angle, style: style,
                          marks: flags.marks, bars: flags.bars, redBars: flags.redBars, blueBars: flags.blueBars,
                          refined: flags.refined, cheer: cheer, allowed: allowed, verdict: drop.verdict,
                          outline: outline, snappedOrigin: drop.snapped || grid != nil ? first.origin : nil)
        if cache?.frame != frame {
            cache = nil
            if relativeBounds.isNull {
                for tile in drop.tiles {
                    for vertex in tile.vertices {
                        let p = vertex.point.applying(rotation) - anchor
                        relativeBounds = relativeBounds.union(CGRect(origin: p, size: .zero))
                    }
                }
            }
            let box = relativeBounds.offsetBy(dx: anchor.x, dy: anchor.y).insetBy(dx: -pad, dy: -pad)
            let pixels = c.convertToDeviceSpace(box).integral
            let rect = c.convertToUserSpace(pixels)
            // Widely separated tiles can span a bitmap much larger than the window.
            if pixels.width > 0, pixels.height > 0, pixels.width * pixels.height <= 8_000_000,
               pixels.width <= 16_384, pixels.height <= 16_384,
               let rgb = CGColorSpace(name: CGColorSpace.sRGB),
               let bitmap = CGContext(data: nil, width: Int(pixels.width), height: Int(pixels.height),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: rgb,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
                bitmap.scaleBy(x: pixelsPerUnit, y: pixelsPerUnit)
                bitmap.translateBy(x: -rect.minX, y: -rect.minY)
                bitmap.rotate(by: angle)
                paint(bitmap)
                if let image = bitmap.makeImage() { cache = (frame, rect.origin - anchor, image) }
            }
            if cache == nil {
                let visible = box.intersection(c.boundingBoxOfClipPath)
                guard !visible.isEmpty else { return }
                c.clip(to: visible)
                c.rotate(by: angle)
                paint(c)
                return
            }
        }
        guard let cache else { return }
        let p = c.convertToDeviceSpace(anchor + cache.offset)
        let origin = c.convertToUserSpace(CGPoint(x: p.x.rounded(), y: p.y.rounded()))
        c.interpolationQuality = .none
        c.draw(cache.image, in: CGRect(x: origin.x, y: origin.y,
                                       width: CGFloat(cache.image.width) / pixelsPerUnit,
                                       height: CGFloat(cache.image.height) / pixelsPerUnit))
    }
}
