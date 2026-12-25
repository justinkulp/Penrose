#if DEBUG
import AppKit
import PenroseCore

/// At this zoom Quartz can extend an outline across two neighboring rhombs.
@MainActor func checkOctagonalOutlines() {
    let tiles = Example.wheel.tiles(.octagonal)
    let c = CGContext(data: nil, width: 410, height: 386, bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.translateBy(x: 205.5, y: 193.5)
    c.scaleBy(x: 45, y: 45)
    TileArt.draw(tiles, in: c, scale: 45, marks: false, bars: false)
    let pixels = c.data!.assumingMemoryBound(to: UInt32.self)
    func pixel(_ point: CGPoint) -> UInt32 {
        let p = c.convertToDeviceSpace(point)
        return pixels[(c.height - 1 - Int(p.y)) * (c.bytesPerRow / 4) + Int(p.x)]
    }
    // All eight rhombs start at the origin. Both samples are well inside each tile.
    for tile in tiles {
        let fill = pixel(tile.center)
        precondition(fill != 0 && pixel(tile.center * 0.5) == fill, "Ink across an octagonal rhomb")
    }
    print("✓ Ammann–Beenker wheel outlines leave all eight interiors clear")
}
#endif
