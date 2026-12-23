import AppKit
import PenroseCore

/// A tightly cropped figure of the whole board, independent of viewport,
/// cursor and tool state. The surrounding page is left transparent.
enum FigureExporter {
    enum Format { case pdf, svg }

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    static func data(_ tiles: [Tile], format: Format, marks: Bool, bars: Bool, style: TileStyle, refined: Bool = true,
                     redBars: Bool = true, blueBars: Bool = true) throws -> Data {
        guard let first = tiles.first else { throw Failure("Place some tiles before exporting.") }
        // Translate on the lattice before projecting to avoid losing small
        // differences for a patch built far from the original board origin.
        let shift = Vertex.zero(order: first.origin.order) - first.origin
        let local = tiles.map { $0.translated(by: shift) }
        let rotation = CGAffineTransform(rotationAngle: first.kind.family.angle)
        var box = CGRect.null
        for tile in local {
            for vertex in tile.vertices {
                box = box.union(CGRect(origin: vertex.point.applying(rotation), size: .zero))
            }
        }

        // Use the canvas's 100% stroke proportions at every size. Shrink
        // unusually large boards uniformly to stay within PDF page limits.
        let unit: CGFloat = 100
        let scale = min(unit, 12_000 / max(box.width, box.height))
        let page = CGRect(x: 0, y: 0, width: ceil(box.width * scale + 24),
                          height: ceil(box.height * scale + 24))
        let transform = CGAffineTransform(translationX: page.midX - scale * box.midX,
                                          y: page.midY - scale * box.midY)
            .scaledBy(x: scale, y: scale)
            .rotated(by: first.kind.family.angle)
        let layers = TileArt.layers(local, scale: unit, marks: marks, bars: bars,
                                    style: style, defects: Patch(local), refined: refined,
                                    redBars: redBars, blueBars: blueBars)
        switch format {
        case .pdf: return try pdf(layers, page: page, transform: transform)
        case .svg: return svg(layers, page: page, transform: transform, scale: scale)
        }
    }

    private static func pdf(_ layers: [TileArt.Layer], page: CGRect, transform: CGAffineTransform) throws -> Data {
        let output = NSMutableData()
        var bounds = page
        let info = [kCGPDFContextCreator: "Penrose", kCGPDFContextTitle: "Penrose patch"] as CFDictionary
        guard let consumer = CGDataConsumer(data: output),
              let context = CGContext(consumer: consumer, mediaBox: &bounds, info) else {
            throw Failure("Couldn’t create the PDF page.")
        }
        context.beginPDFPage(nil)
        context.concatenate(transform)
        for layer in layers { layer.paint(in: context) }
        context.endPDFPage()
        context.closePDF()
        return output as Data
    }

    private static func svg(_ layers: [TileArt.Layer], page: CGRect,
                            transform: CGAffineTransform, scale: CGFloat) -> Data {
        let w = Int(page.width), h = Int(page.height)
        var xml = """
        <svg xmlns="http://www.w3.org/2000/svg" width="\(w)pt" height="\(h)pt" viewBox="0 0 \(w) \(h)">
          <title>Penrose patch</title>

        """
        // Locale-independent decimals. Retain extra precision for very large
        // patches where a single edge occupies only a fraction of a point.
        func number(_ x: CGFloat) -> String {
            let value = scale < 1 ? x : (x * 1_000_000).rounded() / 1_000_000
            return String(Double(value))
        }
        func point(_ p: CGPoint) -> String {
            let q = p.applying(transform)
            return number(q.x) + " " + number(page.height - q.y)
        }

        for layer in layers {
            let color = hex(layer.color)
            xml += "  <path id=\"\(layer.id)\" "
            if let width = layer.stroke {
                let join = layer.join == .round ? "round" : "miter"
                xml += "fill=\"none\" stroke=\"\(color)\" stroke-width=\"\(number(width * scale))\" "
                xml += "stroke-linecap=\"round\" stroke-linejoin=\"\(join)\" stroke-miterlimit=\"10\" "
            } else {
                xml += "fill=\"\(color)\" "
            }
            xml += "d=\""
            layer.path.applyWithBlock { ref in
                let e = ref.pointee, p = e.points
                switch e.type {
                case .moveToPoint: xml += "M" + point(p[0])
                case .addLineToPoint: xml += "L" + point(p[0])
                case .addQuadCurveToPoint: xml += "Q" + point(p[0]) + " " + point(p[1])
                case .addCurveToPoint: xml += "C" + point(p[0]) + " " + point(p[1]) + " " + point(p[2])
                case .closeSubpath: xml += "Z"
                @unknown default: break
                }
            }
            xml += "\"/>\n"
        }
        xml += "</svg>\n"
        return Data(xml.utf8)
    }

    private static func hex(_ color: NSColor) -> String {
        let c = color.usingColorSpace(.sRGB) ?? .black
        func byte(_ x: CGFloat) -> Int { Int((min(1, max(0, x)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(c.redComponent), byte(c.greenComponent), byte(c.blueComponent))
    }
}
