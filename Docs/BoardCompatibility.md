# Saved boards across releases

## Format 4 (introduced in Penrose 0.9.6)

Penrose saves **format 4**. This protects explicit Socolar key sectors, per-corner claims and conversion records from readers that would discard them. The workspace includes all seven boards that have been visited. Local filenames, tab history and recovery snapshots stay on the Mac.

### Opening an earlier file

- Penrose 0.9.6 asked before every format 1–3 import. Penrose 0.9.7 opens an exact copy quietly and keeps the original protected. A newly created compatibility export also uses format 3.
- Reopening the same unchanged source selects its unchanged copy. Editing the copy marks it unsaved. If the original moves or changes, Penrose asks before closing the copy.
- Saved coordinates, turns, hands, registrations and conflicting marks stay in place. With `fixedA1` true, an absent `a1` means the tile’s own rotated markings. Earlier Socolar arrows can look different under the corrected convention introduced in 0.9.5.
- When a file lacks the fixed-markings flag and some registrations, the alert counts the affected Ammann–Beenker and Socolar tiles. Cancel is the default. **Use Rotations in Copy** explicitly adopts the stored turns for those tiles. Their historical arrows and lines cannot be verified. No component fit runs at import. Statistics keeps the affected counts, even after saving and reopening.
- Use **Save Boards As…** with a new name or location. Penrose encodes and checks the whole workspace before writing. Earlier and newer formats are protected from replacement. The new file opens normally thereafter. If you need to see a historical rendering, open the untouched original in its original app version.

### Earlier sessions

**Later** leaves the earlier session available in **File → Import Earlier Session…** and suppresses further launch prompts. Penrose keeps the original autosave in its own storage. Unreadable tabs are identified by position. Other readable tabs can still be imported. On relaunch, a file replaced by an incompatible version leaves a detached local snapshot. Penrose backs up a damaged current session before recording the surviving tabs.

### Sharing with 0.9.5

**File → Export Copy for 0.9.5…** creates a new format 3 file. Penrose checks exact board and display data on readback. It refuses extended Socolar keys, conversion records or an import with unverified rotations. The import history stays in the modern workspace. Use a PDF or SVG to share a figure without converting the workspace.

## Penrose 0.8

Penrose reads workspace formats 1 through 3. Opening C4 or F4 for the first time creates a version 3 workspace, even if the active board later changes back to P3. Penrose 0.7 reads versions 1 and 2. Penrose 0.8 imports the old autosave and writes to its own slot. Saving a file under a new name keeps the original available to 0.7.

## Penrose 0.9.0

The board keys, file versions and lattice coordinates are unchanged. Older C4/F4 files with no explicit layer settings still show both patterns. Newly created boards save their initial hidden layers explicitly. Line extrapolation is a temporary analysis setting.

The original 8-fold square uses the existing turn field for all eight orientations. Older readers can reduce these to the same two physical footprints, losing the extra orientation on re-save. On opening an old isolated 45° square, its A1 pattern may change because it now rotates with the square. Connected components still fit a single A1 phase.

## Penrose 0.9.1

Each tab saves a workspace in the existing JSON format. The tab order, file paths and per-tab history stay out of the file. Duplicating a tab copies all its current boards and settings to a new unsaved workspace.

The local session imports the previous autosave once and leaves the original intact. On relaunch, clean file tabs reload from disk. Unsaved changes take priority. If a file is missing or unreadable, the last local copy opens with an unsaved indicator.

## Penrose 0.9.2

The two F4 vertex names in format 3 now load as opposite faces of a single tile. Penrose still writes both names so older versions can recover the correct face.

Socolar squares use the existing turn field for all twelve orientations. Earlier versions can discard the extra marking orientation when saving again. A conversion replaces the destination board in the current tab. Duplicate the tab first to keep both original boards.

## Fixed tile markings

Penrose 0.9.5 keeps the 0.9.4 file format and the stored registrations. Socolar now draws complete key sectors and reverses the displayed edge arrows to follow the published convention. Strict checks the full markings on Ammann–Beenker and Socolar boards. Contacts accepted by older versions can now appear as defects and block inflation. Opening a 0.9.4 board leaves those contacts in place.

Penrose 0.9.4 retains formats 1–3. A workspace with `fixedA1` set to true stores each Ammann–Beenker and Socolar tile’s turn and, when needed, its local projection in `a1`. A tile without `a1` uses its ordinary rotated markings. Reopening the file preserves any discontinuities between tiles.

Some older files did not store the projected markings. When reading one, Penrose 0.9.4 and 0.9.5 reconstructed the previous projection once per connected component and keeps that result with each tile. Where no shared projection existed, each tile gets its own visible markings. The original file stays untouched until you save.

This historical reconstruction could depend on the order of tiles in a legacy file. Inspect the keys and bars before using a reconstructed board as a scientific reference. Once the markings are fixed, reordering the tiles preserves them.

Earlier app versions may discard these fields and reduce the turns on hexagons and rhombs when saving again. Penrose 0.9.3 and 0.9.4 share the same tab session. Save a separate 0.9.4 file before switching back.

## Longer-term proposal for review

Record **file format** once per workspace. Record **geometry**, **matching rules** and **decoration versions** per board. One file can then keep a historical C4 patch alongside a current P3 patch. Store the exact tile data, orientations, handedness and any line phase needed to reproduce the patch. Keep color choices and seasonal appearance independent of the mathematics.

### Opening an older file

- If only the storage format changed, read it normally. Leave the original file untouched.
- If the mathematics changed, open with the saved rules where available. Show a small **Original rules** badge with **Compare**.
- In Compare, keep coordinates fixed and highlight moved lines, changed contacts, and new or resolved defects. Distinguish pre-existing defects. Never silently rotate, flip or move tiles.
- Offer **Keep Original Rules** and **Upgrade a Copy…**. The upgrade writes a new file and verifies that it reopens before changing the active workspace.
- If an older rule set is unavailable, show a read-only preview saved with the board. Offer **Recover Geometry as a Copy…** only when the geometry can be decoded. Older files without a preview may require their original app version.
- A future or unknown version should show the required version and a link to updates. Preserve unreadable data and allow other supported boards to be recovered separately.

### Example

> **The F4 markings have changed.** Your original board is intact. Compare both versions to see which lines moved and whether any contacts changed.

A display-only change should report no new defects. A change in placement rules should show precisely which contacts changed. Neither should silently alter a research result.

### Sharing with an older Mac

Offer **Save Compatible Copy…** with a target app version. List any boards or settings that would be omitted. For example, a copy for 0.7 can contain the original five boards, with a warning that C4 and F4 will be left out. Offer PDF or SVG for someone who only needs to view the figure.

### Regression checks

Keep small fixtures from each released format, including a deliberate defect and both mirrored and unmirrored decorations. Test round trips, comparison results, recovery from unavailable rules, unknown versions and preservation of the original file and autosave.
