import SwiftUI
import UniformTypeIdentifiers

/// Lists only the chosen directory and explicitly expanded subdirectories.
/// A symlink to a directory is not traversed, so the tree cannot loop.
struct BoardFolder: View {
    let folder: URL
    @ObservedObject var studio: Studio
    @State private var items: [URL] = []
    @State private var failure = false

    static func children(_ folder: URL) throws -> [URL] {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey]
        return try FileManager.default.contentsOfDirectory(at: folder,
            includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles]).compactMap { url -> URL? in
                guard let info = try? url.resourceValues(forKeys: keys),
                      info.isSymbolicLink != true, info.isPackage != true else { return nil }
                if info.isDirectory == true { return URL(fileURLWithPath: url.path, isDirectory: true).resolvingSymlinksInPath() }
                return url.pathExtension.lowercased() == "json" ? url.resolvingSymlinksInPath() : nil
            }.sorted { a, b in
                if a.hasDirectoryPath != b.hasDirectoryPath { return a.hasDirectoryPath }
                return a.lastPathComponent.localizedStandardCompare(b.lastPathComponent) == .orderedAscending
            }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if items.isEmpty {
                Text(failure ? "Couldn’t read folder" : "No JSON boards here")
                    .font(.callout).foregroundStyle(Color.quiet).padding(.vertical, 4)
            }
            ForEach(items, id: \.self) { url in
                if url.hasDirectoryPath {
                    BoardBranch(url: url, studio: studio)
                } else {
                    BoardRow(url: url, studio: studio)
                }
            }
        }
        .onAppear(perform: refresh)
        .onChange(of: folder) { refresh() }
        .onChange(of: studio.libraryRevision) { refresh() }
    }

    private func refresh() {
        do { items = try Self.children(folder); failure = false }
        catch { items = []; failure = true }
    }
}

private struct BoardBranch: View {
    let url: URL
    @ObservedObject var studio: Studio
    private var expanded: Bool { studio.expandedFolders.contains(url) }
    var body: some View {
        DisclosureGroup(isExpanded: Binding(get: { expanded }, set: { show in
            if show { studio.expandedFolders.insert(url) } else { studio.expandedFolders.remove(url) }
        })) {
            if expanded {
                AnyView(BoardFolder(folder: url, studio: studio))
                    .padding(.leading, 14)
                    .overlay(alignment: .leading) { Color.rule.frame(width: 1).padding(.leading, 5) }
            }
        } label: {
            Label(url.lastPathComponent, systemImage: "folder")
                .lineLimit(1).truncationMode(.middle).padding(.vertical, 4)
        }
    }
}

private struct BoardRow: View {
    let url: URL
    @ObservedObject var studio: Studio
    @State private var hovered = false
    var body: some View {
        Button { studio.openBoard(url) } label: {
            Label(url.deletingPathExtension().lastPathComponent, systemImage: "doc")
                .lineLimit(1).truncationMode(.middle)
                .padding(7).frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(studio.lastBoard?.path == url.path ? Color.pine : Color.ink)
                .background(studio.lastBoard?.path == url.path ? Color.mist : (hovered ? Color.ink.opacity(0.05) : .clear), in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hovered = $0 }.help(url.path)
    }
}

struct BoardShelf: View {
    @ObservedObject var studio: Studio

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Boards").font(.title3.bold())
                Spacer()
                IconButton("arrow.clockwise", "Refresh") { studio.libraryRevision += 1 }
                IconButton("xmark", "Back to tiles  \(studio.preferences.controls.label(.boards))") { studio.toggleBoards() }
            }
            HStack {
                Button("Open…") { studio.open() }
                Button("Choose folder…") { studio.chooseFolder() }
            }.controlSize(.regular)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if let folder = studio.folder {
                        Label(folder.lastPathComponent, systemImage: "folder.fill")
                            .font(.headline).lineLimit(1).help(folder.path)
                        BoardFolder(folder: folder, studio: studio)
                        Divider().padding(.vertical, 9)
                    }
                    Text("Recent").font(.headline)
                    ForEach(studio.recent, id: \.self) { url in BoardRow(url: url, studio: studio) }
                    if studio.recent.isEmpty {
                        Text("Your saved and opened boards will appear here.").foregroundStyle(Color.quiet)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            Text("Drop a board or folder onto the window. Use \(studio.preferences.controls.label(.boards)) to return to the tile palette.")
                .font(.callout).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
        }.padding(17)
    }
}
