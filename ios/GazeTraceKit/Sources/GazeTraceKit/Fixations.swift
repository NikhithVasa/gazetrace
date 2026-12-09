import Foundation

public struct IdtOptions: Sendable {
    public var dispersion: Double = 70
    public var minDuration: Double = 80
    public var maxGap: Double = 120
    public var mergeDistance: Double = 22
    public var mergeGap: Double = 75
    public init() {}
}

public enum FixationDetector {
    /// Dispersion-threshold identification (I-DT, Salvucci & Goldberg 2000) with blink-gap
    /// splitting and fragment merging. Mirrors src/analysis/fixations.ts.
    public static func idt(_ samples: [GazeSample], _ o: IdtOptions = IdtOptions()) -> [Fixation] {
        let s = samples.filter { $0.valid && $0.x.isFinite && $0.y.isFinite }
        var out: [Fixation] = []
        func disp(_ a: Int, _ b: Int) -> Double {
            var minX = Double.infinity, maxX = -Double.infinity, minY = Double.infinity, maxY = -Double.infinity
            for k in a...b {
                let p = s[k]
                minX = min(minX, p.x); maxX = max(maxX, p.x); minY = min(minY, p.y); maxY = max(maxY, p.y)
            }
            return maxX - minX + (maxY - minY)
        }
        func hasGap(_ a: Int, _ b: Int) -> Bool {
            if b <= a { return false }
            for k in (a + 1)...b where s[k].t - s[k - 1].t > o.maxGap { return true }
            return false
        }
        var i = 0
        while i < s.count {
            var j = i
            while j < s.count && s[j].t - s[i].t < o.minDuration { j += 1 }
            if j >= s.count { break }
            if disp(i, j) <= o.dispersion && !hasGap(i, j) {
                while j + 1 < s.count && s[j + 1].t - s[j].t <= o.maxGap && disp(i, j + 1) <= o.dispersion { j += 1 }
                var sx = 0.0, sy = 0.0
                for k in i...j { sx += s[k].x; sy += s[k].y }
                let n = Double(j - i + 1)
                out.append(Fixation(start: s[i].t, end: s[j].t, x: sx / n, y: sy / n))
                i = j + 1
            } else {
                i += 1
            }
        }
        var merged: [Fixation] = []
        for f in out {
            if var prev = merged.last, f.start - prev.end < o.mergeGap, hypot(f.x - prev.x, f.y - prev.y) < o.mergeDistance {
                let total = max(prev.dur + f.dur, 1)
                prev.x = (prev.x * prev.dur + f.x * f.dur) / total
                prev.y = (prev.y * prev.dur + f.y * f.dur) / total
                prev.cy = prev.y
                prev.end = f.end
                prev.dur = prev.end - prev.start
                merged[merged.count - 1] = prev
            } else {
                merged.append(f)
            }
        }
        for k in merged.indices { merged[k].i = k }
        return merged
    }

    /// Velocity-threshold identification (I-VT), used as a cross-check in tests.
    public static func ivt(_ samples: [GazeSample], velocity: Double = 1.2, minDuration: Double = 80) -> [Fixation] {
        let s = samples.filter { $0.valid }
        var out: [Fixation] = []
        func flush(_ a: Int, _ b: Int) {
            guard b > a, s[b].t - s[a].t >= minDuration else { return }
            var sx = 0.0, sy = 0.0
            for k in a...b { sx += s[k].x; sy += s[k].y }
            let n = Double(b - a + 1)
            out.append(Fixation(i: out.count, start: s[a].t, end: s[b].t, x: sx / n, y: sy / n))
        }
        guard !s.isEmpty else { return [] }
        var start = 0
        for k in 1..<max(1, s.count) where k < s.count {
            let dt = max(1, s[k].t - s[k - 1].t)
            let v = hypot(s[k].x - s[k - 1].x, s[k].y - s[k - 1].y) / dt
            if v > velocity || dt > 120 { flush(start, k - 1); start = k }
        }
        flush(start, s.count - 1)
        return out
    }

    /// Robust per-sample noise estimate from successive differences.
    public static func estimateNoise(_ samples: [GazeSample]) -> Double {
        var d: [Double] = []
        if samples.count > 1 {
            for k in 1..<samples.count {
                let a = samples[k - 1], b = samples[k]
                guard a.valid, b.valid else { continue }
                d.append(abs(b.x - a.x)); d.append(abs(b.y - a.y))
            }
        }
        guard !d.isEmpty else { return 0 }
        d.sort()
        return d[d.count / 2] / (0.6745 * 2.0.squareRoot())
    }

    /// Running median within contiguous valid stretches.
    public static func medianSmooth(_ samples: [GazeSample], window: Int = 7) -> [GazeSample] {
        let half = window / 2
        var out = samples
        func med(_ a: [Double]) -> Double { let s = a.sorted(); return s[s.count / 2] }
        var k = 0
        while k < samples.count {
            if !samples[k].valid { k += 1; continue }
            var e = k
            while e + 1 < samples.count && samples[e + 1].valid && samples[e + 1].t - samples[e].t < 120 { e += 1 }
            for i in k...e {
                let a = max(k, i - half), b = min(e, i + half)
                out[i].x = med(samples[a...b].map(\.x))
                out[i].y = med(samples[a...b].map(\.y))
            }
            k = e + 1
        }
        return out
    }

    /// Smoothing + I-DT with dispersion and merge distance scaled to the measured noise.
    public static func adaptive(_ samples: [GazeSample], dispersion: Double? = nil) -> (fixations: [Fixation], noise: Double) {
        let noise = estimateNoise(samples)
        let win = noise > 18 ? 9 : noise > 6 ? 7 : 3
        let sm = medianSmooth(samples, window: win)
        let smNoise = estimateNoise(sm)
        var o = IdtOptions()
        o.dispersion = dispersion ?? min(120, max(55, 55 + 5 * smNoise))
        o.mergeDistance = max(22, 2.2 * smNoise)
        return (idt(sm, o), noise)
    }
}
