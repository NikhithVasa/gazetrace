import XCTest
@testable import GazeTraceKit

/// Mirrors src/analysis/analysis.test.ts in the web app.
final class AnalysisTests: XCTestCase {
    func layout() -> Layout { TextLayout.synthetic(Passages.all[3].text, width: 1000) }

    func steady(_ x: Double, _ y: Double, _ t0: Double, _ dur: Double, hz: Double = 60) -> [GazeSample] {
        var out: [GazeSample] = []
        var t = 0.0
        while t < dur { out.append(GazeSample(t: t0 + t, x: x, y: y, valid: true)); t += 1000 / hz }
        return out
    }

    func sim(_ L: Layout, noise: Double, seed: UInt32, blink: Double? = nil, reg: Double? = nil,
             biasY: Double = 0, driftY: Double = 0, lookBack: (Int, Int)? = nil) -> (samples: [GazeSample], truth: [TruthFixation]) {
        var o = SimOptions()
        o.noise = noise; o.seed = seed; o.biasY = biasY; o.driftY = driftY
        if let blink { o.blinkProb = blink }
        if let reg { o.regressionProb = reg }
        if let lookBack { o.lookBack = (from: lookBack.0, to: lookBack.1) }
        return ReadingSimulator.run(L, o)
    }

    func lineAccuracy(_ fix: [Fixation], _ truth: [TruthFixation]) -> (line: Double, word: Double, matched: Double) {
        var hit = 0.0, wordHit = 0.0, n = 0.0
        for t in truth {
            let mid = (t.start + t.end) / 2
            guard let f = fix.first(where: { $0.start <= mid && $0.end >= mid }) else { continue }
            n += 1
            if f.line == t.line { hit += 1 }
            if abs(f.word - t.word) <= 1 { wordHit += 1 }
        }
        return (hit / n, wordHit / n, n / Double(truth.count))
    }

    // MARK: fixation detection (I-DT)
    func testThreeCleanFixations() {
        let s = steady(100, 100, 0, 250) + steady(300, 100, 280, 200) + steady(500, 100, 510, 300)
        let f = FixationDetector.idt(s)
        XCTAssertEqual(f.count, 3)
        XCTAssertEqual(f[0].x, 100, accuracy: 0.5)
        XCTAssertGreaterThan(f[2].dur, 250)
    }

    func testShortDwellsIgnoredAndBlinksSplit() {
        let blink = (0..<10).map { GazeSample(t: 260 + Double($0) * 16, x: .nan, y: .nan, valid: false) }
        let s = steady(100, 100, 0, 250) + blink + steady(100, 100, 430, 250) + steady(600, 100, 700, 40)
        var o = IdtOptions(); o.mergeGap = 0
        XCTAssertEqual(FixationDetector.idt(s, o).count, 2)
    }

    func testIdtAgreesWithIvt() {
        let r = sim(layout(), noise: 4, seed: 7, blink: 0)
        let idt = FixationDetector.idt(r.samples)
        let ivt = FixationDetector.ivt(r.samples, velocity: 2)
        let n = Double(r.truth.count)
        XCTAssertLessThan(abs(Double(idt.count) - n) / n, 0.15)
        XCTAssertLessThan(abs(Double(ivt.count) - n) / n, 0.15)
    }

    // MARK: line and word snapping
    func testCleanGazeMapsToExactWords() {
        let L = layout()
        let r = sim(L, noise: 3, seed: 3, blink: 0)
        let acc = lineAccuracy(Analyzer.analyze(r.samples, L).fixations, r.truth)
        XCTAssertGreaterThan(acc.line, 0.98)
        XCTAssertGreaterThan(acc.word, 0.95)
    }

    func testStretchChainCorrectsDrift() {
        let L = layout()
        let sp = L.lines[1].cy - L.lines[0].cy
        let r = sim(L, noise: 12, seed: 11, biasY: 0.3 * sp, driftY: 0.45 * sp)
        let naive = lineAccuracy(Analyzer.analyze(r.samples, L, method: .attach).fixations, r.truth)
        let fixed = lineAccuracy(Analyzer.analyze(r.samples, L, method: .stretchChain).fixations, r.truth)
        XCTAssertGreaterThan(fixed.line, 0.9)
        XCTAssertGreaterThan(fixed.line, naive.line + 0.15)
    }

    func testAccurateAt30pxNoiseWithDrift() {
        let L = layout()
        let sp = L.lines[1].cy - L.lines[0].cy
        for seed: UInt32 in [2, 4, 6] {
            let r = sim(L, noise: 30, seed: seed, biasY: -0.35 * sp, driftY: 0.4 * sp)
            let a = Analyzer.analyze(r.samples, L)
            let acc = lineAccuracy(a.fixations, r.truth)
            XCTAssertGreaterThan(acc.line, 0.9, "seed \(seed)")
            XCTAssertGreaterThan(acc.matched, 0.85, "seed \(seed)")
            XCTAssertLessThan(abs(Double(a.fixations.count - r.truth.count)) / Double(r.truth.count), 0.25)
        }
    }

    // MARK: reading events
    func testReturnSweepPerLineChange() {
        let L = layout()
        let r = sim(L, noise: 3, seed: 5, blink: 0, reg: 0)
        XCTAssertEqual(Analyzer.analyze(r.samples, L).metrics.returnSweeps, L.lines.count - 1)
    }

    func testLookBackDetected() {
        let L = layout()
        let n = L.lines.count
        let r = sim(L, noise: 5, seed: 9, blink: 0, reg: 0, lookBack: (n - 2, 1))
        let a = Analyzer.analyze(r.samples, L)
        let jumps = a.saccades.filter { $0.kind == .lineRegression }
        XCTAssertGreaterThanOrEqual(jumps.count, 1)
        let biggest = jumps.map { a.fixations[$0.from].line - a.fixations[$0.to].line }.max()
        XCTAssertEqual(biggest, n - 3)
    }

    func testRegressionAndSkipClassification() {
        let L = TextLayout.synthetic("alpha bravo charlie delta echo foxtrot golf hotel", width: 2000)
        func at(_ w: Int, _ t: Double) -> Fixation {
            let b = L.words[w]
            return Fixation(start: t, end: t + 200, x: b.x + b.w / 2, y: b.y + b.h / 2)
        }
        var fx = [at(0, 0), at(1, 250), at(3, 500), at(1, 750), at(4, 1000), at(5, 1250), at(6, 1500), at(7, 1750)]
        for k in fx.indices { fx[k].i = k }
        let a = Analyzer.analyze(fixations: fx, L)
        XCTAssertEqual(a.saccades.map(\.kind), [.progressive, .progressive, .regression, .progressive, .progressive, .progressive, .progressive])
        XCTAssertEqual(a.saccades[1].skipped, 1)
        XCTAssertTrue(a.words[2].skipped)
        XCTAssertEqual(a.metrics.regressionCount, 1)
    }

    func testPlausibleAdultMetrics() {
        let L = layout()
        let m = Analyzer.analyze(sim(L, noise: 10, seed: 21).samples, L).metrics
        XCTAssertGreaterThan(m.wpm, 120); XCTAssertLessThan(m.wpm, 450)
        XCTAssertGreaterThan(m.avgFixationMs, 150); XCTAssertLessThan(m.avgFixationMs, 350)
        XCTAssertGreaterThan(m.onTextRatio, 0.9)
    }

    func testSummaryMentionsBands() {
        let L = layout()
        let a = Analyzer.analyze(sim(L, noise: 10, seed: 21).samples, L)
        let s = PlainSummary.make(a, binocular: nil)
        XCTAssertFalse(s.isEmpty)
    }

    func testPassagesMatchWeb() {
        XCTAssertEqual(Passages.all.map(\.id), ["g2-garden", "g5-lighthouse", "g8-salmon", "adult-reading"])
        for p in Passages.all { XCTAssertEqual(p.questions.count, 2); for q in p.questions { XCTAssertTrue(q.options.indices.contains(q.answer)) } }
    }
}
