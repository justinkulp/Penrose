#if DEBUG
import PenroseCore

func runInspectionChecks() {
    // Adjacent unit squares with different starting corners in Z[ζ₈].
    let left = Tile(.octSquare)
    let right = Tile(.octSquare, at: Vertex(2, 0, 0, 0, order: 8), turn: 2)
    let summary = InspectionSummary([left, right])
    precondition(summary.vertexCount == 6 && summary.counts == [.octSquare: 2])
    precondition(InspectionCoordinates.single(left) ==
        "0\t0\t0\t0\n1\t0\t0\t0\n1\t0\t1\t0\n0\t0\t1\t0")
    let rows = InspectionCoordinates.table([right, left]).split(separator: "\n")
    precondition(rows.count == 9 && rows.allSatisfy { $0.split(separator: "\t").count == 10 })
    precondition(rows[1] == "1\toctSquare\t8\t90\tfalse\tA\t2\t0\t0\t0")
    precondition(rows[4] == "1\toctSquare\t8\t90\tfalse\tD\t1\t0\t0\t0")
    precondition(rows[6] == "2\toctSquare\t8\t0\tfalse\tB\t1\t0\t0\t0")

    // An F4 triangle has three edges plus two corner cuts per vertex.
    let vertex = Tile(.f4Dodecagon, mirrored: true)
    let triangle = Tile(.f4TriangleB, at: Vertex(4, 0, 0, 0, order: 12), turn: 3)
    let f4 = InspectionSummary([vertex, triangle])
    precondition(f4.counts == [.f4Dodecagon: 1, .f4TriangleB: 1] && f4.vertexCount == 21)
    let numbered = InspectionCoordinates.table([vertex, triangle]).split(separator: "\n")
    precondition(numbered.count == 22 && numbered[12].hasPrefix("1\tf4Dodecagon\t12\t0\ttrue\t12\t"))
    precondition(numbered[13].hasPrefix("2\tf4TriangleB\t12\t90\tfalse\t1\t"))
    print("✓ Selection inspector counts exact vertices and preserves tile order, pose and shared coordinates")
}
#endif
