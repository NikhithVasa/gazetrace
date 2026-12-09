import type { Analysis } from './types'

/**
 * Approximate reference ranges for fluent adult silent reading, drawn from the reading-research
 * literature (e.g. Rayner 1998; Taylor's eye-movement norms). Intentionally coarse: these are
 * orientation points, not clinical cut-offs.
 */
export const ADULT_REFERENCE = {
  wpm: [200, 300],
  fixationsPer100: [70, 110],
  avgFixationMs: [200, 260],
  regressionRate: [10, 20],
} as const

export type Band = 'low' | 'typical' | 'high'
export function band(v: number, [lo, hi]: readonly [number, number]): Band {
  return v < lo ? 'low' : v > hi ? 'high' : 'typical'
}

/** Rule-based plain-language summary. Runs offline, costs nothing, and is never a diagnosis. */
export function plainSummary(a: Analysis): string[] {
  const m = a.metrics
  const out: string[] = []
  const wpmB = band(m.wpm, ADULT_REFERENCE.wpm)
  out.push(
    `You read about ${Math.round(m.wpm)} words per minute, ` +
      (wpmB === 'typical' ? 'which is in the usual range for adult silent reading.' : wpmB === 'low' ? 'slower than the usual adult range — careful reading, an unfamiliar text, or tracking noise can all do this.' : 'faster than the usual adult range, which often means skimming.'),
  )
  const fB = band(m.fixationsPer100, ADULT_REFERENCE.fixationsPer100)
  out.push(
    `Your eyes stopped ${Math.round(m.fixationsPer100)} times per 100 words, for about ${Math.round(m.avgFixationMs)} ms each. ` +
      (fB === 'high' ? 'More stops than typical means smaller steps through the text.' : fB === 'low' ? 'Fewer stops than typical means you took in more per glance.' : 'That is a typical pattern.'),
  )
  const rB = band(m.regressionRate, ADULT_REFERENCE.regressionRate)
  out.push(
    `${Math.round(m.regressionRate)}% of eye movements went backwards (${m.regressionCount} within a line, ${m.lineRegressionCount} back to an earlier line). ` +
      (rB === 'high' ? 'Frequent look-backs can signal re-reading for comprehension, losing your place, or difficulty decoding words.' : 'Everyone looks back sometimes; this is within the usual range.'),
  )
  out.push(`You made ${m.returnSweeps} return sweeps to the start of the next line across ${a.lines.filter((l) => l.fixations > 0).length} lines.`)
  if (m.lineRegressionCount > 0) {
    const jumps = a.saccades.filter((s) => s.kind === 'line-regression')
    const big = jumps.reduce((acc, s) => Math.max(acc, a.fixations[s.from].line - a.fixations[s.to].line), 0)
    if (big >= 2) out.push(`At one point you jumped back ${big} lines and then read down again — shown in orange on the scanpath.`)
  }
  const hard = [...a.words].sort((x, y) => y.dwell - x.dwell).slice(0, 3).filter((w) => w.dwell > 0)
  if (hard.length) out.push(`The words you looked at longest are highlighted in the heat map.`)
  return out
}
