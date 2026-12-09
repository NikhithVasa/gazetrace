import { describe, expect, it } from 'vitest'
import { syntheticLayout } from './layout'
import { detectFixations, detectFixationsIVT } from './fixations'
import { analyze, analyzeFixations } from './analyze'
import { simulateReading } from './simulate'
import { PASSAGES } from '../data/passages'
import type { Fixation, GazeSample } from './types'

const layout = () => syntheticLayout(PASSAGES[3].text, { width: 1000 })

function steady(x: number, y: number, t0: number, dur: number, hz = 60): GazeSample[] {
  const out: GazeSample[] = []
  for (let t = 0; t < dur; t += 1000 / hz) out.push({ t: t0 + t, x, y, valid: true })
  return out
}

describe('fixation detection (I-DT)', () => {
  it('finds three clean fixations separated by saccades', () => {
    const s = [...steady(100, 100, 0, 250), ...steady(300, 100, 280, 200), ...steady(500, 100, 510, 300)]
    const f = detectFixations(s)
    expect(f).toHaveLength(3)
    expect(f[0].x).toBeCloseTo(100, 0)
    expect(f[2].dur).toBeGreaterThan(250)
  })
  it('ignores very short dwells and splits on blinks', () => {
    const blink: GazeSample[] = Array.from({ length: 10 }, (_, k) => ({ t: 260 + k * 16, x: NaN, y: NaN, valid: false }))
    const s = [...steady(100, 100, 0, 250), ...blink, ...steady(100, 100, 430, 250), ...steady(600, 100, 700, 40)]
    const f = detectFixations(s, { mergeGap: 0 })
    expect(f).toHaveLength(2)
  })
  it('agrees with I-VT on simulated reading within 15%', () => {
    const { samples, truth } = simulateReading(layout(), { noise: 4, blinkProb: 0 })
    const idt = detectFixations(samples)
    const ivt = detectFixationsIVT(samples, 2)
    expect(Math.abs(idt.length - truth.length) / truth.length).toBeLessThan(0.15)
    expect(Math.abs(ivt.length - truth.length) / truth.length).toBeLessThan(0.15)
  })
})

function lineAccuracy(fix: Fixation[], truth: { start: number; end: number; line: number; word: number }[]) {
  let hit = 0, wordHit = 0, n = 0
  for (const t of truth) {
    const mid = (t.start + t.end) / 2
    const f = fix.find((x) => x.start <= mid && x.end >= mid)
    if (!f) continue
    n++
    if (f.line === t.line) hit++
    if (Math.abs(f.word - t.word) <= 1) wordHit++
  }
  return { line: hit / n, word: wordHit / n, matched: n / truth.length }
}

describe('line and word snapping', () => {
  it('maps clean gaze to the exact words', () => {
    const L = layout()
    const { samples, truth } = simulateReading(L, { noise: 3, blinkProb: 0, seed: 3 })
    const a = analyze(samples, L)
    const acc = lineAccuracy(a.fixations, truth)
    expect(acc.line).toBeGreaterThan(0.98)
    expect(acc.word).toBeGreaterThan(0.95)
  })
  it('stretch+chain corrects webcam-style vertical drift that breaks nearest-line snapping', () => {
    const L = layout()
    const sp = L.lines[1].cy - L.lines[0].cy
    const { samples, truth } = simulateReading(L, { noise: 12, biasY: 0.3 * sp, driftY: 0.45 * sp, seed: 11 })
    const naive = analyze(samples, L, { lineMethod: 'attach' })
    const corrected = analyze(samples, L, { lineMethod: 'stretch-chain' })
    const accNaive = lineAccuracy(naive.fixations, truth)
    const accFixed = lineAccuracy(corrected.fixations, truth)
    expect(accFixed.line).toBeGreaterThan(0.9)
    expect(accFixed.line).toBeGreaterThan(accNaive.line + 0.15)
  })

  it('stays accurate at webcam-level noise (30 px) with drift', () => {
    const L = layout()
    const sp = L.lines[1].cy - L.lines[0].cy
    for (const seed of [2, 4, 6]) {
      const { samples, truth } = simulateReading(L, { noise: 30, biasY: -0.35 * sp, driftY: 0.4 * sp, seed })
      const a = analyze(samples, L)
      const acc = lineAccuracy(a.fixations, truth)
      expect(acc.line).toBeGreaterThan(0.9)
      expect(acc.matched).toBeGreaterThan(0.85)
      expect(Math.abs(a.fixations.length - truth.length) / truth.length).toBeLessThan(0.25)
    }
  })
})

describe('reading events', () => {
  it('detects return sweeps for every line change', () => {
    const L = layout()
    const { samples } = simulateReading(L, { noise: 3, regressionProb: 0, blinkProb: 0, seed: 5 })
    const a = analyze(samples, L)
    expect(a.metrics.returnSweeps).toBe(L.lines.length - 1)
  })
  it('detects the look-back: near the bottom, back up several lines, then down again', () => {
    const L = layout()
    const n = L.lines.length
    const { samples } = simulateReading(L, { noise: 5, regressionProb: 0, blinkProb: 0, lookBack: { from: n - 2, to: 1 }, seed: 9 })
    const a = analyze(samples, L)
    const jumps = a.saccades.filter((s) => s.kind === 'line-regression')
    expect(jumps.length).toBeGreaterThanOrEqual(1)
    const biggest = Math.max(...jumps.map((s) => a.fixations[s.from].line - a.fixations[s.to].line))
    expect(biggest).toBe(n - 3)
  })
  it('classifies within-line regressions and skipped words', () => {
    const L = syntheticLayout('alpha bravo charlie delta echo foxtrot golf hotel', { width: 2000 })
    const at = (w: number, t: number): Fixation => {
      const b = L.words[w]
      return { i: 0, start: t, end: t + 200, dur: 200, x: b.x + b.w / 2, y: b.y + b.h / 2, cy: 0, line: -1, word: -1 }
    }
    // read 0,1,3 (skip 2), back to 1 (regression), then 4..7
    const fx = [at(0, 0), at(1, 250), at(3, 500), at(1, 750), at(4, 1000), at(5, 1250), at(6, 1500), at(7, 1750)]
    fx.forEach((f, k) => (f.i = k))
    const a = analyzeFixations(fx, L)
    expect(a.saccades.map((s) => s.kind)).toEqual(['progressive', 'progressive', 'regression', 'progressive', 'progressive', 'progressive', 'progressive'])
    expect(a.saccades[1].skipped).toBe(1)
    expect(a.words[2].skipped).toBe(true)
    expect(a.metrics.regressionCount).toBe(1)
  })
  it('produces plausible metrics for a simulated adult reader', () => {
    const L = layout()
    const { samples } = simulateReading(L, { noise: 10, seed: 21 })
    const m = analyze(samples, L).metrics
    expect(m.wpm).toBeGreaterThan(120)
    expect(m.wpm).toBeLessThan(450)
    expect(m.avgFixationMs).toBeGreaterThan(150)
    expect(m.avgFixationMs).toBeLessThan(350)
    expect(m.onTextRatio).toBeGreaterThan(0.9)
  })
})
