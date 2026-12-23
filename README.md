# Penrose

Build a tiling one tile at a time on your Mac. Try Penrose rhombs or kites and darts, then explore the 8-fold Ammann–Beenker and 12-fold Socolar and Stampfli tilings. The **Tiles** menu switches between five boards. Each keeps its own patch.

[Download for Mac](https://justinkulp.github.io/Penrose/) · [Install](#install) · [First moves](#first-moves) · [Patch tools](#patch-tools) · [Ammann lines](#ammann-lines) · [Build from source](#local-development)

![Penrose in Strict mode with a 35-tile patch of gold and teal rhombs and matching edge arrows](Docs/Images/tabletop.png)

## Install

Penrose runs on **macOS 14 or later**, on Apple silicon and Intel Macs.

1. Download the versioned Penrose app ZIP from [the latest release](https://github.com/justinkulp/Penrose/releases/latest) under **Assets**. The source archives are for developers.
2. Unzip the download, move **Penrose.app** to **Applications** and double-click it.
3. Penrose uses an ad-hoc signature and has no Apple notarization. If Apple says it cannot verify Penrose, click **Done**. Only if you trust the download and are sure it’s intact, go to **System Settings → Privacy & Security**, find Penrose, choose **Open Anyway** and confirm. [Apple’s guide to opening apps safely](https://support.apple.com/en-us/102445) explains the warnings.

### Updates

Starting with the 0.7.0 GitHub release, choose **Penrose → Check for Updates…**. Sparkle is included. Under **Penrose → Settings → Updates**, you can enable automatic checks and separately opt in to automatic installation. Both are off by default. If you have an older or manual build, save your work, quit Penrose and replace the app in **Applications** with the GitHub download once.

## First moves

Open **Penrose.app**. Hover over a boundary edge. The highlighted name and translucent shape show what a click will add. Scroll vertically or press **Tab** to cycle through the choices, then click. Reverse the scroll or press **⇧Tab** to go back. For a blank tabletop, use **⌘N**. Undo restores the previous patch.

| Action | Control |
| --- | --- |
| Pick a tile | 1, 2 or 3, or click its picture |
| Place, erase or pan | P, E or H |
| Move a tile | Drag it. An invalid drop returns it to its starting position. |
| Turn by 36°, 45° or 30° | R or ⇧R. A selected tile takes priority. At a snap target, scroll or press Tab to change the fit. |
| Place freely | Hold Option to suspend snapping |
| Remove a tile | Select it and press Delete, or right-click |
| Inspect or copy exact coordinates | Right-click → Inspect, or select and press I |
| Cancel a move or clear selection | Esc |
| Toggle markings or lines | M or A |
| Pan | Space-drag or two-finger scroll away from placement choices |
| Zoom and fit | Pinch, ⌘-scroll, mouse wheel away from choices, + or −. Press F to fit. |
| Undo and redo | ⌘Z and ⇧⌘Z |
| Save a JSON copy or open one | ⌘S and ⌘O |
| Help | ⌘/ |

Open **Boards** with ⌘B or the sidebar icon. Choose a folder to browse its subfolders and JSON files. Single-click a file to open it. Press ⌘B again to hide the browser. When you return, open folders stay expanded and the last saved or opened file is highlighted. You can also use **File → Open Recent** or drop a file or folder onto the window.

Open **Penrose → Settings** (⌘,) to toggle scroll cycling, customize tile colors and outlines, hide the dot grid, or use monochrome Ammann lines. These preferences stay on this Mac.

The workspace and marking settings restore on this Mac. Opening a file replaces the entire workspace and can be undone. Older two-board files still open. The three additional boards start with a sample patch on first use. Choosing an example replaces only the current board. Save a JSON copy to keep a particular version.

Use **File → Export PDF** (⇧⌘E), **Export SVG** or the export icon to save the whole current patch as a tightly cropped vector figure. Fills, outlines, visible markings and defects are included. The cursor, selection, grid and hints are omitted.

## Patch tools

Use the Patch menu or the **Patch tools** button. Preview original, overlay and result before committing. Undo restores the previous workspace.

- **Inflate by φ** (Penrose) enlarges the patch and subdivides it into unit tiles of the same family. The dashed overlay traces the original edges after scaling. Completing boundary tiles can extend the result beyond this outline.
- **Convert** maps rhombs to kites and darts at unit scale. Each thick rhomb yields a dart. Each single arrow becomes a kite axis. The inverse recovers a thick rhomb from each dart and a thin rhomb from each short side shared by two kites. It omits ambiguous unpaired half-kites on the rim.
- **Convert to rhombs (×φ)** scales P2 first. Each long side becomes a thick rhomb diagonal, and each kite adds a thin rhomb. This works even on an isolated kite.

The preview reports conflicting completions. Applying a conversion replaces the destination board. The source remains available.

**Show forced moves and dead ends** (⌘G) checks the exposed edges, including holes. A green plus indicates one strict fit and a red cross indicates none. The count deduplicates forced tiles fitting several edges. Place one tile or the current round, then review the updated choices. If forced tiles conflict, the app warns you and disables automatic placement.

**Inspect holes** lists simple closed gaps, draws the chosen boundary and lets you copy its counterclockwise word. Use **Find fill** to preview a strict local filling and **Place fill** to accept it. The search reports unresolved cases separately, including islands, holes larger than 64 tiles or 130 edges, and searches that exceed the work limit.

**Build decapod** constructs a ring of 70 rhombs around a regular decagonal hole. Choose a preset, paste ten signs, or flip individual arrows. Only the ten rotations of the cartwheel word have a strict interior filling. The ring itself need not extend to an infinite tiling.

## Geometry

- **Strict** checks each new contact. A locally legal patch can still reach a dead end. Switching to Strict keeps existing defects visible.
- **Defect** permits disagreeing marks and incompatible vertex stars, shown in red. Both modes reject overlaps, T-junctions and partial edge contacts.
- **P3** uses unit edges. Arrows agree in direction and multiplicity on a shared edge.
- **P2** uses side lengths 1 and 1/φ. Solid H marks and open T marks must agree at every common vertex. For the line decoration see [Ammann lines, table 3.1 and figures 3.1–3.2](https://www.cs.williams.edu/~bailey/Mi98.pdf#page=32). The transverse dart segment bridges the notch.
- **Coordinates** are four integers in the basis (1, ζ, ζ², ζ³), with ζ = exp(2πi/n) for n = 10, 8 or 12. The first tile placed on an empty board sets the origin. Snaps and incidence tests use exact arithmetic. Free drops use a fine lattice, so coefficients can be large. The Penrose boards rotate the display by 18°.

## 8-fold and 12-fold boards

| Family | Unit-edge tiles | Turn | Inflation |
| --- | --- | --- | --- |
| Ammann–Beenker | Square, 45° rhomb | 45° | 1 + √2 |
| Socolar | Square, 30° rhomb, regular hexagon | 30° | 2 + √3 |
| Square–triangle | Square, equilateral triangle | 30° | 2 + √3 |

**Strict** checks whether every occupied sector at each vertex fits into a permitted complete star. This checks the undecorated local geometry. It does not enforce global quasiperiodicity. **Vertex stars** marks closed stars with solid dots and incomplete ones with rings.

### Ammann lines

Press **A** to show or hide the overlay. On Ammann–Beenker and Socolar, click the line name in **Markings** to choose the pattern. Each board remembers its choice in the saved file. Both vector formats use the visible pattern.

| Ammann–Beenker | Socolar |
| --- | --- |
| ![Four families of lines crossing squares and rhombs](Docs/Images/octagonal.png) | ![Six families of lines crossing hexagons, squares and rhombs](Docs/Images/socolar.png) |

| Refined A1 grid | Directions | Spacings for unit edges |
| --- | --- | --- |
| [Ammann–Beenker, Fig. 11](https://arxiv.org/pdf/1608.08215#page=17) | 4 | 1/√2 and 1 |
| [Ammann–Socolar, Fig. 28](https://arxiv.org/pdf/1608.08215#page=20) | 6 | (3 − √3)/2 and √3/2 |

The default grids use the refinement in [Boyle and Steinhardt, §IV B](https://arxiv.org/abs/1608.08215). Penrose fits one projection phase per connected component and clips the grid at its boundaries and holes. Several phases can fit a finite patch. A new tile can therefore move some bars. If no common phase fits a component, the app leaves its bars off and reports the number of affected tiles. **Strict** still checks local vertex stars.

The alternative octagonal [square diagonals](https://doi.org/10.1088/1674-1056/ac5981) continue along collinear edges. On Socolar, **Edge directions** colors the six edge axes. The separate Stampfli square–triangle board keeps this edge overlay. Its tiles do not correspond to the 12-fold A1 grid.

The sample patches and inflation for Ammann–Beenker and Socolar use [projection windows](https://arxiv.org/abs/2207.05552). Inflation needs a common window translation for the starting vertices. The app reports when it cannot find one. Window tests use floating-point arithmetic, while tile geometry remains exact. Square–triangle uses the [Stampfli wheel construction](https://softqc.wordpress.com/quasicrystals/) with a consistent wheel orientation.

Forced moves, holes, undo, saved workspaces and figure export work across all five boards. Conversion is between P2 and P3. The decapod builder creates P3 patches.

## Local development

Use Xcode or the Command Line Tools. Tested with Swift 6.3.3. From the project folder, run the checks and build a local app with Swift Package Manager. The default build requires no external packages.

```sh
swift run PenroseChecks
swift run Penrose --check-ui
bash Scripts/build.sh
open Penrose.app
```

- The independent geometry suite is an executable so it also runs on a Command Line Tools installation without XCTest.
- The debug UI check opens a temporary window, uses a separate in-memory document and saves app snapshots in `.build/`. It exercises the event handlers, matching rules, transformations and JSON round trips.
- The build script makes a release bundle for the current Mac and verifies its ad-hoc signature. See the [release guide](RELEASING.md) for universal builds, GitHub Releases and optional Sparkle updates.
- To regenerate the checked-in icon, run `swift Scripts/Icon.swift`.

`Sources/PenroseCore` holds the lattice and matching engine. `Sources/PenroseApp` holds the window, gestures, rendering, examples and document state. See [AGENTS.md](AGENTS.md) for conventions and contributor guidance.
