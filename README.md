# Penrose

A native macOS tabletop for building Penrose patches tile by tile. The two boards retain their own arrangements when you switch between rhombs (P3) and kites and darts (P2).

## First moves

Open **Penrose.app**. Hover over a boundary edge. The highlighted name and translucent shape show what a click will add. Scroll vertically or press **Tab** to cycle through the choices, then click. Reverse the scroll or press **⇧Tab** to go back. For a blank tabletop, use **⌘N**. Undo restores the previous patch.

| Action | Control |
| --- | --- |
| Pick a tile | 1 or 2, or click its picture |
| Place, erase or pan | P, E or H |
| Move a tile | Drag it. An invalid drop returns it to its starting position. |
| Turn by 36° | R or ⇧R. A selected tile takes priority. At a snap target, scroll or press Tab to change the fit. |
| Place freely | Hold Option to suspend snapping |
| Remove a tile | Select it and press Delete, or right-click |
| Inspect or copy exact coordinates | Right-click → Inspect, or select and press I |
| Cancel a move or clear selection | Esc |
| Toggle matching marks or Ammann lines | M or A |
| Pan | Space-drag or two-finger scroll away from placement choices |
| Zoom and fit | Pinch, ⌘-scroll, mouse wheel away from choices, + or −. Press F to fit. |
| Undo and redo | ⌘Z and ⇧⌘Z |
| Save a JSON copy or open one | ⌘S and ⌘O |
| Help | ⌘/ |

Open **Boards** with ⌘B or the sidebar icon. Choose a folder to browse its subfolders and JSON files. Single-click a file to open it. Press ⌘B again to hide the browser. When you return, open folders stay expanded and the last saved or opened file is highlighted. You can also use **File → Open Recent** or drop a file or folder onto the window.

Open **Penrose → Settings** (⌘,) to toggle scroll cycling, customize tile colors and outlines, hide the dot grid, or use monochrome Ammann lines. These preferences stay on this Mac.

Both boards and marking settings restore on this Mac. Opening a file replaces both boards and can be undone. Choosing an example replaces only the current board. Save a JSON copy to keep a particular version.

Use **File → Export PDF** (⇧⌘E), **Export SVG** or the export icon to save the whole current patch as a tightly cropped vector figure. Fills, outlines, visible markings and defects are included. The cursor, selection, grid and hints are omitted.

## Patch tools

Use the Patch menu or the **Patch tools** button. Preview original, overlay and result before committing. Undo restores both boards.

- **Inflate by φ** enlarges the patch and subdivides it into unit tiles of the same family. The dashed overlay traces the original edges after scaling. Completing boundary tiles can extend the result beyond this outline.
- **Convert** maps rhombs to kites and darts at unit scale. Each thick rhomb yields a dart. Each single arrow becomes a kite axis. The inverse recovers a thick rhomb from each dart and a thin rhomb from each short side shared by two kites. It omits ambiguous unpaired half-kites on the rim.
- **Convert to rhombs (×φ)** scales P2 first. Each long side becomes a thick rhomb diagonal, and each kite adds a thin rhomb. This works even on an isolated kite.

The preview reports conflicting completions. Applying a conversion replaces the destination board. The source remains available.

**Show forced moves and dead ends** (⌘G) checks the exposed edges, including holes. A green plus indicates one strict fit and a red cross indicates none. The count deduplicates forced tiles fitting several edges. Place one tile or the current round, then review the updated choices. If forced tiles conflict, the app warns you and disables automatic placement.

**Inspect holes** lists simple closed gaps, draws the chosen boundary and lets you copy its counterclockwise word. Use **Find fill** to preview a strict local filling and **Place fill** to accept it. The search reports unresolved cases separately, including islands, holes larger than 64 tiles or 130 edges, and searches that exceed the work limit.

**Build decapod** constructs a ring of 70 rhombs around a regular decagonal hole. Choose a preset, paste ten signs, or flip individual arrows. Only the ten rotations of the cartwheel word have a strict interior filling. The ring itself need not extend to an infinite tiling.

## Geometry

- **Strict** checks each new contact. A locally legal patch can still reach a dead end. Switching to Strict keeps existing defects visible.
- **Defect** permits disagreeing marks, shown in red. Both modes reject overlaps, T-junctions and partial edge contacts.
- **P3** uses unit edges. Arrows agree in direction and multiplicity on a shared edge.
- **P2** uses side lengths 1 and 1/φ. Solid H marks and open T marks must agree at every common vertex. For the line decoration see [Ammann lines, table 3.1 and figures 3.1–3.2](https://www.cs.williams.edu/~bailey/Mi98.pdf#page=32). The transverse dart segment bridges the notch.
- **Coordinates** are four integers in the basis (1, ζ, ζ², ζ³), with ζ = exp(iπ/5). The first tile placed on an empty board defines the origin. Snapped joins use exact arithmetic. Free drops use a fine lattice of step φ⁻¹², so coefficients can be large. The view rotates the plane by 18°.

## Local development

The project uses Swift Package Manager with AppKit, SwiftUI and Core Graphics. There are no external packages. Target macOS 14 or later. Tested on Apple silicon with the Swift 6.3.3 command-line tools.

```sh
swift run PenroseChecks
swift run Penrose --check-ui
bash Scripts/build.sh
open Penrose.app
```

- The independent geometry suite is an executable so it also runs on a Command Line Tools installation without XCTest.
- The debug UI check opens a temporary window, uses a separate in-memory document and saves app snapshots in `.build/`. It exercises the event handlers, matching rules, transformations and JSON round trips.
- The build script makes a release bundle for the current Mac and verifies its ad-hoc signature. Public distribution and notarization are separate steps.
- To regenerate the checked-in icon, run `swift Scripts/Icon.swift`.

`Sources/PenroseCore` holds the lattice and matching engine. `Sources/PenroseApp` holds the window, gestures, rendering, examples and document state. See [AGENTS.md](AGENTS.md) for conventions and contributor guidance.
