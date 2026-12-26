# Scientific and tabletop checks

Run from the project root on macOS. Use generated data and isolated windows. Leave open user boards, installed copies and release services alone.

```sh
swift run PenroseChecks
swift run -c release PenroseChecks --all-decapods --coverage
swift run Penrose --check-ui --stress
bash Scripts/build.sh
```

## Repeatable checklist

| Feature | What must hold |
| --- | --- |
| Placement across seven families | Strict checks contacts. Defect may break markings. Neither permits overlap or partial edges. Rotation and flip move the artwork with the face. |
| Marked Strict placement | With the forced overlay off and both markings hidden, check a shared edge with wrong signs and A1 crossings, plus a vertex-only key conflict. Offer all compatible markings of a single footprint. Reject an incompatible held pose or group without touching undo history. Defect must preserve the exact pose and flag the seam. |
| Snap and drag | Returning to the starting point preserves exact vertices and history. Test a point contact, a distant patch and a selected tile at low zoom. Shift-dragging empty space must not place a tile. |
| Selection and clipboard | Copy, cut, paste, move, rotate, inspect and undo a marked group. Compare all tiles after accepted and rejected drops. |
| Markings and appearance | Check arrows, broken seams, the original overlays and both Boyle layers. Display settings must leave stored tiles and legality untouched. |
| Boundary hints | Check local, extended and exterior modes. Withhold conflicting candidates and numerically indeterminate rounds. Distinguish a precision warning from a mathematical contradiction. |
| Auto Complete | Check all new contacts, including shared keys between proposals. Withhold a conflicting batch. Undo the initiating placement and cascade together. Cancel on a stale revision. |
| Holes, decapods and worms | Check simple rims, point contacts, fill refusal and protected cores. `--all-decapods` covers one exterior round on every 10-bit word at worm length 2. |
| Conversions | Check arrows, complete keys, endpoints, both Boyle patterns and one common translation. Test the separate ×φ map. Confirm a partial Boyle conversion opens a copy and preserves both original boards. See [conversion checks](ConversionChecks.md). |
| Inflation | Reverse the stored patch without re-registering it. Check registered neighbor pairs, all 308 single-face Socolar assignments, marked seams, translations and components without a common phase. Test each step and the complete batch, Cancel, stale previews and Undo. |
| Independent coverage | `--coverage` clips triangles on all five supported families. Compare areas to 10⁻⁹. For each Socolar step, the test supplements the cover only at prescribed cuts on exposed sides, using virtual unit squares. These never enter a board. No allowance is made for missing interior faces. |
| Files and workspaces | Check switching, duplicate tabs, undo, reopen, legacy migration and malformed data. Compare saved tile registrations after another neighbor edit. |
| Statistics, preferences and controls | Exercise counts, holes, area, defects, palettes, seasonal defaults, lifetime opt-out and 315 shortcut pairs. |
| Rendering and export | At 1× and 2× compare exact direct and cached pixels. Check vector pages, SVG layers and A1 stroke counts. Also exercise the 500/501 tile threshold at low zoom. |
| Local bundle | Verify the property list and ad-hoc signature. No installation or network update is required. |

The extended UI run covers 251 poses on 20 boards, 216 PDF/SVG figures, 648 frames and 25,100 counted lifetime events. The checks exercise model state and native event handlers. They do not certify system dialogs, physical input devices, full process relaunches or distribution.

## Witnesses worth keeping

- **Marked filling.** Delete the square at (1,1,−1,−1), turn 0, in the Ammann–Beenker sample or (0,0,−1,0), turn 2, in Socolar. Both forced moves and hole filling must restore the same physical markings up to cyclic vertex numbering. Compare all 440 or 1,155 marked children after restoration. Changing a Socolar key at a point contact can block the fill even if the visible bars and the old sink coincide.
- **Exposed edges.** The Socolar sample has 24 edges with a single geometric fit, representing 18 footprints. Each permits several markings. Three exposed rhombs that looked forced with the old registration table each admit three keys. The expanded test finds no forced or blocked edges in this sample. Adding any one compatible rhomb leaves the original marked children intact.
- **Ambiguous filling.** Two orientations of the 18-tile Stampfli wheel fit the same dodecagonal rim. Verify that Find fill reports multiple solutions in either input order. On all five supported boards, a search limit must leave the gap open without claiming impossibility.
- **Placement.** In the original drag path, a return to the same point could turn the coordinate 1 into approximately 0.999995623. Test exact lattice identity, including the Undo stack.
- **Conversions.** Removing a thin rhomb, a kite or a dart can leave the same target patch as the unpunctured input. Compare hole counts and inner rims even when the target is locally legal.
- **Order.** Register two octagonal squares at 0 and (0,0,−1,0) once, then reverse the array. The former two results each had 17 children and disagreed on seven footprints. For a Socolar square at 0 and hexagon at (1,1,0,−1) turned once, eight of 54 differed.
- **Defect.** Two octagonal rhombs at the origin with turns 0 and 1 disagree at a vertex. A geometry-only fit used to replace this with the same 13 children as a consistent pair. Local inflation rejects the contradiction in either order.
- **Precision.** Place a P2 dart at 0 and kite at (2²⁸,0,2²⁷,−9). Previously one order gave three forced moves, the reverse gave two. In line modes the guard compares 64 ulps of a conservative span bound with the existing tolerance. If the budget is exhausted, the entire round is withheld in either order. Local only still gives two moves. A large common translation of a compact patch is a different test.

## What determines an inflation

Use the union of [Socolar (1989), Fig. 1(b,c)](https://doi.org/10.1103/PhysRevB.39.10519) replacements for 8 and 12 folds. His deflation followed by uniform rescaling is the app’s Inflate. Compare duplicate children including their markings. A disagreement stops the operation. The app leaves the exterior as drawn. Some boundary notches can become enclosed. The preview asks before accepting a change in hole count.

- The eightfold square gives 9 children and the rhomb gives 7. [Tatham, §7.2 and Fig. 39](https://arxiv.org/pdf/2512.16595#page=45) gives the same 8 square and 8 rhomb states up to relabeling. The whole-square convention here includes all four rim squares and merges identical copies.
- The twelvefold square, rhomb and hexagon give 9, 13 and 34 children respectively. Penrose uses two directed layouts per shape. [Koga (2021), Fig. 2](https://www.jstage.jst.go.jp/article/matertrans/62/3/62_MT-MB2020003/_html/-char/en) also draws exterior squares. Penrose leaves those to neighboring substitutions.
- Stampfli inflation uses the same 18-tile wheel at each enlarged vertex and the pieces contributed by each parent. The sample leaves six triangular gaps. Check the union for two steps with a distant component, both with and without a hole. Filling any remaining gap is a separate edit.

### Full Socolar keys

The [Fig. 5](https://doi.org/10.1103/PhysRevB.39.10519) key at rotation zero reads `0−0+0+0+0−0−` counterclockwise from +x in 30° sectors. Each corner contributes part of this word. Every tile meeting a vertex must agree on the full rotation, even at a point contact. Equal visible sectors or A1 lines can hide different full keys.

- For each hand there are 81 square, 9 rhomb and 64 hexagon assignments compatible with the individual corner sectors. Of the resulting 308 formal assignments, 26 use the earlier registrations. The remaining 282 store the directed face and corner keys explicitly. These counts describe single faces before checking neighbors or F4 compatibility.
- At the enlarged vertex λv, retain the original key at v. For nearby child vertices, intersect the rotations allowed by the children’s sectors. For a child’s three consecutive signed sectors, the middle sign comes from the parent key at that same angle. Each of the six layouts has a fixed A1 template.
- Test all 308 assignments for serialization, inherited keys and compatible child contacts. Compare the marked union from separate substitutions with the whole-patch computation. Never add children of an absent parent to complete the rim.

### Independent projection checks

Projection provides an independent diagnostic in the debug suite. It never chooses a child or changes a marking. In particular, two widely separated components must still inflate to the union of their individual results when no common window exists.

| Family | Physical scale λ | Internal scale μ | Additional data |
| --- | --- | --- | --- |
| Ammann–Beenker | 1 + √2 | 1 − √2 | Reverse the infinitesimal displacement when μ < 0. The central key of the registered example goes 0 → 8 → 0 in half-step indices. |
| Socolar | 2 + √3 | 2 − √3 | The two nonzero residues change by (m,n) → (3−m,3−n). |

For the Socolar example take the 12 tiles with centers satisfying ‖x‖ < 2. With residues (1,1), shifts (10⁻⁴,10⁻⁵) and (10⁻⁴,5·10⁻⁵) have identical A1 bars, edge signs and old sink symbols. Their center keys already differ, at indices 7 and 5. Each is unchanged at the enlarged center. Both local images have the same 252 footprints and the same A1 segments. The prior 279 included extra boundary tiles. Mixed keys at a shared vertex cause a refusal.

The projection and decoration checks use floating-point arithmetic. Their scope is the specified patch and model. See [Boyle and Steinhardt, §IV B–C](https://arxiv.org/pdf/1608.08215#page=11) for refinement, [Gähler, §3](https://www.math.uni-bielefeld.de/~gaehler/papers/stlouis92.pdf#page=4) for singular octagonal decorations, [the octagonal inflation matrix, Eq. 2.6](https://arxiv.org/pdf/2308.07701#page=10) and [Keskiner and Oktel, §II](https://arxiv.org/pdf/2207.05552#page=3) for the four Socolar windows.

## Historical observations

- Earlier reconstructions of unregistered files could depend on tile order. This affected 24 of 72 Ammann–Beenker and 23 of 81 Socolar example tiles in one probe. Compare already marked boards under reordering. See [board compatibility](BoardCompatibility.md) for missing markings.
- The earlier Stampfli routine could change one component from 93 to 92 children when another component acquired a hole. The current regression expects 92 in both cases.

### Earlier development probes

These were separate probes during development. The commands above retain focused regressions.

- Tested 16,201 polygon pairs and 153 placement groups. Examined 1,022 small rhomb patches, 772 kite–dart patches and 6,668 incompatible extensions.
- Replayed 1,229 additions across 174 growth analyses. Checked 292 small hole fills, 120 exterior rounds and six worm lengths up to 10,000.
- Checked 600 distant alignments, 300 shared translations and 90 pairs with large cancelling lattice coefficients. The span guard is deliberately conservative and may stop some safe directions.
- Compared 17,884 rotated children by exact footprint, arrows, line directions and endpoints. No discrepancy appeared in those examples.
- Ran 8,419 isolated edit, clipboard, history, cancellation and recovery assertions. This included 70 external-file scenarios and in-process session restoration.
