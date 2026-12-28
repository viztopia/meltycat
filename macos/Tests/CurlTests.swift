import CoreGraphics

// A curl under way as the cat nods off is finished, and none begins while it sleeps.
func curlTests() {
    var reference = Driver(seed: 19)
    _ = reference.still(1)
    let awake = (0..<22).flatMap { _ in reference.jiggle(1) }
    guard let middle = awake.firstIndex(where: { $0.curl > 0.5 }) else { return check(false, "curl: an awake cat curls its tail") }
    // The last move comes six seconds and a little before the curl is at its height, so the eyes shut in the midst of it.
    let moves = middle + 20 - 6 * 60
    check(moves > 60, "curl: the first one comes late enough, \(middle)")
    var d = Driver(seed: 19)
    _ = d.still(1)
    _ = d.run(Double(moves) / 60) { CGPoint(x: 56 + ($0 % 60 % 2 == 0 ? 0 : 3), y: 53) }
    let nods = d.still(9)
    check(nods.contains { $0.alert == 0 && $0.curl > 0.4 }, "curl: goes on with the eyes shut")
    let steps = zip(nods, nods.dropFirst()).map { abs($1.curl - $0.curl) }
    check(steps.max()! < 0.03, "curl: never jumps as the cat nods off, \(steps.max()!)")
    check(nods.map(\.curl).max()! > 0.99, "curl: reaches its height")
    check(d.still(26).allSatisfy { $0.curl == 0 }, "curl: none begins in a light sleep")
}
