// A guest that has just taken the stage starts once the cat is ready for it. It doesn't know it is waiting, and the
// stage doesn't know what the cat is busy with.
struct StageOpening {
    private var wasTaken = false
    private(set) var holding = false

    mutating func update(taken: Bool, ready: Bool) {
        if taken && !wasTaken { holding = true }
        if !taken || ready { holding = false }
        wasTaken = taken
    }
}
