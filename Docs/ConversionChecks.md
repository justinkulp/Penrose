# What a conversion checks

## Local uniqueness

Fix the two decorated tilings, their alignment and a pair of inverse local maps. A complete source neighborhood of radius R determines the target at its center. If the inverse has radius S in the same coordinates, a source neighborhood of radius R + S suffices for a round trip there. This assumes the patch comes from the tiling space on which the maps are inverse. An exposed edge, a hole or an arbitrary defect can remove that guarantee. See [the definition of local derivability](https://www.mdpi.com/2073-8994/4/4/566).

[Gähler, §4](https://www.math.uni-bielefeld.de/~gaehler/papers/stlouis92.pdf#page=5) relates Socolar and shield tilings with corresponding decorations, and also their undecorated versions. [Gähler and Kellendonk, p. 440](https://www.math.uni-bielefeld.de/~gaehler/papers/icq7cohom.pdf#page=3) explain why bare Ammann–Beenker and Socolar geometry alone cannot locally recover all the matching-rule decorations they study. A conversion that discards the source markings can therefore lose essential information.

## Checks in Penrose

- **Unit Penrose map.** [De Bruijn, §2](https://new.math.uiuc.edu/oldnew/quasicrystals/papers/debruijnPenrose.pdf#page=5) describes the rhomb and kite–dart construction. Regression tests compare oriented edges, seam endpoints and coverage by collinear bar segments where the corresponding faces survive. Completing a half-kite can extend a bar at the rim.
- **Separate ×φ map.** Test the scaled diagonals, directed short edges and resulting seams. Scaling a source bar need not place it on a target bar.
- **Ammann–Beenker ↔ C4.** Match the vertex keys to octagon orientations and the edge signs to double arrows on the cut faces. Compare the restored faces at the same lattice positions.
- **Socolar ↔ F4.** Associate each Socolar vertex with a triangle centroid. The source and sink of the three long arrows together give the full vertex key. In F4 units a source step transforms by α = (1 + exp(iπ/6))/√3. One common translation may align the board. Different lattice corrections for separate components change their relative positions and trigger a warning.
- **Both Boyle maps.** Test both red and blue contacts even when a layer is hidden. When no earlier warning applies, compare the returned A1 segments and arrows or the full decorated Boyle pieces. A different starting corner can change arrows even when every bar agrees.

The inverse Boyle maps compare native poses and the finite marked motifs at each footprint with the supplied keys, signs and line evidence. Changing the order of unrelated faces must leave the recovered keys unchanged. The conversion checks compare the marks through the return trip.

For P3 and P2, a missing face can become invisible when neighboring half-tiles are completed. The preview checks changes to the hole count and tests for extra recovered tiles touching a hole. It reports ordinary outer completions separately. For the scaled map it checks additional darts encoded by adjacent thick rhombs.

## Limits of the line comparison

[Boyle and Steinhardt, §VI](https://arxiv.org/pdf/1608.08215#page=28) discuss two patterns with a relative angle π/n, giving 22.5° for n = 8 and 15° for n = 12. They defer the detailed construction. The relative angle alone fixes no line offsets.

Penrose tests an **empirical** correspondence for its reconstructed motifs. In the local target pieces it compares A1 bars to midlines of successive parallel red lines separated by 1/√2 in Boyle units, with a tolerance of 10⁻⁴. The solver can use those gaps to distinguish candidate F4 face orientations. This check affects conversion previews only. The placement rules are unchanged.

The finite solver has no proved derivation radius for these particular double decorations. A passing check establishes consistency on the tested patch. It cannot certify every extension or prove that the chosen correspondence is the intended one.
