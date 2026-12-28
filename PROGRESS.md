# Penrose progress

Develop locally. The GitHub repository is public. Push milestones and publish signed updates only with consent. The running copy may contain the user's current work. Do not quit it automatically. Use the isolated UI check in AGENTS.md.

- Penrose 0.9.7 (build 19) includes seven boards, the optional folder tree (⌘B), preferences, scroll cycling, inflation, three conversion pairs, forced moves, hole search, P3 decapods and PDF/SVG export.
- A toggles lines. The Ammann–Beenker and Socolar boards now default to the refined Boyle–Steinhardt A1 decoration. Their Markings menus retain the earlier overlays. The Stampfli square–triangle board retains edge colors.
- The experimental C4 and F4 boards have independent red and blue patterns and local edge checks. New saves use format 4. Earlier boards open as protected copies. See [saved boards](Docs/BoardCompatibility.md).
- The decapod builder grows ten outward worms of length 2–10,000. The canvas caches placed tiles at native resolution. Drag the scrollbars or hold Space while scrolling to pan.
- The welcome card opens release notes. The seasonal Dock icon defaults to December 23 through January 2. The Cheer skin is opt-in. Leave the running version open for the user to save and reopen.

## Changes in 0.9.7

- Long titles get more space in the selected tab. Dragging accounts for the different tab widths.
- Exact imports of earlier files open quietly. Reopening an unchanged file selects its unchanged copy. Missing markings still require confirmation.

## Changes in 0.9.6

- The migration alert, protected original files, earlier session import and checked 0.9.5 export are described in [Board compatibility](Docs/BoardCompatibility.md).
- Socolar supports all 308 fully marked face assignments. Both conversion pairs with Boyle boards withhold uncertain marks. Partial results keep the original in a separate tab.
- Stampfli inflation leaves boundary completion separate. Find fill requires a unique result and checks the complete batch again before placement.

## Changes in 0.9.5

- Strict manual placement on Ammann–Beenker and Socolar checks keys, arrows and A1 crossings even when hidden. Tab cycles compatible marked fits. Defect permits conflicting contacts and shows them in red.
- Auto Complete and Find fill require a unique fully marked fit on Ammann–Beenker and Socolar. Use Inspect for complete key angles. Inflation takes only the marked tiles already present. Place any desired unique fills before inflating.

- [Feature verification](Docs/Verification.md) covers placement, forcing, persistence and rendering. The 8- and 12-fold marked substitutions use local rules. Socolar now shows the published key sectors. The F4 map reads both the source and sink of the triangle arrows.
- Returning a dragged tile to its origin preserves its exact lattice position and history. Low-zoom centers and Shift-dragging empty space no longer start unintended placements.
- Inflation preserves local markings and stops on conflicting keys. The preview warns about changes in hole count. Unreliable line calculations pause forced moves and explain the precision limit.
- All three Penrose conversion paths check for hidden changes to holes. The inverse Boyle maps use local arrow evidence independently of input order.
- C4 and F4 conversions use the placed markings and check the return trip. Uncertain previews require confirmation. The unit Penrose inverse warns about lost boundary kites.
- [Conversion checks](Docs/ConversionChecks.md) records the scope of the published results and the experimental line comparison.

## Changes in 0.9.4

- Dragging and pasting preserve each tile’s face, angle and markings. Socolar hexagons and rhombs have twelve turns. Ammann–Beenker rhombs have eight.
- Each tile keeps its A1 lines and arrows through neighbor edits and save/reopen. A broken seam stays visible. The local vertex-star checks are unchanged.
- Large rhomb boards keep enabled markings at low zoom. Auto Complete can only append to the board revision it analyzed.

## Changes in 0.9.3

- S selects a patch. Drag it, cut it with ⌘X or inspect it with I. R and ⇧R replace Q/E for rotation. E selects Erase. ⌘P opens the PDF and SVG export options.
- Settings includes Controls, per-tiling colors in Appearance, and one Lifetime tab for local statistics and six achievements.
- The forced moves bar offers Auto Complete and a control to locate line conflicts. Supported boards can preview up to 12 inflation steps in one operation.

## Changes in 0.9.2

- Shift-click selects a patch. ⌘C and ⌘V copy it between boards of the same family. Rotate the preview with Q or E and click to place it.
- Patch → Convert pairs Ammann–Beenker with C4 and Socolar with F4. The preview reports ambiguous decorations and boundary losses.
- M shows fitted arrows on Ammann–Beenker and projection arrows on Socolar. Socolar squares have twelve turns. The F4 vertex flips with F.

## Changes in 0.9.1

- Each tab is a workspace with independent boards, history and view. ⌘T creates a tab. Control-Tab cycles tabs. Drag a tab to reorder it or right-click to duplicate its current state.
- Files open in tabs. Revert to Saved supports undo. The session restores open tabs, including unsaved changes, and preserves the 0.9.0 autosave.

## Changes in 0.9.0

- Statistics, Examples, Appearance, contextual tips and optional Q/E rotation are in the tabletop. Free Ammann–Beenker squares now show eight decorated orientations.
- F flips a mirrorable tile. ⇧F fits the board. Shortcut labels follow the active keys and can be hidden.
- C4 and F4 use Latham Boyle’s later markings. Both faces are available on a drag. New boards start with red and blue lines hidden.
- Patch → Extend Ammann lines tests across gaps on P2, P3, C4 and F4. Local checks remain the default. The Star example gains five thin rhombs under extrapolation.
- Patch → Extend around defects protects open P3 decapods and flags conflicting placements. The optional --all-decapods check covers one exterior round on all 1,024 words at L = 2.

## Roadmap before 1.0

- [x] Prepare the local Git repository with screenshots, installation instructions, release notes and read-only GitHub Actions checks.
- [x] Build ad-hoc signed universal Mac ZIPs and verify both architectures. GitHub-only distribution, no paid Apple enrollment or notarization.
- [x] Add the Updates settings tab. Sparkle builds include Check for Updates and separate opt-ins for checks and installation. Ordinary local builds stay offline.
- [x] Rehearse signing and verification locally. Sparkle rejected the modified ZIP and feed. In an isolated test, 0.7.0 restored all five boards, Recents and preferences written by 0.6.1.
- [x] Configure one public repository for source, GitHub Releases and GitHub Pages. The permanent Sparkle signing key stays in Keychain. See [RELEASING.md](RELEASING.md).
- [x] Build the first update-enabled release and verify the ZIP and feed signatures with the embedded public key.
- [ ] Check first launch from a browser download on clean Apple silicon and Intel Macs.
- [ ] Test a live upgrade between two signed releases. Confirm boards and preferences survive installation and relaunch.

Share the [GitHub release](https://github.com/justinkulp/Penrose/releases/latest). Local builds and `-manual.zip` packages require manual updates. GitHub releases from 0.7.0 onward can update through Sparkle.

To resume, inspect `git status` and the recent history, preserve work in progress, then run the checks in [AGENTS.md](AGENTS.md). Rebuild Penrose.app at each playable milestone. Keep settings separate from saved patches.
