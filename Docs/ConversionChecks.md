# What a conversion checks

## Local uniqueness

Fix the two decorated tilings, their alignment and a pair of inverse local maps. A complete source neighborhood of radius R determines the target at its center. If the inverse has radius S in the same coordinates, a source neighborhood of radius R + S suffices for a round trip there. This assumes the patch comes from the tiling space on which the maps are inverse. An exposed edge, a hole or an arbitrary defect can remove that guarantee. See [the definition of local derivability](https://www.mdpi.com/2073-8994/4/4/566).

[Gähler, §4](https://www.math.uni-bielefeld.de/~gaehler/papers/stlouis92.pdf#page=5) relates Socolar and shield tilings with corresponding decorations, and also their undecorated versions. [Gähler and Kellendonk, p. 440](https://www.math.uni-bielefeld.de/~gaehler/papers/icq7cohom.pdf#page=3) explain why bare Ammann–Beenker and Socolar geometry alone cannot locally recover all the matching-rule decorations they study. A conversion that discards the source markings can therefore lose essential information.

## Penrose maps

- **Unit Penrose map.** [De Bruijn, §2](https://new.math.uiuc.edu/oldnew/quasicrystals/papers/debruijnPenrose.pdf#page=5) describes the rhomb and kite–dart construction. Regression tests compare oriented edges, seam endpoints and coverage by collinear bar segments where the corresponding faces survive. Completing a half-kite can extend a bar at the rim.
- **Separate ×φ map.** Test the scaled diagonals, directed short edges and resulting seams. Scaling a source bar need not place it on a target bar.

A missing face can become invisible when neighboring half-tiles are completed. The preview compares hole counts and checks for extra recovered tiles touching a hole. It reports ordinary outer completions separately. For the scaled map it checks additional darts encoded by adjacent thick rhombs.

## Boyle conversions in 0.9.6

Penrose reads each placed tile in its own orientation. Both Strict and Defect reject incompatible contacts during conversion. Checks include the native edge arrows, complete vertex keys and A1 crossings, and the Boyle edge symbols and both line patterns, even when hidden.

- **Ammann–Beenker ↔ C4.** A vertex key specifies an octagon orientation. Directed edge signs specify the double arrows on the cut square or rhomb. The inverse checks the cut chords too. When several faces share a missing octagon, they must admit the same orientation there. The hypothetical octagon stays off the source board.
- **Socolar ↔ F4.** In F4 units a Socolar step transforms by α = (1 + exp(iπ/6))/√3. A single translation must align every component. Each Socolar vertex maps to a triangle centroid. The source and sink of the long arrows together identify the full key. Black and cyan marks on squares and shields encode sectors and edge signs. A rhomb requires a compatible pair of triangles.
- **Incomplete F4 faces.** A face missing a corner triangle can still supply sectors and signs. Penrose keeps that evidence for a separate inverse check using the original occupied triangle and dodecagon sites, withholding their original poses. Only fully supported Socolar faces appear in the working copy.

### What a partial result means

A joint assignment must satisfy all shared constraints. Penrose withholds a piece if two assignments give it different markings. A search limit leaves the question unresolved. An incompatible patch, a missing encoding or an empty supported result stops the forward conversion.

Even after an earlier warning, Penrose tries to convert the preview back on its own. It compares the marked pieces up to a common translation and reports omissions, additions and changed boundary edges. Recovering a patch with the original occupied sites can succeed even when the preview alone loses information.

**Open Partial Copy…** opens the supported result in a separate tab after confirmation. Amber in the preview identifies source pieces at risk. **Statistics → Show preserved source** switches to the stored source. Editing either board clears the conversion record. There is no automatic propagation of edits between the two boards.

### Regression examples

- For the C4 example, the supported assignments agree on 20 of 25 native faces. Reversing the input must preserve those same marked faces.
- In the Socolar example, 24 F4 pieces have multiple possible markings. The other 316 recover all 81 marked parents. Conversely, removing a Socolar rhomb while leaving its corner triangles encoded can make the return trip add that rhomb. The preview must warn.

## Limits of the line comparison

[Boyle and Steinhardt, §VI](https://arxiv.org/pdf/1608.08215#page=28) discuss two patterns with a relative angle π/n, giving 22.5° for n = 8 and 15° for n = 12. They defer the detailed construction. The relative angle alone fixes no line offsets.

Penrose compares A1 bars to midlines of successive parallel red lines separated by 1/√2 in Boyle units, with a tolerance of 10⁻⁴. This **empirical** comparison supplies a diagnostic only. It never selects or discards a marking.

The finite solver has no proved derivation radius for these particular double decorations. A passing check establishes consistency on the tested patch. It cannot certify every extension or prove that the chosen correspondence is the intended one.
