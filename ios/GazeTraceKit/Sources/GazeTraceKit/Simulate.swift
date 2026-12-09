import Foundation

/// Deterministic PRNG identical to the web app's mulberry32 (same seed -> same numbers).
public struct Mulberry32: Sendable {
    var a: UInt32
    public init(seed: UInt32) { a = seed }
    public mutating func next() -> Double {
        a = a &+ 0x6D2B_79F5
        var t = (a ^ (a >> 15)) &* (1 | a)
        t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
        return Double(t ^ (t >> 14)) / 4_294_967_296.0
    }
}

public struct SimOptions: Sendable {
    public var seed: UInt32 = 7
    public var hz: Double = 60
    public var noise: Double = 14
    public var biasY: Double = 0
    public var driftY: Double = 0
    public var biasX: Double = 0
    public var regressionProb: Double = 0.07
    public var skipProb: Double = 0.35
    public var blinkProb: Double = 0.03
    public var lookBack: (from: Int, to: Int)? = nil
    public init() {}
}

public struct TruthFixation: Sendable { public var word: Int; public var line: Int; public var start: Double; public var end: Double }

/// Synthetic reader: realistic durations, skipping, regressions, return-sweep undershoot,
/// blinks, sensor noise, vertical drift and an optional scripted look-back.
public enum ReadingSimulator {
    public static func run(_ layout: Layout, _ o: SimOptions = SimOptions()) -> (samples: [GazeSample], truth: [TruthFixation]) {
        var rng = Mulberry32(seed: o.seed)
        func rnd() -> Double { rng.next() }
        func gauss() -> Double {
            let u = max(1e-9, rnd()), v = rnd()
            return (-2 * log(u)).squareRoot() * cos(2 * Double.pi * v)
        }
        let words = layout.words, lines = layout.lines
        var plan: [Int] = []
        func letters(_ s: String) -> Int { s.filter { $0.isLetter || $0.isNumber }.count }

        func readLine(_ L: Int, from: Int? = nil, stopAt: Int? = nil) {
            let l = lines[L]
            var pos = from ?? l.firstWord
            if from == nil && pos + 1 <= l.lastWord && rnd() < 0.3 { plan.append(pos + 1) }
            while pos <= l.lastWord {
                if let s = stopAt, pos == s { return }
                plan.append(pos)
                if words[pos].text.count > 8 && rnd() < 0.3 { plan.append(pos) }
                if pos > l.firstWord + 1 && rnd() < o.regressionProb {
                    plan.append(max(l.firstWord, pos - 1 - Int(floor(rnd() * 2))))
                }
                var next = pos + 1
                if next <= l.lastWord - 1 && letters(words[next].text) <= 3 && rnd() < o.skipProb { next += 1 }
                pos = next
            }
        }

        for L in lines.indices {
            if let lb = o.lookBack, L == lb.from, lb.to < lb.from {
                let l = lines[L]
                let mid = (l.firstWord + l.lastWord) / 2
                readLine(L, stopAt: mid)
                let up = lines[lb.to]
                let start = (up.firstWord + up.lastWord) / 2 - 1
                var k = 0
                while k < 4 && start + k <= up.lastWord { plan.append(start + k); k += 1 }
                if lb.to + 1 < L {
                    for M in (lb.to + 1)..<L {
                        let ml = lines[M]
                        plan.append(ml.firstWord + Int(floor(Double(ml.lastWord - ml.firstWord) * (0.3 + 0.4 * rnd()))))
                    }
                }
                readLine(L, from: mid)
            } else {
                readLine(L)
            }
        }

        var samples: [GazeSample] = []
        var truth: [TruthFixation] = []
        let dt = 1000 / o.hz
        var t = 0.0
        var prev: (x: Double, y: Double)? = nil
        let lastLine = Double(max(1, lines.count - 1))
        func emit(_ x: Double, _ y: Double, _ line: Int, _ valid: Bool = true) {
            let drift = o.biasY + o.driftY * (Double(line) / lastLine)
            samples.append(GazeSample(t: t.rounded(), x: valid ? x + o.biasX + gauss() * o.noise : 0, y: valid ? y + drift + gauss() * o.noise : 0, valid: valid))
            t += dt
        }
        for wi in plan {
            let w = words[wi]
            let x = w.x + w.w * (0.35 + 0.1 * gauss())
            let y = lines[w.line].cy
            if let p = prev {
                let dist = hypot(x - p.x, y - p.y)
                let n = max(1, Int(((20 + dist / 40 * 2) / dt).rounded()))
                for k in 1...n { emit(p.x + (x - p.x) * Double(k) / Double(n + 1), p.y + (y - p.y) * Double(k) / Double(n + 1), w.line) }
                if rnd() < o.blinkProb { for _ in 0..<7 { emit(0, 0, w.line, false) } }
            }
            let dur = min(520, max(110, 190 + 7 * Double(w.text.count) + 55 * gauss()))
            let start = t.rounded()
            let n = max(2, Int((dur / dt).rounded()))
            for _ in 0..<n { emit(x, y, w.line) }
            truth.append(TruthFixation(word: wi, line: w.line, start: start, end: (t - dt).rounded()))
            prev = (x, y)
        }
        return (samples, truth)
    }
}
