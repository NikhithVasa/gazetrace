import Foundation

public enum Analyzer {
    public static func classify(_ fix: [Fixation], _ layout: Layout) -> [Saccade] {
        var out: [Saccade] = []
        let width = max(1, layout.lines.map { $0.right - $0.left }.max() ?? 1)
        guard fix.count > 1 else { return out }
        for k in 1..<fix.count {
            let a = fix[k - 1], b = fix[k]
            let dx = b.x - a.x, dy = b.cy - a.cy
            var kind: SaccadeKind
            var skipped = 0
            if a.word < 0 || b.word < 0 { kind = .offText }
            else if b.line == a.line {
                if b.word > a.word { kind = .progressive; skipped = b.word - a.word - 1 }
                else if b.word < a.word { kind = .regression }
                else { kind = dx < -layout.fontSize * 0.6 ? .regression : .refixation }
            } else if b.line == a.line + 1 {
                kind = dx < -0.25 * width ? .returnSweep : .lineSkip
            } else if b.line > a.line + 1 { kind = .lineSkip }
            else { kind = .lineRegression }
            out.append(Saccade(from: a.i, to: b.i, kind: kind, skipped: skipped, dx: dx, dy: dy))
        }
        return out
    }

    public static func analyze(_ samples: [GazeSample], _ layout: Layout, method: LineMethod = .stretchChain) -> Analysis {
        let (fix, noise) = FixationDetector.adaptive(samples)
        var a = analyze(fixations: fix, layout, method: method)
        a.noisePx = noise
        return a
    }

    public static func analyze(fixations input: [Fixation], _ layout: Layout, method: LineMethod = .stretchChain) -> Analysis {
        var fx = input
        let words = layout.words, lines = layout.lines
        let drift = Snapping.assignLines(&fx, lines, method: method)
        Snapping.snapWords(&fx, words, lines, fontSize: layout.fontSize)
        let sacc = classify(fx, layout)

        var ws = words.map { WordStat(word: $0.i) }
        var ls = lines.map { LineStat(line: $0.i) }
        var furthest = -1
        for f in fx {
            if f.word >= 0 {
                ws[f.word].dwell += f.dur
                ws[f.word].fixations += 1
                if f.word >= furthest { ws[f.word].firstPassDwell += f.dur }
                furthest = max(furthest, f.word)
            }
            if f.line >= 0 && f.line < ls.count { ls[f.line].fixations += 1; ls[f.line].dwell += f.dur }
        }
        for s in sacc where s.kind.isRegression {
            let b = fx[s.to]
            if b.word >= 0 { ws[b.word].regressionsIn += 1 }
            let fl = fx[s.from].line
            if fl >= 0 && fl < ls.count { ls[fl].regressions += 1 }
        }
        var prevLine = -2
        for f in fx {
            if f.line != prevLine && f.line >= 0 && f.line < ls.count { ls[f.line].visits += 1 }
            prevLine = f.line
        }
        let maxLine = fx.filter { $0.word >= 0 }.map(\.line).max() ?? -1
        for k in ws.indices {
            let w = words[ws[k].word]
            if w.line <= maxLine && ls[w.line].fixations > 0 && ws[k].fixations == 0 { ws[k].skipped = true }
        }

        let onText = fx.filter { $0.word >= 0 }
        let durs = onText.map(\.dur).sorted()
        var m = Metrics()
        m.wordCount = words.count
        if let first = onText.first, let last = onText.last { m.readingTimeSec = (last.end - first.start) / 1000 }
        let covered = maxLine >= 0 ? lines[maxLine].lastWord + 1 : 0
        let wc = Double(max(1, covered))
        func count(_ k: SaccadeKind) -> Int { sacc.filter { $0.kind == k }.count }
        m.regressionCount = count(.regression)
        m.lineRegressionCount = count(.lineRegression)
        let textSacc = sacc.filter { $0.kind != .offText }
        let prog = sacc.filter { $0.kind == .progressive }
        m.skippedWords = ws.filter(\.skipped).count
        m.wpm = m.readingTimeSec > 0 ? Double(covered) / m.readingTimeSec * 60 : 0
        m.fixationCount = onText.count
        m.fixationsPer100 = Double(onText.count) / wc * 100
        m.avgFixationMs = durs.isEmpty ? 0 : durs.reduce(0, +) / Double(durs.count)
        m.medianFixationMs = durs.isEmpty ? 0 : durs[durs.count / 2]
        let regs = Double(m.regressionCount + m.lineRegressionCount)
        m.regressionsPer100 = regs / wc * 100
        m.regressionRate = textSacc.isEmpty ? 0 : regs / Double(textSacc.count) * 100
        m.returnSweeps = count(.returnSweep)
        m.skipRate = Double(m.skippedWords) / wc * 100
        m.onTextRatio = fx.isEmpty ? 0 : Double(onText.count) / Double(fx.count)
        m.avgSpan = prog.isEmpty ? 0 : Double(prog.reduce(0) { $0 + $1.skipped + 1 }) / Double(prog.count)
        return Analysis(fixations: fx, saccades: sacc, words: ws, lines: ls, metrics: m, drift: drift, noisePx: 0)
    }
}
