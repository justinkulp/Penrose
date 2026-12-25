import SwiftUI
import PenroseCore

struct Miniature: View, Equatable {
    let tiles: [Tile]
    var angle: Double = 18
    var normalized = false
    var style = TileStyle()
    var cheer = false
    var redBars = false
    var blueBars = false
    var edgeMarks = false

    var body: some View {
        Canvas { c, size in
            let rotation = CGAffineTransform(rotationAngle: angle * .pi / 180)
            let points = tiles.map { $0.vertices.map { $0.point.applying(rotation) } }
            let box = points.joined().reduce(CGRect.null) {
                $0.union(CGRect(origin: $1, size: .zero))
            }
            let factor = normalized ? min(size.width, size.height) / 2.04
                : min((size.width - 2) / box.width, (size.height - 2) / box.height)
            if tiles.count == 1, cheer || redBars || blueBars || edgeMarks {
                c.withCGContext { context in
                    context.translateBy(x: size.width / 2, y: size.height / 2)
                    context.scaleBy(x: factor, y: -factor)
                    context.translateBy(x: -box.midX, y: -box.midY)
                    context.concatenate(rotation)
                    TileArt.draw(tiles, in: context, scale: factor, marks: edgeMarks,
                                 bars: redBars || blueBars, style: style,
                                 redBars: redBars, blueBars: blueBars, cheer: cheer)
                }
                return
            }
            // Keep the fills visible in a dense clipboard thumbnail.
            let stroke = min(size.width < 40 ? 1 : 1.4, max(0.25, factor * 0.25))
            for (i, ring) in points.enumerated() {
                var path = Path()
                path.addLines(ring.map { p in
                    CGPoint(x: size.width / 2 + factor * (p.x - box.midX),
                            y: size.height / 2 - factor * (p.y - box.midY))
                })
                path.closeSubpath()
                c.fill(path, with: .color(Color(nsColor: style.color(tiles[i].kind))))
                c.stroke(path, with: .color(.ink), style: StrokeStyle(lineWidth: stroke, lineJoin: .round))
            }
        }
        .accessibilityHidden(true)
    }
}

private struct Segment: View {
    let options: [String]
    let selected: Int
    var active: Color = .pine
    var swatches: [Int: Color] = [:]
    let change: (Int) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                Button { change(i) } label: {
                    VStack(spacing: 2) {
                        Text(options[i]).font(.system(size: 12.5, weight: .semibold))
                        if !swatches.isEmpty {
                            Capsule().fill(swatches[i] ?? .clear).frame(width: 16, height: 2)
                        }
                    }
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
        GeometryReader { frame in
            ScrollViewReader { reader in
                ScrollView {
                    controls.frame(minHeight: frame.size.height)
                }
                .onChange(of: studio.statisticsVisible) { _, expanded in
                    if expanded { reader.scrollTo("statistics", anchor: .bottom) }
                    else { reader.scrollTo("tiles", anchor: .top) }
                }
            }
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 0) {
            section("Tiles", accessory: { examples }) {
                Picker("Tile family", selection: Binding(get: { studio.family }, set: { studio.switchTo($0) })) {
                    ForEach(Family.allCases, id: \.self) { family in
                        Text(family.title).tag(family)
                    }
                }.labelsHidden().pickerStyle(.menu).controlSize(.large)
                    .frame(maxWidth: .infinity).accessibilityLabel("Tile family")
                let kinds = studio.family.kinds
                HStack(spacing: doc.family.isBoyle ? 6 : 10) {
                    ForEach(kinds.prefix(3), id: \.self) { kind in choice(kind) }
                }
                if kinds.count > 3 {
                    HStack(spacing: 6) {
                        ForEach(kinds.dropFirst(3), id: \.self) { kind in choice(kind) }
                    }
                }
                poseControls
            }.id("tiles")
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
            section("Markings", accessory: { AppearanceLink(preferences: studio.preferences, family: doc.family) }) {
                if doc.family.isBoyle {
                    flag(doc.family == .boyleC4 ? "Edge arrows" : "Edge markings", flag: \.marks, key: .marks)
                    lineLayers
                } else {
                    if doc.family == .octagonal {
                        flag("Edge & vertex arrows", flag: \.marks, key: .marks)
                            .help("Fit Ammann’s edge arrows and vertex keys. Strict still checks vertex stars.")
                    } else if doc.family == .socolar {
                        flag("Projection arrows", flag: \.marks, key: .marks)
                            .help("Edges follow the projection. Vertex arrows point to the sink of the dual F4 triangle. Strict still checks vertex stars.")
                    } else {
                        flag(doc.family == .rhombs ? "Edge arrows" : (doc.family == .kites ? "Vertex marks" : "Vertex stars"), flag: \.marks, key: .marks)
                    }
                    flag(lineTitle, flag: \.bars, key: .lines)
                }
                if let grid = studio.fittedGrid, grid.unresolvedCount > 0 {
                    Label("No grid for \(grid.unresolvedCount) tiles", systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(Color.warning)
                        .help("This component does not fit a single projection window. Dots show vertex stars instead. Locally legal moves are still allowed.")
                }
            }
            Spacer(minLength: doc.family.isBoyle ? 6 : 10)
            HStack(spacing: 10) {
                Menu {
                    PatchActions(studio: studio)
                } label: {
                    Label("Patch tools", systemImage: "square.on.square.dashed")
                        .font(.system(size: 13, weight: .semibold))
                }
                .menuStyle(.borderlessButton)
                .padding(.horizontal, 11).frame(maxWidth: .infinity).frame(height: 33)
                .background(Color.mist, in: RoundedRectangle(cornerRadius: 8))
                IconButton("trash", "Clear this board") { studio.start(nil) }
                    .frame(width: 35, height: 32)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rule))
                    .disabled(studio.tiles.isEmpty)
            }
            .padding(.bottom, doc.family.isBoyle ? 10 : 16)
            summary
        }
        .padding(.horizontal, 19).padding(.vertical, doc.family.isBoyle ? 15 : 20)
    }

    private var poseControls: some View {
        let compact = doc.family.isBoyle
        let angle = "\(studio.family.degrees)°"
        return HStack(spacing: 0) {
            rotationButton(left: true)
            Spacer(minLength: 2)
            Text(compact ? angle : (studio.selected == nil ? "Rotate \(angle)" : "Rotate tile"))
                .font(.system(size: 12.5, weight: .medium))
            Spacer(minLength: 2)
            rotationButton(left: false)
            if compact {
                Color.rule.frame(width: 1, height: 19).padding(.horizontal, 3)
                Button(action: studio.flip) {
                    HStack(spacing: 4) {
                        if !studio.preferences.showShortcutLabels {
                            Image(systemName: "arrow.left.and.right")
                        }
                        Text("Flip").fixedSize()
                        shortcut(studio.preferences.controls.label(.flip))
                    }
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 4).frame(height: 26)
                    .background(studio.isFlipped ? Color.mist : .clear, in: RoundedRectangle(cornerRadius: 5))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!studio.canFlip)
                .opacity(studio.canFlip ? 1 : 0.45)
                .accessibilityLabel("Flip")
                .accessibilityAddTraits(studio.isFlipped ? .isSelected : [])
                .help(studio.canFlip ? "Flip markings  \(studio.preferences.controls.label(.flip))" : "This tile has no separate mirror image")
            }
        }
        .padding(.horizontal, 3).frame(height: 32)
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.rule).allowsHitTesting(false))
    }

    private func rotationButton(left: Bool) -> some View {
        let key = left ? studio.preferences.leftKey : studio.preferences.rightKey
        let name = left ? "Rotate left" : "Rotate right"
        return Button { studio.rotate(left ? 1 : -1) } label: {
            HStack(spacing: 4) {
                if !left { shortcut(key) }
                Image(systemName: left ? "rotate.left" : "rotate.right")
                    .font(.system(size: 14, weight: .medium))
                if left { shortcut(key) }
            }
            .padding(.horizontal, 3).frame(minWidth: 31, minHeight: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(name)
        .help("\(name)  \(key)")
    }

    private var matchingHint: String {
        if !doc.strict { return "Conflicts are allowed and highlighted in red." }
        if doc.family.isBoyle { return "Both patterns must match. Snapping tries both faces." }
        return doc.family.isPenrose ? "New tiles must match every contact." : "Each corner must fit an allowed vertex star."
    }

    private var rule: some View { Color.rule.frame(height: 1).padding(.vertical, doc.family.isBoyle ? 10 : 15) }

    private func section<Content: View, Accessory: View>(
        _ title: String, @ViewBuilder accessory: () -> Accessory = { EmptyView() },
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: doc.family.isBoyle ? 8 : 11) {
            HStack {
                Text(title).font(.system(size: 14, weight: .semibold))
                Spacer()
                accessory().font(.system(size: 12, weight: .medium))
                    .buttonStyle(.plain).foregroundStyle(Color.pine)
            }
            content()
        }
    }

    private var examples: some View {
        Menu {
            ForEach(Example.choices(studio.family), id: \.self) { example in
                Button(example.rawValue) { studio.start(example) }
            }
        } label: {
            Label("Examples", systemImage: "square.grid.2x2")
        }
        .menuStyle(.borderlessButton).fixedSize()
        .help("Load a sample patch on this board")
    }

    private func choice(_ kind: Kind) -> some View {
        let active = studio.brush == kind && studio.tool == .place
        let compact = kind.family.isBoyle
        let number = studio.preferences.controls.label(ControlAction.tileKeys[studio.family.kinds.firstIndex(of: kind) ?? 0])
        let name = kind == .f4Dodecagon ? "\(kind.title) (dodecagon)" : kind.title
        return Button { studio.choose(kind) } label: {
            VStack(spacing: 3) {
                Miniature(tiles: [Tile(kind, turn: active ? studio.turn : kind.initialTurn,
                                       mirrored: active && studio.brushMirrored)],
                          angle: studio.family.isPenrose ? 18 : 0, normalized: !compact,
                          style: studio.preferences.style,
                          cheer: kind.family == .rhombs && studio.preferences.cheerEnabled,
                          redBars: compact && studio.document.redBars,
                          blueBars: compact && studio.document.blueBars,
                          edgeMarks: (compact || doc.needsProjection) && studio.document.marks)
                    .equatable()
                    .frame(height: compact ? 34 : 72)
                    .padding(.horizontal, compact ? 10 : (studio.family == .socolar ? 6 : 0))
                Text(kind.title).font(.system(size: compact ? 11.5 : 12.5, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.83)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 6).padding(.bottom, compact ? 5 : 10)
            .background(active ? Color.mist : .white, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10)
                .strokeBorder(active ? Color.pine : Color.rule, lineWidth: active ? 1.8 : 1))
            .overlay(alignment: .topLeading) {
                if studio.preferences.showShortcutLabels {
                    Text(number).font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(active ? Color.pine : Color.quiet).padding(compact ? 4 : 8)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel("Choose \(name)")
        .accessibilityAddTraits(active ? .isSelected : [])
        .help("Choose \(name)  \(number)")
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

    private var lineLayers: some View {
        let style = studio.preferences.style
        let selection = (doc.redBars ? 1 : 0) + (doc.blueBars ? 2 : 0)
        return VStack(spacing: 5) {
            HStack {
                Text("Ammann lines").font(.system(size: 13))
                Spacer()
                shortcut(studio.preferences.controls.label(.lines))
            }
            Segment(options: ["Off", "Red", "Blue", "Both"], selected: selection, swatches: [
                1: style.isMonochrome(doc.family) ? .black : Color(nsColor: style.lineColor(0, for: doc.family)),
                2: style.isMonochrome(doc.family) ? .black : Color(nsColor: style.lineColor(1, for: doc.family))
            ]) { i in
                studio.showPatterns(red: i == 1 || i == 3, blue: i >= 2)
            }
            .help("\(studio.preferences.controls.label(.lines)) toggles lines. Strict mode always checks both patterns.")
        }
    }

    @ViewBuilder private func shortcut(_ key: String) -> some View {
        if studio.preferences.showShortcutLabels { ShortcutBadge(key: key) }
    }

    private func flag(_ title: String, flag: WritableKeyPath<Workspace, Bool>, key action: ControlAction) -> some View {
        let key = studio.preferences.controls.label(action)
        return HStack(spacing: 7) {
            if action == .lines && (doc.family == .octagonal || doc.family == .socolar) {
                lineMenu
            } else {
                Text(title).font(.system(size: 13))
            }
            Spacer()
            shortcut(key)
            Toggle(title, isOn: Binding(get: { doc[keyPath: flag] }, set: { studio.set(flag, $0) }))
                .toggleStyle(.switch).labelsHidden().controlSize(.small)
                .help("\(title)  \(key)")
        }
        .contentShape(Rectangle())
    }

    private var summary: some View {
        let n = studio.tiles.count
        let conflicts = !studio.patch.mismatchedEdges.isEmpty || !studio.patch.mismatchedVertices.isEmpty
        return VStack(spacing: doc.family.isBoyle ? 8 : 13) {
            HStack(spacing: 7) {
                Text(n == 1 ? "1 tile" : "\(n) tiles")
                    .font(.system(size: 13, weight: .semibold)).monospacedDigit()
                Spacer()
                if n > 0 {
                    let matched = studio.inference == .exterior ? "Arrows agree" : "All matched"
                    let status = studio.analysis?.lineConflict == true ? "Local match" : matched
                    Label(conflicts ? "Defects" : status,
                          systemImage: conflicts ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(conflicts ? Color.warning : Color.pine)
                    .help("Checks contacts within this patch only")
                }
            }
            DisclosureGroup(isExpanded: $studio.statisticsVisible) {
                if studio.statisticsVisible { StatisticsPanel(studio: studio) }
            } label: {
                Label("Statistics", systemImage: "chart.bar")
                    .font(.system(size: 13, weight: .medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.bottom, 4).id("statistics")
        }
    }
}
