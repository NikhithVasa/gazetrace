import type { Fixation, LineBox, WordBox } from './types'
import { lineSpacing } from './layout'

export type LineMethod = 'attach' | 'stretch' | 'chain' | 'stretch-chain'

function nearestLine(y: number, lines: LineBox[]): number {
  let best = 0, bd = Infinity
  for (const l of lines) {
    const d = Math.abs(l.cy - y)
    if (d < bd) { bd = d; best = l.i }
  }
  return best
}

/**
 * "Stretch" drift correction (after Lohmeier 2015 / Carr et al. 2022): find the vertical
 * offset and scale that best fit fixations onto line centres. Webcam trackers commonly show
 * a vertical bias and compression, which plain nearest-line ("attach") snapping misreads as
 * the reader jumping lines.
 */
export function fitStretch(fix: Fixation[], lines: LineBox[]): { offset: number; scale: number } {
  if (fix.length < 3 || lines.length < 2) return { offset: 0, scale: 1 }
  const sp = lineSpacing(lines)
  const pivot = (lines[0].cy + lines[lines.length - 1].cy) / 2
  const cap = (2 * sp) ** 2
  let best = { offset: 0, scale: 1 }, bestCost = Infinity
  for (let s = 0.7; s <= 1.401; s += 0.025) {
    for (let o = -1.5 * sp; o <= 1.5 * sp; o += sp / 40) {
      let cost = 0
      for (const f of fix) {
        const y = pivot + s * (f.y - pivot) + o
        let d = Infinity
        for (const l of lines) {
          const dd = (l.cy - y) ** 2
          if (dd < d) d = dd
        }
        cost += Math.min(d, cap) * Math.sqrt(Math.max(f.dur, 40))
      }
      cost += 0.02 * (o / sp) ** 2 * cost + 0.02 * (s - 1) ** 2 * cost
      if (cost < bestCost) { bestCost = cost; best = { offset: o, scale: s } }
    }
  }
  return best
}

export function applyStretch(fix: Fixation[], lines: LineBox[], st: { offset: number; scale: number }) {
  const pivot = lines.length ? (lines[0].cy + lines[lines.length - 1].cy) / 2 : 0
  for (const f of fix) f.cy = pivot + st.scale * (f.y - pivot) + st.offset
}

/**
 * Sequence-aware assignment ("chain"): consecutive fixations that move along a line form a run;
 * the whole run is assigned to one line by its median corrected y. Breaks happen on vertical
 * jumps, return sweeps, or long forward jumps — so a single noisy fixation cannot hop lines.
 */
export function chainAssign(fix: Fixation[], lines: LineBox[]) {
  if (!fix.length || !lines.length) return
  const sp = lineSpacing(lines)
  const width = Math.max(...lines.map((l) => l.right - l.left))
  const runs: Fixation[][] = [[fix[0]]]
  for (let k = 1; k < fix.length; k++) {
    const a = fix[k - 1], b = fix[k]
    const dx = b.x - a.x, dy = b.cy - a.cy
    const brk = Math.abs(dy) > 0.6 * sp || dx < -0.3 * width || dx > 0.45 * width
    if (brk) runs.push([b])
    else runs[runs.length - 1].push(b)
  }
  for (const run of runs) {
    const ys = run.map((f) => f.cy).sort((p, q) => p - q)
    const med = ys[Math.floor(ys.length / 2)]
    const li = nearestLine(med, lines)
    for (const f of run) f.line = li
  }
}

export function assignLines(fix: Fixation[], lines: LineBox[], method: LineMethod = 'stretch-chain') {
  let drift = { offset: 0, scale: 1 }
  if (method === 'stretch' || method === 'stretch-chain') {
    drift = fitStretch(fix, lines)
    applyStretch(fix, lines, drift)
  } else for (const f of fix) f.cy = f.y
  if (method === 'chain' || method === 'stretch-chain') chainAssign(fix, lines)
  else for (const f of fix) f.line = nearestLine(f.cy, lines)
  return drift
}

/** Snap each fixation to a word on its assigned line (nearest box horizontally). */
export function snapWords(fix: Fixation[], words: WordBox[], lines: LineBox[], fontSize: number) {
  const maxDist = fontSize * 2.5
  for (const f of fix) {
    const l = lines[f.line]
    if (!l) { f.word = -1; continue }
    // fixations far above/below the text block, or far past the margins, are off-text
    const sp = lineSpacing(lines)
    if (f.cy < lines[0].cy - sp || f.cy > lines[lines.length - 1].cy + sp) { f.word = -1; continue }
    let best = -1, bd = Infinity
    for (let k = l.firstWord; k <= l.lastWord; k++) {
      const w = words[k]
      const d = f.x < w.x ? w.x - f.x : f.x > w.x + w.w ? f.x - (w.x + w.w) : 0
      if (d < bd) { bd = d; best = k }
    }
    f.word = bd <= maxDist ? best : -1
  }
}
