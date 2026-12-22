// From the project root, run 'swift Scripts/Icon.swift' to regenerate the app icon.
import AppKit

private let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

private func color(_ rgb: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(rgb >> 16) / 255,
            green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: alpha)
}

// A superellipse with a continuous tangent along the straight sections.
private func squircle(_ radius: CGFloat) -> CGPath {
    func shape(_ t: CGFloat) -> CGFloat { copysign(pow(abs(t), 0.4), t) }
    let path = CGMutablePath()
    path.addLines(between: (0..<256).map { index in
        let t = CGFloat(index) * .pi / 128
        return CGPoint(x: radius * shape(cos(t)), y: radius * shape(sin(t)))
    })
    path.closeSubpath()
    return path
}

private func render(_ pixels: Int) -> CGImage {
    let g = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                      bytesPerRow: 0, space: sRGB,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let size = CGFloat(pixels)
    g.translateBy(x: size / 2, y: size / 2)

    let r = (size * 0.414).rounded()
    let body = squircle(r)
    g.saveGState()
    g.setShadow(offset: CGSize(width: 0, height: -size * 0.012),
                blur: size * 0.026, color: color(0x07232C, 0.29))
    g.addPath(body)
    g.setFillColor(color(0x123D46))
    g.fillPath()
    g.restoreGState()

    g.saveGState()
    g.addPath(body)
    g.clip()
    let gradient = CGGradient(colorsSpace: sRGB, colors: [color(0x1D5059),
                              color(0x123D46), color(0x0B303A)] as CFArray, locations: nil)!
    g.drawLinearGradient(gradient, start: CGPoint(x: -r * 0.2, y: r),
                         end: CGPoint(x: r * 0.2, y: -r),
                         options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    g.addPath(body)
    g.setStrokeColor(color(0xE9FFFD, 0.18))
    g.setLineWidth(size * 0.006)
    g.strokePath()
    g.restoreGState()

    // Five thick rhombs meet at the centre. Each remaining sector between
    // two tips is a thin rhomb. The inner-to-outer radius ratio is 1/φ.
    let phi = (1 + CGFloat(5).squareRoot()) / 2
    let radius = r * 0.781
    func vertex(_ index: Int, _ length: CGFloat) -> CGPoint {
        let t = CGFloat(index) * .pi / 5
        return CGPoint(x: -length * sin(t), y: length * cos(t))
    }
    let border = CGMutablePath(), thick = CGMutablePath(), seams = CGMutablePath()
    border.addLines(between: (0..<10).map { vertex($0, radius) })
    border.closeSubpath()
    for i in stride(from: 0, to: 10, by: 2) {
        let left = vertex(i - 1, radius / phi)
        let tip = vertex(i, radius)
        let right = vertex(i + 1, radius / phi)
        thick.addLines(between: [.zero, left, tip, right])
        thick.closeSubpath()
        seams.addLines(between: [.zero, left, tip, right])
    }
    g.saveGState()
    g.setShadow(offset: CGSize(width: 0, height: -size * 0.005),
                blur: size * 0.012, color: color(0x031F24, 0.38))
    g.setFillColor(color(0x52B6B0))
    g.addPath(border)
    g.fillPath()
    g.restoreGState()
    g.setFillColor(color(0xF9B85B))
    g.addPath(thick)
    g.fillPath()

    // Keep hairlines legible even in a 16 px Finder listing.
    g.setLineJoin(.round)
    g.setLineWidth(max(0.68, size * 0.012))
    g.setStrokeColor(color(0x123D46))
    g.addPath(seams)
    g.strokePath()
    g.setLineWidth(max(0.66, size * 0.011))
    g.setStrokeColor(color(0xFFF7E7))
    g.addPath(border)
    g.strokePath()
    return g.makeImage()!
}

private func generate() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    let fm = FileManager.default
    let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let input = folder.appendingPathComponent("Penrose.iconset")
    let output = folder.appendingPathComponent("Penrose.icns")
    try fm.createDirectory(at: input, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: folder) }
    for points in [16, 32, 128, 256, 512] {
        for multiplier in 1...2 {
            let rep = NSBitmapImageRep(cgImage: render(points * multiplier))
            rep.size = NSSize(width: points, height: points)
            let suffix = multiplier == 1 ? "" : "@2x"
            let name = "icon_\(points)x\(points)\(suffix).png"
            try rep.representation(using: .png, properties: [:])!.write(to: input.appendingPathComponent(name))
        }
    }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    process.arguments = ["--convert", "icns", "--output", output.path, input.path]
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0, NSImage(contentsOf: output)?.isValid == true else {
        throw CocoaError(.fileReadCorruptFile)
    }
    let resources = root.appendingPathComponent("Resources")
    try fm.createDirectory(at: resources, withIntermediateDirectories: true)
    try Data(contentsOf: output).write(to: resources.appendingPathComponent("Penrose.icns"), options: .atomic)
}

try generate()
