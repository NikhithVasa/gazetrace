import Foundation

public enum Band: String, Sendable { case low, typical, high }

/// Coarse adult silent-reading reference ranges (orientation, not clinical cut-offs).
public enum Reference {
    public static let wpm = (200.0, 300.0)
    public static let fixationsPer100 = (70.0, 110.0)
    public static let avgFixationMs = (200.0, 260.0)
    public static let regressionRate = (10.0, 20.0)
    /// spontaneous blink rate while reading is typically lower than at rest (~4–15/min)
    public static let blinksPerMin = (4.0, 15.0)
    public static func band(_ v: Double, _ r: (Double, Double)) -> Band { v < r.0 ? .low : (v > r.1 ? .high : .typical) }
}

public enum PlainSummary {
    public static func make(_ a: Analysis, binocular: BinocularMetrics? = nil) -> [String] {
        let m = a.metrics
        var out: [String] = []
        let wb = Reference.band(m.wpm, Reference.wpm)
        out.append("You read about \(Int(m.wpm.rounded())) words per minute, " + (wb == .typical ? "which is in the usual range for adult silent reading." : wb == .low ? "slower than the usual adult range — careful reading, an unfamiliar text, or tracking noise can all do this." : "faster than the usual adult range, which often means skimming."))
        let fb = Reference.band(m.fixationsPer100, Reference.fixationsPer100)
        out.append("Your eyes stopped \(Int(m.fixationsPer100.rounded())) times per 100 words, for about \(Int(m.avgFixationMs.rounded())) ms each. " + (fb == .high ? "More stops than typical means smaller steps through the text." : fb == .low ? "Fewer stops than typical means you took in more per glance." : "That is a typical pattern."))
        let rb = Reference.band(m.regressionRate, Reference.regressionRate)
        out.append("\(Int(m.regressionRate.rounded()))% of eye movements went backwards (\(m.regressionCount) within a line, \(m.lineRegressionCount) back to an earlier line). " + (rb == .high ? "Frequent look-backs can signal re-reading for comprehension, losing your place, or difficulty decoding words." : "Everyone looks back sometimes; this is within the usual range."))
        out.append("You made \(m.returnSweeps) return sweeps to the start of the next line across \(a.lines.filter { $0.fixations > 0 }.count) lines.")
        let big = a.saccades.filter { $0.kind == .lineRegression }.map { a.fixations[$0.from].line - a.fixations[$0.to].line }.max() ?? 0
        if big >= 2 { out.append("At one point you jumped back \(big) lines and then read down again — shown in orange on the scanpath.") }
        if let b = binocular {
            out.append("You blinked \(Int(b.blinksPerMin.rounded())) times per minute while reading. The two eyes' gaze points differed by about \(Int(b.meanDisparityPt.rounded())) pt on average — a rough look at binocular coordination that only the TrueDepth camera can give.")
        }
        return out
    }
}
