import SwiftUI
import PenroseCore

struct Miniature: View {
    let tiles: [Tile]
    var angle: Double = 18
    var normalized = false
    var style = TileStyle()

    var body: some View {
        Canvas { c, size in
            let rotation = CGAffineTransform(rotationAngle: angle * .pi / 180)
            let points = tiles.map { $0.vertices.map { $0.point.applying(rotation) } }
            let box = points.joined().reduce(CGRect.null) {
                $0.union(CGRect(origin: $1, size: .zero))
            }
            let factor = normalized ? min(size.width, size.height) / 2.04
                : min((size.width - 2) / box.width, (size.height - 2) / box.height)
            for (i, ring) in points.enumerated() {
                var path = Path()
                path.addLines(ring.map { p in
                    CGPoint(x: size.width / 2 + factor * (p.x - box.midX),
                            y: size.height / 2 - factor * (p.y - box.midY))
                })
                path.closeSubpath()
                c.fill(path, with: .color(Color(nsColor: style.color(tiles[i].kind))))
                c.stroke(path, with: .color(.ink), style: StrokeStyle(lineWidth: size.width < 40 ? 1 : 1.4, lineJoin: .round))
            }
        }
        .accessibilityHidden(true)
    }
}

private struct Segment: View {
    let options: [String]
    let selected: Int
    var active: Color = .pine
    let change: (Int) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                Button { change(i) } label: {
                    Text(options[i]).font(.system(size: 12.5, weight: .semibold))
                        .frame(maxWidth: .infinity).frame(height: 29)
                        .foregroundStyle(i == selected ? active : .quiet)
                        .background {
                            if i == selected {
                                RoundedRectangle(cornerRadius: 6).fill(.white)
                                    .shadow(color: Color.black.opacity(0.12), radius: 1.5, y: 0.7)
                            }
                        }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(i == selected ? .isSelected : [])
            }
        }.padding(3).background(Color.ink.opacity(0.065), in: RoundedRectangle(cornerRadius: 9))
    }
}

struct Palette: View {
    @ObservedObject var studio: Studio
    private var doc: Workspace { studio.document }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            section("Tiles") {
                Picker("Tile family", selection: Binding(get: { studio.family }, set: { studio.switchTo($0) })) {
                    ForEach(Family.allCases, id: \.self) { family in
                        Text(family.title).tag(family)
                    }
                }.labelsHidden().pickerStyle(.menu).controlSize(.large)
                    .frame(maxWidth: .infinity).accessibilityLabel("Tile family")
                HStack(spacing: 10) {
                    ForEach(studio.family.kinds, id: \.self) { kind in choice(kind) }
                }
                HStack(spacing: 0) {
                    IconButton("rotate.left", "Rotate left  R") { studio.rotate(1) }
                    Spacer()
                    Text(studio.selected == nil ? "Rotate \(studio.family.degrees)°" : "Rotate tile")
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                    IconButton("rotate.right", "Rotate right  ⇧R") { studio.rotate(-1) }
                }
                .padding(.horizontal, 4)
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.rule))
            }
            rule
            section("Matching") {
                Segment(options: ["Strict", "Defect"], selected: doc.strict ? 0 : 1, active: doc.strict ? .pine : .warning) {
                    studio.set(\.strict, $0 == 0)
                }
                Text(matchingHint)
                    .font(.system(size: 12)).foregroundStyle(Color.quiet)
                    .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            }
            rule
            section("Markings") {
                flag(doc.family == .rhombs ? "Edge arrows" : (doc.family == .kites ? "Vertex marks" : "Vertex stars"), flag: \.marks, key: "M")
                flag(lineTitle, flag: \.bars, key: "A")
                if let grid = studio.displayedGrid, grid.unresolvedCount > 0 {
                    Label("No grid for \(grid.unresolvedCount) tiles", systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(Color.warning)
                        .help("This component does not fit a single projection window. Locally legal moves are still allowed.")
                }
            }
            Spacer(minLength: 10)
            Menu {
                PatchActions(studio: studio)
            } label: {
                Label("Patch tools", systemImage: "square.on.square.dashed")
                    .font(.system(size: 13, weight: .semibold)).frame(maxWidth: .infinity, alignment: .leading)
            }
            .menuStyle(.borderlessButton)
            .padding(.horizontal, 11).frame(height: 33)
            .background(Color.mist, in: RoundedRectangle(cornerRadius: 8))
            .padding(.bottom, 16)
            summary
        }
        .padding(.horizontal, 19).padding(.vertical, 20)
    }

    private var matchingHint: String {
        if !doc.strict { return "Conflicts are allowed and highlighted in red." }
        return doc.family.isPenrose ? "New tiles must match every contact." : "Each corner must fit an allowed vertex star."
    }

    private var rule: some View { Color.rule.frame(height: 1).padding(.vertical, 15) }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(title).font(.system(size: 14, weight: .semibold))
            content()
        }
    }

    private func choice(_ kind: Kind) -> some View {
        let active = studio.brush == kind && studio.tool == .place
        let number = String((studio.family.kinds.firstIndex(of: kind) ?? 0) + 1)
        return Button { studio.choose(kind) } label: {
            VStack(spacing: 3) {
                Miniature(tiles: [Tile(kind, turn: active ? studio.turn : kind.initialTurn)], angle: studio.family.isPenrose ? 18 : 0, normalized: true, style: studio.preferences.style)
                    .frame(height: 72).padding(.horizontal, studio.family == .socolar ? 6 : 0)
                Text(kind.title).font(.system(size: 12.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.83)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 6).padding(.bottom, 10)
            .background(active ? Color.mist : .white, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10)
                .strokeBorder(active ? Color.pine : Color.rule, lineWidth: active ? 1.8 : 1))
            .overlay(alignment: .topLeading) {
                Text(number).font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(active ? Color.pine : Color.quiet).padding(8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel("Choose \(kind.title)")
        .accessibilityAddTraits(active ? .isSelected : [])
        .help("Choose \(kind.title)  \(number)")
    }

    private var alternative: String { doc.family == .octagonal ? "Square diagonals" : "Edge directions" }
    private var lineTitle: String {
        doc.refined || doc.family.isPenrose ? "Ammann lines" : alternative
    }

    private var lineMenu: some View {
        Menu {
            Picker("Line pattern", selection: Binding(get: { doc.refined }, set: { value in
                studio.set(\.refined, value)
                if !doc.bars { studio.set(\.bars, true) }
            })) {
                Text("Ammann lines · Boyle–Steinhardt A1").tag(true)
                Text(alternative).tag(false)
            }.pickerStyle(.inline)
        } label: {
            Text(lineTitle).font(.system(size: 13))
        }
        .menuStyle(.borderlessButton).fixedSize()
        .help("Choose the Boyle–Steinhardt A1 grid or " + alternative.lowercased())
    }

    private func flag(_ title: String, flag: WritableKeyPath<Workspace, Bool>, key: String) -> some View {
        HStack(spacing: 7) {
            if key == "A" && (doc.family == .octagonal || doc.family == .socolar) {
                lineMenu
            } else {
                Text(title).font(.system(size: 13))
            }
            Spacer()
            Text(key).font(.system(size: 10, weight: .medium))
                .foregroundStyle(Color.quiet).frame(width: 17, height: 17)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.rule))
            Toggle(title, isOn: Binding(get: { doc[keyPath: flag] }, set: { studio.set(flag, $0) }))
                .toggleStyle(.switch).labelsHidden().controlSize(.small)
        }
        .contentShape(Rectangle())
    }

    private var summary: some View {
        let n = studio.tiles.count
        let conflicts = !studio.patch.mismatchedEdges.isEmpty || !studio.patch.mismatchedVertices.isEmpty
        return VStack(spacing: 13) {
            HStack(spacing: 7) {
                Text(n == 1 ? "1 tile" : "\(n) tiles")
                    .font(.system(size: 13, weight: .semibold)).monospacedDigit()
                Spacer()
                if n > 0 {
                    Label(conflicts ? "Defects" : "All matched",
                          systemImage: conflicts ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(conflicts ? Color.warning : Color.pine)
                    .help("Checks contacts within this patch only")
                }
            }
            HStack(spacing: 10) {
                Menu {
                    ForEach(Example.choices(studio.family), id: \.self) { example in
                        Button(example.rawValue) { studio.start(example) }
                    }
                } label: {
                    Label("Examples", systemImage: "square.grid.2x2")
                        .font(.system(size: 13, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .menuStyle(.borderlessButton)
                .padding(.horizontal, 10).frame(height: 32)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rule).allowsHitTesting(false))
                IconButton("trash", "Clear this board  ⌘N") { studio.start(nil) }
                    .frame(width: 35, height: 32)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rule))
                    .disabled(n == 0)
            }
        }
    }
}
