# Penrose

Build a tiling one tile at a time on your Mac. Try Penrose rhombs or kites and darts, then explore the 8-fold Ammann–Beenker and 12-fold Socolar and Stampfli tilings. The experimental **8-fold · Boyle’s C4** and **12-fold · Boyle’s F4** boards use Latham Boyle’s later tile sets. The **Tiles** menu switches between seven boards. Each keeps its own patch.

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
| Pick a tile | Click its picture or press its number (1–5) |
| Place, erase or pan | P, E or H. With Q/E rotation enabled, X erases. |
| Select a patch | Click the first tile, then Shift-click to add or remove tiles. ⌘A selects the board. |
| Copy in the same orientation | ⌘C then ⌘V on a board of the same family. Rotate the preview, then click to place. Esc cancels. Undo removes the copy in one step. |
| Move a tile | Drag it. An invalid drop returns it to its starting position. |
| Turn by 36°, 45° or 30° | R or ⇧R. Enable Q (left) and E (right) in Settings → General. A selected tile takes priority. At a snap target, scroll or press Tab to change the fit. |
| Flip a mirrorable C4 or F4 tile | F on the brush, a selection or a dragged tile. |
| Place freely | Hold Option to suspend snapping |
| Remove a tile | Select it and press Delete, or right-click |
| Inspect or copy exact coordinates | Right-click → Inspect, or select and press I |
| Cancel a move or clear selection | Esc |
| Toggle markings or lines | M or A |
| Pan | Drag either scrollbar, hold Space and drag or scroll, or use two fingers away from placement choices. Space-scroll pans even over a choice. |
| Zoom and fit | Pinch, ⌘-scroll, mouse wheel away from choices, + or −. Press ⇧F or ⌘0 to fit. |
| Undo and redo | ⌘Z and ⇧⌘Z |
| New workspace tab | Click **+** or press ⌘T |
| Next or previous tab | ⌃Tab or ⌃⇧Tab. Drag the tabs to change their order. |
| Save the active tab as JSON or open files in tabs | ⌘S and ⌘O |
| Help | ⌘/ |

On launch, **See Updates** opens the notes for this build. From there you can view the GitHub releases in a local build or check for updates in a Sparkle build. Dismiss the welcome with × or start editing.

Each **tab** is a separate workspace with all seven boards. Press **⌘T** for a blank board in the current family. To try two different moves from the same position, right-click a tab and choose **Duplicate Tab**. An unsaved copy opens beside it, including all current edits. Undo in the copy starts at that position. Click a tab to switch. Each tab keeps its own undo history, zoom and pan while open. Drag a tab left or right to rearrange it. A dot marks unsaved changes. Click **×** to close a tab.

Open **Boards** with ⌘B or the sidebar icon. Choose a folder to browse its subfolders and JSON files. Click a file to open it in a tab. If it’s already open, Penrose selects that tab and keeps its edits. To reload the file from disk, use **File → Revert to Saved**. You can undo a reload. Press ⌘B again to hide the browser. Expanded folders stay open and the active tab’s file is highlighted. You can also use **File → Open Recent** or drop files or a folder onto the window.

Use **Examples** at the top of the sidebar to load a sample. **Appearance** opens the tile colors, outlines and line options. **Settings → General** (⌘,) controls scroll cycling, Q/E rotation, contextual tips and **Show shortcut labels**. Hide the key labels for a quieter toolbar and palette. Shortcuts and tooltips still work. Tips for navigation, examples, cycling and decapods retire after you use those controls.

The **Festive Dock icon** defaults to Automatic from December 23 through January 2 inclusive, in local time. **Appearance → Cheer mode** independently enables trees on thick rhombs, holly on thin rhombs and the gingerbread tabletop. The skin starts off unless you previously chose On. Seasonal artwork stays out of saved files and vector exports.

Expand **Statistics** for counts by tile type, holes, exposed edges, edge and vertex defects, and covered area. A hole is a bounded empty region. For an edge-to-edge board with C connected components, V vertices, E edges and T tiles, the count is E − V + C − T. Point contacts connect components. Exposed edges include hole rims. Area uses the actual polygons, with a long kite or dart edge, an uncut parent edge for C4/F4, or an ordinary tile edge as one unit.

Penrose restores your open tabs, their order and unsaved boards on launch. Use ⌘S to keep a separate file. Choosing an example replaces only the current board in the active tab. Older two- and five-board JSON files still open. Missing boards start with a sample on first use. This build reads the previous autosave on first use and writes a separate one. Visiting C4 or F4 creates a version 3 workspace which Penrose 0.7 cannot open. Save under a new name if you need to keep the earlier format.

Use **File → Export PDF** (⇧⌘E), **Export SVG** or the export icon to save the whole current patch as a tightly cropped vector figure. Fills, outlines, visible markings and defects are included. The cursor, selection, grid and hints are omitted.

## Patch tools

Use the Patch menu or the **Patch tools** button. Preview original, overlay and result before committing. Undo restores the previous workspace.

- **Inflate by φ** (Penrose) enlarges the patch and subdivides it into unit tiles of the same family. The dashed overlay traces the original edges after scaling. Completing boundary tiles can extend the result beyond this outline.
- **Convert** maps rhombs to kites and darts at unit scale. Each thick rhomb yields a dart. Each single arrow becomes a kite axis. The inverse recovers a thick rhomb from each dart and a thin rhomb from each short side shared by two kites. It omits ambiguous unpaired half-kites on the rim.
- **Convert to rhombs (×φ)** scales P2 first. Each long side becomes a thick rhomb diagonal, and each kite adds a thin rhomb. This works even on an isolated kite.
- **Ammann–Beenker ↔ Boyle’s C4** cuts the square and rhomb corners and inserts an octagon at each vertex. The inverse restores the parent faces.
- **Socolar ↔ Boyle’s F4** puts a triangle at each Socolar vertex. Squares and hexagons map to squares and shields. A rhomb corresponds to two triangles sharing an edge. In F4 units the Socolar step is (1 + ζ)/√3 with ζ = exp(iπ/6). Each component can require a small common translation to put the corners on the integral lattice. See the [Socolar](https://tilings.math.uni-bielefeld.de/substitution/socolar/) and [shield](https://tilings.math.uni-bielefeld.de/substitution/shield/) tilings.
- **Finite patches** can admit several decorations. The conversion prefers the fitted vertex arrows and checks both line colors together, even if you hide one in the preview. Where no common projection fits, it uses local contacts. If the markings conflict, Defect mode estimates a decoration and reports the breaks. The number of breaks can depend on the fit. An inverse conversion recovers geometry. It can lose boundary information, restore an absent rhomb whose four triangle centers survive, or discard a choice of decoration. Keep the source for comparison.

The preview reports conflicting completions. Applying a conversion replaces the destination board. The source remains available.

**Show forced moves and dead ends** (⌘G) checks the exposed edges, including holes. A green plus indicates one strict fit and a red cross indicates none. The count deduplicates forced tiles fitting several edges. Place one tile or the current round, then review the updated choices. If forced tiles conflict, the app warns you and disables automatic placement.

**Extend Ammann lines** adds a test on P3, P2, C4 and F4. It assumes that known lines continue straight across gaps on a common grid, including between disconnected pieces. Each candidate must carry the lines that cross its interior, and its own lines must agree with existing tiles. C4 and F4 can extrapolate red, blue or both independently of display settings. The two fitted A1 overlays and the square–triangle board retain local forcing only.

- Try **Rhombs → Examples → Star**, then **Patch → Extend Ammann lines**. Arrows alone force zero tiles. Ten indigo edges together force five thin rhombs.
- Indigo plus signs mark edges reduced to a single fit. **Strict** previews that fit first. Tab still offers the other local choices with a warning. A line conflict pauses automatic placement. Select **Local only** to ignore extrapolation.
- This is a necessary consistency test, with floating-point tolerances on line offsets. It cannot guarantee an infinite continuation. A P2 dart’s transverse line may cross the tips of the adjacent kites without requiring an extra bar on an isolated kite.

**Extend around defects** on Penrose rhombs tests exterior growth. Choose **Patch → Build decapod**, leave the center open, then choose **Patch → Extend around defects**. Switch between **Local only**, **Local + lines** and **Exterior lines** on the same patch.

- Amber marks an empty, regular unit decagon with single arrows. The app skips its rim during automatic placement. Each line meeting its interior is tested independently on either side. All other gaps still transmit lines. Dashed red chords show marks that would miss across the core. Opposite signs on opposing sides align the offsets. A core can still be unfillable even when all offsets align.
- Red hatching identifies tiles in an existing contradiction, candidate footprints where every fit fails the line test, and incompatible proposals. Both members of a conflicting pair are withheld. Red crosses indicate blocked or withheld edges. Ordinary crossings between different line directions are harmless.
- **Place all** adds one round of compatible single fits. **Undecided edges** have several fits now and may become decided later. The test uses the current evidence only. It cannot establish a unique infinite exterior. Use Undo to replay a round or change your choice.
- The protection is inferred from geometry on each pass. Manual placement inside a core removes that protection. The analysis stays out of board files and figure exports.

**Inspect holes** lists simple closed gaps, draws the chosen boundary and lets you copy its counterclockwise word. Use **Find fill** to preview a strict local filling and **Place fill** to accept it. The search reports unresolved cases separately, including islands, holes larger than 64 tiles or 130 edges, and searches that exceed the work limit.

**Build decapod** grows ten outward Conway worms around a regular decagonal hole. Choose a preset, paste ten signs, or flip individual arrows. Enter **Length L** and click **Use patch**. Undo restores the previous rhomb board in one step.

- L counts complete three-rhomb hexagons per ray, including the two in the original collar. Long and short cells follow Fibonacci order (long → long short, short → long).
- Choose 2–10,000. L = 2 gives the original 70 rhombs. The default L = 8 gives 250. The preview shows at most 20 cells per ray, while the count and the finished patch use the full length.
- The exterior has 30L + 10 editable rhombs. **Include filling** adds 10 for a rotation of the cartwheel word. All other words leave the hole open. The patch need not extend to an infinite tiling.
- Zoom in to see individual tiles and decorations on very long worms. Press ⇧F to fit the entire board.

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

On these three boards, **Strict** checks whether every occupied sector at each vertex fits into a permitted complete star. This checks the undecorated local geometry. It does not enforce global quasiperiodicity. **M** shows the following markings.

- **Ammann–Beenker** uses fitted edge arrows and the broad vertex key. See [Lê, Fig. 2](https://letu.math.gatech.edu/Papers/Local_Rules.pdf#page=7) and [Gähler, §3](https://d-nb.info/1034528165/34#page=3).
- **Socolar** shows projection arrows. Edge arrows point outward in internal space. Each broad arrow points to the corner of the dual triangle nearest the window center in internal space. The historical Socolar vertex glyph remains unverified.
- **Square–triangle** shows solid dots for complete stars and rings for incomplete ones. The other two boards also use these indicators where no common projection fits.

An isolated square carries its A1 markings through eight 45° turns on Ammann–Beenker and twelve 30° turns on Socolar. A connected patch uses a shared grid. The square has two or three distinct footprints respectively for star and snapping tests.

### Boyle’s C4 and Boyle’s F4

Latham Boyle developed these two decorated tile sets after his joint work with Paul Steinhardt on the A1 grids.

| Board | Pieces | Rotation |
| --- | --- | --- |
| C4 | Cut square, cut 45° rhomb, octagon | 45° |
| F4 | Cut square, two triangle decorations, hexagon, one flippable dodecagon | 30° |

- Snapping tries both faces of an asymmetric tile, including during a drag. **Flip** still chooses a face manually. Option suspends snapping. The smaller vertex polygons are separate pieces. Scroll or press Tab over an open edge to cycle through fits.
- **M** shows the edge markings. Match the number and direction of arrows, and on F4 the edge colors too. Check every shared segment, including those with color alone.
- New boards start with both line layers hidden. Select **Off**, **Red**, **Blue** or **Both** under **Markings**. Saved boards retain their layer choices. **A** switches both on or off. The two patterns rotate and move with each tile. Choose their colors under **Settings → Appearance**.
- **Strict** checks both patterns across contacts and at occupied corners even when hidden. **Defect** allows broken lines. The checks are local and cannot guarantee an infinite continuation.
- These experimental pieces and markings were reconstructed from reference diagrams. The cut radii are approximated in the lattice, with exact incidence on that lattice. Line offsets have a tolerance of 0.011 parent edges. The regression suite compares the edge symbols independently against the line checks on two-piece attachments.

### Ammann lines

Press **A** to show or hide the overlay. In Penrose tilings the five colors distinguish the five directions of one Ammann pattern. Each rhomb carries all five directions. A single kite or dart carries three. With the default palette, the lines run at 0° (teal), 36° (magenta), 72° (purple), 108° (blue) and 144° (rust) counterclockwise from horizontal.

On Ammann–Beenker and Socolar, click the line name in **Markings** to choose the pattern. Each board remembers its choice in the saved file. Both vector formats use the visible pattern.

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

Forced moves, undo, saved workspaces and figure export work across all seven boards. Hole solving and inflation are available on the original five boards. Conversion pairs P2 with P3, Ammann–Beenker with C4, and Socolar with F4. The decapod builder creates P3 patches.

## Local development

Use Xcode or the Command Line Tools. Tested with Swift 6.3.3. From the project folder, run the checks and build a local app with Swift Package Manager. The default build requires no external packages.

```sh
swift run PenroseChecks
swift run Penrose --check-ui
bash Scripts/build.sh
open Penrose.app
```

- The independent geometry suite is an executable so it also runs on a Command Line Tools installation without XCTest.
- Run `swift run -c release PenroseChecks --all-decapods` to compare first-round poses and interrupted chords for all 1,024 rim words at L = 2.
- The debug UI check opens a temporary window, uses a separate in-memory document and saves app snapshots in `.build/`. It exercises the event handlers, matching rules, transformations and JSON round trips.
- The build script makes a release bundle for the current Mac and verifies its ad-hoc signature. See the [release guide](RELEASING.md) for universal builds, GitHub Releases and optional Sparkle updates.
- To regenerate the checked-in icon, run `swift Scripts/Icon.swift`.

`Sources/PenroseCore` holds the lattice and matching engine. `Sources/PenroseApp` holds the window, gestures, rendering, examples and document state. See [AGENTS.md](AGENTS.md) for conventions and contributor guidance.
