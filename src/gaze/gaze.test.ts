import { describe, expect, it } from 'vitest'
import { ridgeFit } from './ridge'
import { fitModel, predict } from './model'
import { OneEuro } from './oneEuro'
import { mulberry32 } from '../analysis/simulate'

describe('calibration regression', () => {
  it('ridge recovers a linear map', () => {
    const X = [], y = []
    for (let i = 0; i < 50; i++) { const a = i / 10, b = (i % 7) / 3; X.push([1, a, b]); y.push(3 + 2 * a - 5 * b) }
    const w = ridgeFit(X, y, 1e-9)
    expect(w[0]).toBeCloseTo(3, 4); expect(w[1]).toBeCloseTo(2, 4); expect(w[2]).toBeCloseTo(-5, 4)
  })
  it('maps noisy eye features from a 13-point calibration to screen within 40px', () => {
    const rnd = mulberry32(1)
    const g = () => (rnd() - 0.5) * 0.004
    // synthetic eye: iris offset roughly linear in screen position, with mild nonlinearity
    const feat = (sx: number, sy: number) => {
      const ex = (sx - 720) / 6000 + g(), ey = (sy - 450) / 9000 + g()
      return [ex, ey, ex * ex, ey * ey, ex * ey, 0.01, 0.02, 0, 0, -6, -6 * ex, -6 * ey]
    }
    const pts = [[0.1, 0.1], [0.5, 0.1], [0.9, 0.1], [0.1, 0.5], [0.5, 0.5], [0.9, 0.5], [0.1, 0.9], [0.5, 0.9], [0.9, 0.9], [0.3, 0.3], [0.7, 0.3], [0.3, 0.7], [0.7, 0.7]]
      .map(([a, b]) => ({ x: a * 1440, y: b * 900, feats: Array.from({ length: 25 }, () => feat(a * 1440, b * 900)) }))
    const m = fitModel(pts)!
    let err = 0
    const tests = [[400, 300], [1000, 600], [720, 450]]
    for (const [x, y] of tests) { const p = predict(m, feat(x, y)); err += Math.hypot(p.x - x, p.y - y) }
    expect(err / tests.length).toBeLessThan(40)
  })
  it('one-euro filter smooths jitter but follows a step', () => {
    const f = new OneEuro()
    const rnd = mulberry32(2)
    let out = 0
    for (let t = 0; t < 1000; t += 33) out = f.filter(100 + (rnd() - 0.5) * 40, t)
    expect(Math.abs(out - 100)).toBeLessThan(12)
    for (let t = 1000; t < 1400; t += 33) out = f.filter(600, t)
    expect(Math.abs(out - 600)).toBeLessThan(30)
  })
})
