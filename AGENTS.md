# Penrose

Native macOS tabletop for Penrose tilings, for play and mathematical investigation.
Keep this repository self-contained and separate from research notes. Work locally.
Do not publish, push, sign with a personal identity, or add telemetry without consent.

## How we work

- One coordinator owns the design, shared interfaces, integration, build, and release. Delegate independent work in parallel, especially geometry, native drawing, and verification. Assign disjoint files before editing and agree on conventions first.
- Have a different agent check mathematical changes with examples computed independently. Reproduce suspected bugs before fixing them. Confirm changes to scientific rules with the user. Keep a regression case that fails on the old behavior.
- For long independent experiments, use separate Git worktrees. Do not overwrite concurrent edits or move the user's active branch.
- Deliver small playable milestones. Give concise progress updates and report exactly what was run. Keep math explanations terse. Prefer formulas and short bullets.
- Check the app locally before handing over. Ask for design feedback at playable milestones. Update README controls and tests alongside behavior changes.

## Placed tiles are fixed

- Treat the position, orientation, face, arrows and Ammann lines of every placed tile as scientific data. Only an explicit user edit may change the affected tiles. Snapping a moved tile or patch translates it rigidly unless the user explicitly rotates or flips it.
- Hover, neighbor edits, forcing, Auto Complete and hole filling must never refit or hide existing markings. Leave a broken line visible at the seam. Preserve markings across copy, undo, save, reopen and export. Explicit layer controls change visibility only.
- Use `matchingPose` only for geometric comparisons that ignore decorations. Preserve all 8 Ammann–Beenker and 12 Socolar turns. A rhomb half-turn can preserve every bar while changing the vertex arrows.
- Hovering with the brush may offer alternative fits. Drag and paste must preview the held pose. Commit exactly that preview or reject the entire drop. Never substitute a legal orientation. Test single tiles and groups in Strict and Defect modes.
- Read fixed markings with `AmmannGrid(placed:)`. Fit only newly generated patches. Open exact legacy imports as protected copies. Prompt only when adopting saved rotations for missing markings. Never infer missing registrations from tile order. With `fixedA1 == true`, missing `a1` means the tile’s own rotated motif. Test a broken seam through save, reopen and another neighbor edit. See [board compatibility](Docs/BoardCompatibility.md).
- Apply background work only to the tab, family, revision and settings it analyzed. Auto Complete may only append mutually compatible additions. Undo the cascade with its initiating placement. Test cancellation, undo and switching tabs mid-calculation.

- Keep format 4 separate from earlier sessions. Test cancellation, protective Save As, relaunch and recovery with isolated defaults. Preserve all stored claims. Missing pre-fixed registrations require explicit consent and a persistent warning. Legacy export must pass exact readback.
- Stampfli inflation uses one wheel per occupied vertex plus the local face substitutions. Keep gap filling separate. A disconnected patch or a hole elsewhere must never change a child.

## Conversions

- Read the primary constructions before changing a map. State which decorations it relates. Test determined interiors separately from boundaries, holes and defects. A successful round trip alone does not prove mutual local derivability. See [conversion checks](Docs/ConversionChecks.md).
- Check markings in both directions for P3 ↔ P2, Ammann–Beenker ↔ Boyle’s C4 and Socolar ↔ Boyle’s F4. Include the separate φ-scaled P2 → P3 map. Equal polygons or tile counts alone cannot establish correctness.
- Use the actual source markings. Verify the correspondence for that map and check destination seams, including both Boyle patterns even when hidden. Keep local matching, optional line extrapolation and display settings independent.
- Preserve the source. Report ambiguous or lost boundary data. Never silently replace a defect with a fresh fit. Compare the whole board up to one translation, including disconnected components.
- Open partial Boyle results in detached copies. Retain source occupancy and the common alignment, invalidate the record on edits to either side and test restore through Undo and save/reopen.
- Explain uncertain conversions in a popup with Cancel as the default. Require explicit confirmation to use the exact preview. Verify that stale previews cannot apply and one Undo restores both boards.

## Inflation and forcing

- Ammann–Beenker and Socolar inflation is the union of independently substituted marked tiles. Use Socolar (1989), Fig. 1(b,c), with the keys of Fig. 5. Never choose children by fitting a projection or filling the rim. Keep the independent window comparison in tests. See [marked inflation](Docs/Verification.md#what-determines-an-inflation).
- Verify that inflation commutes with splitting a patch into single tiles. Test disjoint islands beyond any shared projection, both hands, all rotated motifs and exact agreement on shared children. Stop on contradictory keys. Never treat the outline alone as a unique marked tile.
- At an exposed edge or hole, withhold any completion with multiple possible markings. Keep the children determined by placed parents. For Ammann–Beenker and Socolar, forced moves and Auto Complete require one fully marked fit. Find fill must establish one complete marked filling across all inventories. Compare complete vertex keys even at point contacts, directed edge arrows and A1 crossings. A timeout is unresolved.
- Delete an interior tile, restore it through each tool and compare the entire next marked inflation to the original. Also test two distinct markings of one exposed footprint. Neither alternative may change the children of existing tiles.
- Never refit marked children between steps. Preserve any earlier warning in a batch. Confirm any unverified result before replacing the patch, default to Cancel and let one Undo restore the source.
- If numerical precision cannot resolve line inference, withhold the round and explain why. Never report uncertainty as a contradiction or silently switch to local forcing.

## Architecture and conventions

- Swift Package Manager, no external dependencies. Keep AppKit and SwiftUI out of PenroseCore. Use Core Graphics for canvas drawing. Keep view transforms separate from tile data.
- Tile vertices use the integral basis 1, ζ, ζ², ζ³ with ζ = exp(2πi/n). For Penrose, n = 10, ζ⁴ = ζ³ − ζ² + ζ − 1. Use n = 8 for Ammann–Beenker and C4 and n = 12 for Socolar, square–triangle and F4. One turn is 360°/n counterclockwise in a y-up plane. Use lattice equality for incidence. Convert to screen points for display and pointer input. Never repeatedly round already-snapped vertices.
- P3 rhombs have unit edges. Along a counterclockwise walk the signed tag gives the number of arrowheads and the sign gives agreement with traversal.
- P2 kites and darts have long edge 1 and short edge 1/φ. Positive tags run from T to H, with magnitude 1 for long and 2 for short. All coincident labels matter.
- Ammann–Beenker and Socolar Strict placement checks complete vertex keys at every contact, directed edge arrows and A1 crossings in addition to the vertex stars. A star alone never certifies a marked fit. Square–triangle uses the undecorated vertex stars.
- Use the same local marked fits for Strict hover, manual placement, forcing and hole search. A person can pick any compatible fit. Automatic placement requires uniqueness. Check rigid moves, rotations, pasted groups and their internal contacts with the same rule. Keep explicit Defect placements visible and unchanged. Test both modes with hidden layers.
- Latham Boyle’s C4 and F4 use two tile-local patterns and cut polygons with edge directions in half steps. Keep their edge-symbol tests independent of the line checks. A set of individually compatible candidates can conflict when taken together. Preserve the angular positions of gaps.
- Strict mode checks local compatibility only. Do not claim global extendibility. Defect mode allows mismatched decorations. Both reject overlap and partial edge contacts.
- Favor direct manipulation, clear hover previews and undo. Keep coordinates and detailed math in contextual inspection. Marking visibility must never change legality.

## Scientific verification

- Correctness takes priority over speed. A clean rendering, a locally legal patch or matching tile counts cannot certify a construction. Compare exact footprints and individual decorations. Use an independent geometric or combinatorial check where possible.
- Reorder the same stored tiles, translate by a single lattice vector, and rotate the markings with them. Distinguish a harmless change in enumeration from a changed answer. Check both common translations and distant components. Never remove a disagreement by relaxing a tolerance just to pass a test.
- Exercise broken seams, missing tiles and holes as well as complete examples. Document the domain and limitations of each check. Escalate changes to mathematical rules to the user with the smallest reproducible example.

## Verify

- `swift run PenroseChecks` runs mathematical regression tests. `swift run Penrose --check-ui` exercises the native app in an isolated document. `bash Scripts/build.sh` builds and verifies the local release bundle.
- Use [the feature checklist](Docs/Verification.md) for broader audits. Run the stress suite after changing scientific operations, rendering or persistence.
- Exercise all seven families, invalid drops, edge snapping, rotations, dragging, deletion, undo/redo, pan/zoom and reopening a saved patch. Check markings at multiple zoom levels.
- Compare exact tile data and rendered marks for legal and broken seams. For performance changes, compare cached and direct rendering at native resolution during pointer motion and at rest. Test zoomed-out P3 at 500 and 501 tiles with marks enabled.
- Use isolated test windows. Leave the user’s running copy and boards alone. Keep personal data, local paths, secrets and build products out of Git. Review screenshots for unrelated windows and metadata.
- Keep the GitHub `Penrose checks` workflow disabled unless the user requests otherwise. Follow [RELEASING.md](RELEASING.md) for authorized releases.
