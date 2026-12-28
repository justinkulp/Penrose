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

Open **Penrose.app**. Hover over a boundary edge. The highlighted name and translucent shape show what a click will add. Scroll vertically or press **Tab** to cycle through the choices, then click. Reverse the scroll or press **⇧Tab** to go back. Press **⌘T** for a blank tab. To clear the current board, click the trash button beside **Patch tools** in the sidebar. Undo restores the patch.

These are the default shortcuts. Use **Settings → Controls** (⌘,) to search, rebind or restore them. Standard editing shortcuts, including cut, copy, paste and undo, stay fixed, as do gestures such as Space-drag to pan and Option for free placement.

| Action | Default control |
| --- | --- |
| Pick a tile | Click its picture or press its number (1–5) |
| Place, erase or pan | P, E or H |
| Select a patch | Press **S**, then click a tile or drag a box from empty space or an unselected tile. The box selects tiles whose centers are inside. Shift-click or Shift-drag to toggle tiles. ⌘A selects the board. Press **P** to return to Place. |
| Adjust a selection in Place | Shift-click a tile to add or remove it. |
| Cut, copy or paste | ⌘X cuts and ⌘C copies. ⌘V previews the tiles on a board of the same family. Click to place. Undo reverses a cut or paste in one step. |
| Move a tile or group | Drag any selected tile. Snapping keeps the angle, face and markings you picked. An invalid drop or Esc leaves the original tiles in place. |
| Check the clipboard | The tab bar shows the latest Penrose cut or copy until the clipboard changes. A moving or pasted group temporarily takes its place. Hover for a breakdown by kind. |
| Rotate by 36°, 45° or 30° | **R** rotates left and **⇧R** rotates right. Use them on the brush, a selected tile or group, during a drag, or on a paste preview. A stationary group turns around the vertex nearest its mean tile center. A dragged group turns around the grabbed tile. At a snap target, scroll or press Tab to change the fit. |
| Flip a mirrorable C4 or F4 tile | F on the brush, one selected tile or a dragged tile. |
| Place freely | Hold Option to suspend snapping |
| Remove a tile | Select it and press Delete, or right-click |
| Inspect one or more tiles | Select the tiles and click **Inspect**, press **I** or right-click a selected tile and choose Inspect. |
| Cancel a move or clear selection | Esc |
| Toggle markings or lines | M or A |
| Pan | Drag either scrollbar, hold Space and drag or scroll, or use two fingers away from placement choices. Space-scroll pans even over a choice. |
| Zoom and fit | Pinch, ⌘-scroll, mouse wheel away from choices, + or −. Press ⇧F or ⌘0 to fit. |
| Undo and redo | ⌘Z and ⇧⌘Z |
| New workspace tab | Click **+** or press ⌘T |
| Next or previous tab | ⌃Tab or ⌃⇧Tab. Drag the tabs to change their order. |
| Save the active tab as JSON or open files in tabs | ⌘S and ⌘O |
| Export the current patch | ⌘P opens the PDF and SVG options |
| Help | ⌘/ opens the guide and current shortcuts |

**Inspect** shows exact vertex coordinates, rotation and edge markings. For a group, it also counts tiles by species and distinct vertices. Click a numbered tile in the list to see its details. Copy one tile’s coordinates as four integer columns or use **Copy all** for a tab-separated table (TSV) with tile numbers, kinds, lattice orders, rotations, flip states and labeled vertices. Shared vertices appear once per incident tile so you can reconstruct each polygon.

On launch, **See Updates** opens the notes for this build. From there you can view the GitHub releases in a local build or check for updates in a Sparkle build. Dismiss the welcome with × or start editing.

Each **tab** is a separate workspace with all seven boards. The selected tab widens for a long name. Hover to see the full name or file path. Press **⌘T** for a blank board in the current family. To try two different moves from the same position, right-click a tab and choose **Duplicate Tab**. An unsaved copy opens beside it, including all current edits. Undo in the copy starts at that position. Click a tab to switch. Each tab keeps its own undo history, zoom and pan while open. Drag a tab left or right to rearrange it. A dot marks unsaved changes. Click **×** to close a tab.

Open **Boards** with ⌘B or the sidebar icon. Choose a folder to browse its subfolders and JSON files. Click a file to open it in a tab. If it’s already open, Penrose selects that tab and keeps its edits. To reload the file from disk, use **File → Revert to Saved**. You can undo a reload. Press ⌘B again to hide the browser. Expanded folders stay open and the active tab’s file is highlighted. You can also use **File → Open Recent** or drop files or a folder onto the window.

Use **Examples** at the top of the sidebar to load a sample.

Open **Appearance** beside **Markings** or in Settings (⌘,).

- **All boards** controls outline width, the dot grid and Cheer mode.
- **Tiling colors** opens on the current family. Each tile shape has its own fill. One line palette spans all shapes in that family. Pick colors by direction, or by pattern for Boyle’s C4 and F4. **Monochrome** temporarily draws that family’s lines in black.
- **Reset Tiling Colors** restores just that family’s fills and lines. **Reset All** restores every appearance setting. Colors apply across tabs and to figure exports on this Mac. Penrose lightens fills when lines are visible.

**Settings → General** (⌘,) controls scroll cycling, contextual tips and **Show shortcut labels**. Hide the key labels for a quieter toolbar and palette. Shortcuts and tooltips still work. Tips for navigation, examples, cycling and decapods retire after you use those controls.

The **Festive Dock icon** defaults to Automatic from December 23 through January 2 inclusive, in local time. **Appearance → Cheer mode** independently enables trees on thick rhombs, holly on thin rhombs and the gingerbread tabletop. The skin starts off unless you previously chose On. Seasonal artwork stays out of saved files and vector exports.

Expand **Statistics** for counts by tile type, holes, exposed edges, edge and vertex defects, and covered area. A hole is a bounded empty region. For an edge-to-edge board with C connected components, V vertices, E edges and T tiles, the count is E − V + C − T. Point contacts connect components. Exposed edges include hole rims. Area uses the actual polygons, with a long kite or dart edge, an uncut parent edge for C4/F4, or an ordinary tile edge as one unit.

**Settings → Lifetime** tracks hand placements on this Mac starting with version 0.9.3. See your favourite tiles, counts across all 19 tile kinds and six visible achievement goals. Hover over a tile for its count. Pasted and automatically placed tiles do not count. Undo leaves the lifetime total unchanged. You can pause counting and achievements or reset both without affecting your boards.

Penrose restores your open tabs, their order and unsaved boards on launch. Use ⌘S to save a separate file. Choosing an example replaces only the current board in the active tab. Missing boards start with a sample on first use.

**Older boards** open as protected copies. Penrose asks for a decision only when markings are missing. Use ⌘S to save edits under a new name. For an earlier autosaved session, choose Later and return with **File → Import Earlier Session…**. New files use format 4. To share a representable workspace with 0.9.5, choose **File → Export Copy for 0.9.5…**. See [board compatibility](Docs/BoardCompatibility.md).

Choose **File → Export Figure…** (⌘P) or click the export icon, then select **PDF** or **SVG** to save the whole current patch as a tightly cropped vector figure. Fills, outlines, visible markings and defects are included. The cursor, selection, grid and hints are omitted.

## Patch tools

Use the Patch menu or the **Patch tools** button. Preview original, overlay and result before committing. Undo restores the previous workspace.

- **Inflate** (⇧⌘I) repeats the single-step operation 1–12 times. The dashed overlay traces the original patch scaled by λⁿ. Multi-step previews stop at 100,000 tiles or if a step fails. The board changes only when you accept the result. ⌘Z undoes the whole batch.
- On Ammann–Beenker and Socolar, **Inflate** replaces each placed tile independently. Shared children must agree in every marking. A conflict stops the operation. Use **Arrows and A1 lines** to inspect the [local replacements](Docs/Verification.md#what-determines-an-inflation). The preview reports a change in hole count at any step. To include a missing tile, place it before inflating.
- **Convert** maps rhombs to kites and darts at unit scale. Each thick rhomb yields a dart. Each single arrow becomes a kite axis. The inverse recovers a thick rhomb from each dart and a thin rhomb from each short side shared by two kites. It omits ambiguous unpaired half-kites on the rim.
- **Convert to rhombs (×φ)** scales P2 first. Each long side becomes a thick rhomb diagonal, and each kite adds a thin rhomb. This works even on an isolated kite and changes the bar positions.
- **Ammann–Beenker ↔ Boyle’s C4** cuts the square and rhomb corners and places octagons according to the vertex keys. If an octagon is missing, the inverse keeps only marked faces shared by all compatible assignments.
- **Socolar ↔ Boyle’s F4** puts a triangle at each Socolar vertex. [Socolar](https://tilings.math.uni-bielefeld.de/substitution/socolar/) squares and hexagons map to squares and [shields](https://tilings.math.uni-bielefeld.de/substitution/shield/). A rhomb corresponds to a marked pair of triangles. The inverse needs the corner triangles to recover the full keys. One translation must align the entire patch, including disconnected pieces.
- Both experimental [Boyle conversions](Docs/ConversionChecks.md) check the placed markings, the red and blue contacts even when hidden, and the return trip. Incompatible source markings stop conversion in either mode.

The Penrose maps report outer rim additions and warn about lost tiles or changes to holes. The preview keeps both boards intact. Accepting a complete conversion replaces the destination and preserves the source. ⌘Z restores both. Warnings default to **Cancel**.

For a partial Boyle conversion, amber highlights source pieces at risk on the return trip. **Open Partial Copy…** offers a new tab with the supported result. **Statistics → Show preserved source** switches back to the original pieces in that copy. Edits to either board clear the conversion record.

**Show forced moves and dead ends** (⌘G) checks the exposed edges, including holes. A green plus indicates one local fit and a red cross indicates none. The count deduplicates forced tiles fitting several edges. Place one tile or the current round, then review the updated choices. If forced tiles conflict, the app warns you and disables automatic placement.

On **Ammann–Beenker and Socolar**, a forced move requires a unique shape **and** decoration. Every shared vertex key, edge arrow and A1 crossing must agree, even when hidden. Several possible markings leave the edge undecided. In Strict mode, Tab cycles only through fully compatible choices. A green plus indicates a single marked fit. **Inspect** shows the full key angle, including parts outside the visible corner.

Enable **Auto Complete** in that bar to repeat compatible forced rounds after each placement or paste. It starts off in a new tab. Enabling it adds all supported line directions to local matching unless you already chose a line mode. The picker lets you change rules. Moving, cutting, undoing and opening a board never trigger growth. One Undo reverses the placement and every automatic round.

Turn off the switch to cancel a pending calculation and keep the manual placement. Growth pauses before exceeding 128 rounds or 10,000 additions in one action, since some exteriors may keep growing. **Continue** runs another batch with its own Undo.

**Extend Ammann lines** adds a test on P3, P2, C4 and F4. It assumes that known lines continue straight across gaps on a common grid, including between disconnected pieces. Each candidate must carry the lines that cross its interior, and its own lines must agree with existing tiles. C4 and F4 can extrapolate red, blue or both independently of display settings. Ammann–Beenker, Socolar and square–triangle use local forcing only.

- Try **Rhombs → Examples → Star**, then **Patch → Extend Ammann lines**. Arrows alone force zero tiles. Ten indigo edges together force five thin rhombs.
- Indigo plus signs mark edges reduced to a single fit. **Strict** previews that fit first. Tab still offers the other local choices with a warning. A line conflict pauses automatic placement. Select **Local only** to ignore extrapolation.
- If the span is too large for reliable line comparisons, a popup explains why forced moves have paused. **Precision limit** reopens it. Select **Local only** to use matching rules alone.
- Click **Line conflict** to center the view on a conflict. Click again to cycle. A glowing line links two shaded tiles. Dashed outlines indicate proposed tiles. A glowing edge means every local fit there fails the line test.
- This is a necessary consistency test, with floating-point tolerances on line offsets. It cannot guarantee an infinite continuation. A P2 dart’s transverse line may cross the tips of the adjacent kites without requiring an extra bar on an isolated kite.

**Extend around defects** on Penrose rhombs tests exterior growth. Choose **Patch → Build decapod**, leave the center open, then choose **Patch → Extend around defects**. Switch between **Local only**, **Local + lines** and **Exterior lines** on the same patch.

- Amber marks an empty, regular unit decagon with single arrows. The app skips its rim during automatic placement. Each line meeting its interior is tested independently on either side. All other gaps still transmit lines. Dashed red chords show marks that would miss across the core. Opposite signs on opposing sides align the offsets. A core can still be unfillable even when all offsets align.
- Red hatching identifies tiles in an existing contradiction, candidate footprints where every fit fails the line test, and incompatible proposals. Both members of a conflicting pair are withheld. Red crosses indicate blocked or withheld edges. Ordinary crossings between different line directions are harmless.
- **Place all** adds one round of compatible single fits. **Undecided edges** have several fits now and may become decided later. The test uses the current evidence only. It cannot establish a unique infinite exterior. Use Undo to replay a round or change your choice.
- The protection is inferred from geometry on each pass. Manual placement inside a core removes that protection. The analysis stays out of board files and figure exports.

**Inspect holes** lists simple closed gaps, draws the chosen boundary and lets you copy its counterclockwise word. **Find fill** offers a preview only for a unique strict filling, including the full markings on Ammann–Beenker and Socolar. **Place fill** accepts it. The panel distinguishes several fillings, no filling and an inconclusive search. Limits include islands, holes larger than 64 tiles or 130 edges, and a work budget.

**Build decapod** grows ten outward Conway worms around a regular decagonal hole. Choose a preset, paste ten signs, or flip individual arrows. Enter **Length L** and click **Use patch**. Undo restores the previous rhomb board in one step.

- L counts complete three-rhomb hexagons per ray, including the two in the original collar. Long and short cells follow Fibonacci order (long → long short, short → long).
- Choose 2–10,000. L = 2 gives the original 70 rhombs. The default L = 8 gives 250. The preview shows at most 20 cells per ray, while the count and the finished patch use the full length.
- The exterior has 30L + 10 editable rhombs. **Include filling** adds 10 for a rotation of the cartwheel word. All other words leave the hole open. The patch need not extend to an infinite tiling.
- Enabled lines and arrows stay on as a patch grows. Zoom in to distinguish individual markings on very long worms. Press ⇧F to fit the entire board.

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

On these three boards, **Strict** checks whether every occupied sector at each vertex fits into a permitted complete star. Ammann–Beenker and Socolar also require the full key at every shared vertex, including point contacts, and agreement of directed arrows and A1 crossings along every seam. These checks apply to the brush, rotation, drag and paste, including contacts inside a group. Passing the local checks cannot guarantee an infinite extension. **M** shows the following markings.

- **Ammann–Beenker** shows the directed edge arrows and the broad vertex key carried by each tile. See [Lê, Fig. 2](https://letu.math.gatech.edu/Papers/Local_Rules.pdf#page=7) and [Gähler, §3](https://d-nb.info/1034528165/34#page=3).
- **Socolar** shows the edge arrows and corner sectors in [Socolar (1989), Fig. 5](https://doi.org/10.1103/PhysRevB.39.10519). A corner shows only part of the vertex key. **Inspect** gives the full rotation. Even tiles with identical A1 lines can carry different keys and produce differently marked children.
- **Square–triangle** shows solid dots for complete stars and rings for incomplete ones. On this board these indicators track the current neighbors.

Ammann–Beenker squares and rhombs have eight 45° turns. Socolar squares, rhombs and hexagons have twelve 30° turns. Several angles can share a footprint. For example, rotating a Socolar hexagon by 60° restores the outline while turning the markings. Use **Tab** at an edge to cycle the available orientations.

### Boyle’s C4 and Boyle’s F4

Latham Boyle developed these two decorated tile sets after his joint work with Paul Steinhardt on the A1 grids.

| Board | Pieces | Rotation |
| --- | --- | --- |
| C4 | Cut square, cut 45° rhomb, octagon | 45° |
| F4 | Cut square, two triangle decorations, hexagon, one flippable dodecagon | 30° |

- The brush offers both faces of an asymmetric tile. A dragged tile keeps its face unless you press **F**. Option suspends snapping. The smaller vertex polygons are separate pieces. Scroll or press Tab over an open edge to cycle through fits.
- **M** shows the edge markings. Match the number and direction of arrows, and on F4 the edge colors too. Check every shared segment, including those with color alone.
- New boards start with both line layers hidden. Select **Off**, **Red**, **Blue** or **Both** under **Markings**. Saved boards retain their layer choices. **A** switches both on or off. The two patterns rotate and move with each tile. Choose their colors separately for each tiling in **Appearance**.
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

The default grids use the refinement in [Boyle and Steinhardt, §IV B](https://arxiv.org/abs/1608.08215). Each tile keeps its own A1 lines and arrows. Hovering, adding or removing neighbors leaves them in place. Use **Defect** to place a deliberate break. Switching back to **Strict** leaves it visible and checks new contacts. Hiding marks or changing the overlay leaves these checks active. Examples and newly generated patches retain their initial projection where one exists. See [saved board compatibility](Docs/BoardCompatibility.md#fixed-tile-markings).

The alternative octagonal [square diagonals](https://doi.org/10.1088/1674-1056/ac5981) continue along collinear edges. On Socolar, **Edge directions** colors the six edge axes. The separate Stampfli square–triangle board keeps this edge overlay. Its tiles do not correspond to the 12-fold A1 grid.

The Ammann–Beenker and Socolar examples use [projection windows](https://arxiv.org/abs/2207.05552). Their local inflation rules follow [Socolar, Fig. 1(b,c)](https://doi.org/10.1103/PhysRevB.39.10519). Projection checks of inflation run only in the debug test suite. Square–triangle uses the [Stampfli wheel construction](https://softqc.wordpress.com/quasicrystals/) with a consistent wheel orientation. A gap between wheels can be examined separately with **Inspect holes**.

Forced moves, undo, saved workspaces and figure export work across all seven boards. Hole solving and inflation are available on the original five boards. Conversion pairs P2 with P3, Ammann–Beenker with C4, and Socolar with F4. The decapod builder creates P3 patches.

## Local development

Use Xcode or the Command Line Tools. Tested with Swift 6.3.3. From the project folder, run the checks and build a local app with Swift Package Manager. The default build requires no external packages.

```sh
swift run PenroseChecks
swift run Penrose --check-ui
bash Scripts/build.sh
open Penrose.app
```

- Run `swift run Penrose --check-ui --stress` for the [feature stress tests](Docs/Verification.md), including all tile poses, export layers, statistics and cached rendering.
- The independent geometry suite is an executable so it also runs on a Command Line Tools installation without XCTest.
- Run `swift run -c release PenroseChecks --all-decapods --coverage` to check all 1,024 rim words at L = 2 and independently check inflation coverage on five families.
- The debug UI check opens a temporary window, uses a separate in-memory document and saves app snapshots in `.build/`. It exercises the event handlers, matching rules, transformations and JSON round trips. It compares painted markings before and after joining tiles across all seven boards.
- The build script makes a release bundle for the current Mac and verifies its ad-hoc signature. See the [release guide](RELEASING.md) for universal builds, GitHub Releases and optional Sparkle updates.
- To regenerate the checked-in icon, run `swift Scripts/Icon.swift`.

`Sources/PenroseCore` holds the lattice and matching engine. `Sources/PenroseApp` holds the window, gestures, rendering, examples and document state. See [AGENTS.md](AGENTS.md) for conventions and contributor guidance.
