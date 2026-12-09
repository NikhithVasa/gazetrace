import Foundation

public enum LineMethod: Sendable { case attach, stretch, chain, stretchChain }

public enum Snapping {
    static func nearestLine(_ y: Double, _ lines: [LineBox]) -> Int {
        var best = 0, bd = Double.infinity
        for l in lines { let d = abs(l.cy - y); if d < bd { bd = d; best = l.i } }
        return best
    }

    /// "Stretch" vertical drift correction: best offset + scale onto line centres.
    public static func fitStretch(_ fix: [Fixation], _ lines: [LineBox]) -> Drift {
        guard fix.count >= 3, lines.count >= 2 else { return .identity }
        let sp = TextLayout.lineSpacing(lines)
        let pivot = (lines[0].cy + lines[lines.count - 1].cy) / 2
        let cap = (2 * sp) * (2 * sp)
        var best = Drift.identity, bestCost = Double.infinity
        var s = 0.7
        while s <= 1.401 {
            var o = -1.5 * sp
            while o <= 1.5 * sp {
                var cost = 0.0
                for f in fix {
                    let y = pivot + s * (f.y - pivot) + o
                    var d = Double.infinity
                    for l in lines { let dd = (l.cy - y) * (l.cy - y); if dd < d { d = dd } }
                    cost += min(d, cap) * max(f.dur, 40).squareRoot()
                }
                cost += 0.02 * (o / sp) * (o / sp) * cost + 0.02 * (s - 1) * (s - 1) * cost
                if cost < bestCost { bestCost = cost; best = Drift(offset: o, scale: s) }
                o += sp / 40
            }
            s += 0.025
        }
        return best
    }

    public static func applyStretch(_ fix: inout [Fixation], _ lines: [LineBox], _ d: Drift) {
        let pivot = lines.isEmpty ? 0 : (lines[0].cy + lines[lines.count - 1].cy) / 2
        for k in fix.indices { fix[k].cy = pivot + d.scale * (fix[k].y - pivot) + d.offset }
    }

    /// Sequence-aware "chain" assignment: runs along a line are assigned as a whole.
    public static func chainAssign(_ fix: inout [Fixation], _ lines: [LineBox]) {
        guard !fix.isEmpty, !lines.isEmpty else { return }
        let sp = TextLayout.lineSpacing(lines)
        let width = lines.map { $0.right - $0.left }.max() ?? 1
        var runs: [[Int]] = [[0]]
        for k in 1..<fix.count {
            let a = fix[k - 1], b = fix[k]
            let dx = b.x - a.x, dy = b.cy - a.cy
            if abs(dy) > 0.6 * sp || dx < -0.3 * width || dx > 0.45 * width { runs.append([k]) } else { runs[runs.count - 1].append(k) }
        }
        for run in runs {
            let ys = run.map { fix[$0].cy }.sorted()
            let li = nearestLine(ys[ys.count / 2], lines)
            for k in run { fix[k].line = li }
        }
    }

    @discardableResult
    public static func assignLines(_ fix: inout [Fixation], _ lines: [LineBox], method: LineMethod = .stretchChain) -> Drift {
        var drift = Drift.identity
        if method == .stretch || method == .stretchChain {
            drift = fitStretch(fix, lines)
            applyStretch(&fix, lines, drift)
        } else {
            for k in fix.indices { fix[k].cy = fix[k].y }
        }
        if method == .chain || method == .stretchChain { chainAssign(&fix, lines) }
        else { for k in fix.indices { fix[k].line = nearestLine(fix[k].cy, lines) } }
        return drift
    }

    public static func snapWords(_ fix: inout [Fixation], _ words: [WordBox], _ lines: [LineBox], fontSize: Double) {
        let maxDist = fontSize * 2.5
        let sp = TextLayout.lineSpacing(lines)
        for k in fix.indices {
            let f = fix[k]
            guard f.line >= 0, f.line < lines.count else { fix[k].word = -1; continue }
            if f.cy < lines[0].cy - sp || f.cy > lines[lines.count - 1].cy + sp { fix[k].word = -1; continue }
            let l = lines[f.line]
            var best = -1, bd = Double.infinity
            for wi in l.firstWord...l.lastWord {
                let w = words[wi]
                let d = f.x < w.x ? w.x - f.x : (f.x > w.x + w.w ? f.x - (w.x + w.w) : 0)
                if d < bd { bd = d; best = wi }
            }
            fix[k].word = bd <= maxDist ? best : -1
        }
    }
}
