import { simulateReading } from '../analysis/simulate'
import { PASSAGES } from '../data/passages'
import { measureText } from './measure'
import type { Session } from './session'

/**
 * A recorded-style demo: a simulated adult reader (webcam-level noise and vertical drift)
 * on the adult passage, including the look-back pattern — reading near the bottom, jumping
 * back up to an earlier line, then reading down again.
 */
export function buildDemoSession(seed = 42): Session {
  const p = PASSAGES[3]
  const layout = measureText(p.text, 1000, 28)
  const n = layout.lines.length
  const sp = n > 1 ? layout.lines[1].cy - layout.lines[0].cy : 60
  const { samples } = simulateReading(layout, { seed, noise: 16, biasY: 0.22 * sp, driftY: 0.3 * sp, biasX: 6, lookBack: { from: Math.max(1, n - 2), to: 1 } })
  return {
    id: 'demo',
    createdAt: new Date().toISOString(),
    passage: { id: p.id, title: p.title, level: p.level },
    layout,
    samples,
    source: 'demo',
    calibration: { accuracyPx: 52, accuracyDeg: 1.3, precisionPx: 14, distanceCm: 60, points: 13 },
    comprehension: { correct: 2, total: 2 },
  }
}
