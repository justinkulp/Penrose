# Penrose

Native macOS tabletop for Penrose tilings, for play and mathematical investigation.
Keep this repository self-contained and separate from research notes. Work locally.
Do not publish, push, sign with a personal identity, or add telemetry without consent.

## How we work

- One coordinator owns the design, shared interfaces, integration, build, and release. Delegate independent work in parallel, especially geometry, native drawing, and verification. Assign disjoint files before editing and agree on conventions first.
- Have a different agent check mathematical changes with examples computed independently. A test that repeats the implementation's algorithm is weak evidence.
- For long independent experiments, use separate Git worktrees. Do not overwrite concurrent edits or move the user's active branch.
- Deliver small playable milestones. Give concise progress updates and report exactly what was run. Keep math explanations terse. Prefer formulas and short bullets.
- Check the app locally before handing over. Ask for design feedback at playable milestones. Update README controls and tests alongside behavior changes.

## Placed tiles are fixed

- Treat the position, orientation, face, arrows and Ammann lines of every placed tile as scientific data. Only an explicit user edit may change the affected tiles. Snapping a moved tile or patch translates it rigidly unless the user explicitly rotates or flips it.
- Hover, neighbor edits, forcing, Auto Complete and hole filling must never refit or hide existing markings. Leave a broken line visible at the seam. Preserve markings across copy, undo, save, reopen and export. Explicit layer controls change visibility only.
- Test changes against both compatible and broken seams. Check exact tile data and the rendered markings, including when an edit crosses a rendering threshold.

## Architecture and conventions

- Swift Package Manager, no external dependencies. Keep AppKit and SwiftUI out of PenroseCore. Use Core Graphics for canvas drawing. Keep view transforms separate from tile data.
- Tile vertices use the integral basis 1, ζ, ζ², ζ³ with ζ = exp(2πi/n). For Penrose, n = 10, ζ⁴ = ζ³ − ζ² + ζ − 1. Use n = 8 for Ammann–Beenker and C4 and n = 12 for Socolar, square–triangle and F4. One turn is 360°/n counterclockwise in a y-up plane. Use lattice equality for incidence. Convert to screen points for display and pointer input. Never repeatedly round already-snapped vertices.
- P3 rhombs have unit edges. Along a counterclockwise walk the signed tag gives the number of arrowheads and the sign gives agreement with traversal.
- P2 kites and darts have long edge 1 and short edge 1/φ. Positive tags run from T to H, with magnitude 1 for long and 2 for short. All coincident labels matter.
- Ammann–Beenker, Socolar and square–triangle check undecorated vertex stars. Latham Boyle’s C4 and F4 use two tile-local patterns and cut polygons with edge directions in half steps. Keep their edge-symbol tests independent of the line checks. A set of individually compatible candidates can conflict when taken together. Preserve the angular positions of gaps.
- Strict mode checks local compatibility only. Do not claim global extendibility. Defect mode allows mismatched decorations. Both reject overlap and partial edge contacts.
- Favor direct manipulation, clear hover previews and undo. Keep coordinates and detailed math in contextual inspection. Marking visibility must never change legality.

## Verify

- `swift run PenroseChecks` runs mathematical regression tests. `swift run Penrose --check-ui` exercises the native app in an isolated document. `bash Scripts/build.sh` builds and verifies the local release bundle.
- Exercise all seven families, invalid drops, edge snapping, rotations, dragging, deletion, undo/redo, pan/zoom and reopening a saved patch. Check markings at multiple zoom levels.
- Keep generated apps and build products out of Git. No user data, absolute machine paths or secrets in commits.
