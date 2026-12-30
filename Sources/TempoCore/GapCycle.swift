public enum GapCycle {
    public static let random = -1
    public static let options = [0, 1, 2, 4, random]
    public static let lengthOptions = Array(1...8)

    public static func restoredLength(savedBars: Int?, legacyBeats: Int?, beatsPerBar: Int) -> Int {
        if let savedBars { return min(8, max(1, savedBars)) }
        guard let legacyBeats else { return 1 }
        let beats = max(1, legacyBeats)
        let bars = (beats - 1) / max(1, beatsPerBar) + 1
        return min(8, max(1, bars))
    }
}
