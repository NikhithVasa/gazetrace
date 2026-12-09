import Foundation

public struct BinocularMetrics: Equatable, Sendable {
    /// mean |left - right| gaze-point distance during valid samples (points)
    public var meanDisparityPt: Double
    public var horizontalDisparityPt: Double
    public var verticalDisparityPt: Double
    public var disparitySDPt: Double
    public var blinkCount: Int
    public var blinksPerMin: Double
    public var meanBlinkMs: Double
    public var leftNoisePt: Double
    public var rightNoisePt: Double
    public var meanDistanceCm: Double
}

public enum Binocular {
    public static func metrics(eye: [EyeSample], blinks: [BlinkEvent], durationMs: Double) -> BinocularMetrics {
        let v = eye.filter { $0.valid && $0.lx.isFinite && $0.rx.isFinite }
        let dist = v.map { hypot($0.lx - $0.rx, $0.ly - $0.ry) }
        let mean = dist.isEmpty ? 0 : dist.reduce(0, +) / Double(dist.count)
        let sd = dist.isEmpty ? 0 : (dist.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(dist.count)).squareRoot()
        let h = v.isEmpty ? 0 : v.reduce(0) { $0 + ($1.lx - $1.rx) } / Double(v.count)
        let vv = v.isEmpty ? 0 : v.reduce(0) { $0 + ($1.ly - $1.ry) } / Double(v.count)
        let left = FixationDetector.estimateNoise(eye.map { GazeSample(t: $0.t, x: $0.lx, y: $0.ly, valid: $0.valid) })
        let right = FixationDetector.estimateNoise(eye.map { GazeSample(t: $0.t, x: $0.rx, y: $0.ry, valid: $0.valid) })
        let minutes = max(durationMs, 1) / 60000
        let bl = blinks.map { $0.end - $0.start }
        let dCm = v.isEmpty ? 0 : v.reduce(0) { $0 + $1.d } / Double(v.count) * 100
        return BinocularMetrics(meanDisparityPt: mean, horizontalDisparityPt: h, verticalDisparityPt: vv, disparitySDPt: sd,
                                blinkCount: blinks.count, blinksPerMin: Double(blinks.count) / minutes,
                                meanBlinkMs: bl.isEmpty ? 0 : bl.reduce(0, +) / Double(bl.count),
                                leftNoisePt: left, rightNoisePt: right, meanDistanceCm: dCm)
    }

    /// Turn a per-frame "eyes closed" signal into blink events (debounced: 50–600 ms).
    public static func blinks(times: [Double], closed: [Bool]) -> [BlinkEvent] {
        var out: [BlinkEvent] = []
        var start: Double? = nil
        for (t, c) in zip(times, closed) {
            if c, start == nil { start = t }
            if !c, let s = start {
                let d = t - s
                if d >= 50 && d <= 600 { out.append(BlinkEvent(start: s, end: t)) }
                start = nil
            }
        }
        return out
    }
}
