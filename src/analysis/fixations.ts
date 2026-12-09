import type { Fixation, GazeSample } from './types'

export interface IdtOptions {
  /** max dispersion (x-range + y-range) in px */
  dispersion: number
  /** minimum fixation duration, ms */
  minDuration: number
  /** a gap in valid samples longer than this ends a fixation (blinks) */
  maxGap: number
  /** merge consecutive fixations closer than this (px) and separated by < mergeGap ms */
  mergeDistance: number
  mergeGap: number
}

export const DEFAULT_IDT: IdtOptions = {
  dispersion: 70,
  minDuration: 80,
  maxGap: 120,
  mergeDistance: 22,
  mergeGap: 75,
}

/**
 * Dispersion-threshold fixation identification (I-DT, Salvucci & Goldberg 2000),
 * extended to split on tracking gaps and to merge fixations broken by noise.
 */
export function detectFixations(samples: GazeSample[], opts: Partial<IdtOptions> = {}): Fixation[] {
  const o = { ...DEFAULT_IDT, ...opts }
  const s = samples.filter((p) => p.valid && Number.isFinite(p.x) && Number.isFinite(p.y))
  const out: Fixation[] = []
  let i = 0
  const disp = (a: number, b: number) => {
    let minX = Infinity, maxX = -Infinity, minY = Infinity, maxY = -Infinity
    for (let k = a; k <= b; k++) {
      const p = s[k]
      if (p.x < minX) minX = p.x
      if (p.x > maxX) maxX = p.x
      if (p.y < minY) minY = p.y
      if (p.y > maxY) maxY = p.y
    }
    return maxX - minX + (maxY - minY)
  }
  const hasGap = (a: number, b: number) => {
    for (let k = a + 1; k <= b; k++) if (s[k].t - s[k - 1].t > o.maxGap) return true
    return false
  }
  while (i < s.length) {
    // initial window covering minDuration
    let j = i
    while (j < s.length && s[j].t - s[i].t < o.minDuration) j++
    if (j >= s.length) break
    if (disp(i, j) <= o.dispersion && !hasGap(i, j)) {
      while (j + 1 < s.length && s[j + 1].t - s[j].t <= o.maxGap && disp(i, j + 1) <= o.dispersion) j++
      let sx = 0, sy = 0
      for (let k = i; k <= j; k++) { sx += s[k].x; sy += s[k].y }
      const n = j - i + 1
      out.push({ i: 0, start: s[i].t, end: s[j].t, dur: s[j].t - s[i].t, x: sx / n, y: sy / n, cy: sy / n, line: -1, word: -1 })
      i = j + 1
    } else {
      i++
    }
  }
  // merge fragments
  const merged: Fixation[] = []
  for (const f of out) {
    const prev = merged[merged.length - 1]
    if (prev && f.start - prev.end < o.mergeGap && Math.hypot(f.x - prev.x, f.y - prev.y) < o.mergeDistance) {
      const total = prev.dur + f.dur || 1
      prev.x = (prev.x * prev.dur + f.x * f.dur) / total
      prev.y = (prev.y * prev.dur + f.y * f.dur) / total
      prev.cy = prev.y
      prev.end = f.end
      prev.dur = prev.end - prev.start
    } else merged.push({ ...f })
  }
  merged.forEach((f, k) => (f.i = k))
  return merged
}

/** Velocity-threshold identification (I-VT) — offered as an alternative, used in tests as a cross-check. */
export function detectFixationsIVT(samples: GazeSample[], velocityPxPerMs = 1.2, minDuration = 80): Fixation[] {
  const s = samples.filter((p) => p.valid)
  const out: Fixation[] = []
  let start = 0
  const flush = (a: number, b: number) => {
    if (b <= a || s[b].t - s[a].t < minDuration) return
    let sx = 0, sy = 0
    for (let k = a; k <= b; k++) { sx += s[k].x; sy += s[k].y }
    const n = b - a + 1
    out.push({ i: out.length, start: s[a].t, end: s[b].t, dur: s[b].t - s[a].t, x: sx / n, y: sy / n, cy: sy / n, line: -1, word: -1 })
  }
  for (let k = 1; k < s.length; k++) {
    const dt = Math.max(1, s[k].t - s[k - 1].t)
    const v = Math.hypot(s[k].x - s[k - 1].x, s[k].y - s[k - 1].y) / dt
    if (v > velocityPxPerMs || dt > 120) {
      flush(start, k - 1)
      start = k
    }
  }
  flush(start, s.length - 1)
  return out
}

/** Robust estimate of per-sample noise (px) from successive differences; saccades barely move the median. */
export function estimateNoise(samples: GazeSample[]): number {
  const d: number[] = []
  for (let k = 1; k < samples.length; k++) {
    const a = samples[k - 1], b = samples[k]
    if (!a.valid || !b.valid) continue
    d.push(Math.abs(b.x - a.x), Math.abs(b.y - a.y))
  }
  if (!d.length) return 0
  d.sort((p, q) => p - q)
  // median |diff| of two iid gaussians = 0.6745 * sqrt(2) * sigma
  return d[Math.floor(d.length / 2)] / (0.6745 * Math.SQRT2)
}

/** Running median per axis within contiguous valid stretches — removes webcam jitter, keeps saccade edges. */
export function medianSmooth(samples: GazeSample[], win = 7): GazeSample[] {
  const half = Math.floor(win / 2)
  const out = samples.map((s) => ({ ...s }))
  const med = (arr: number[]) => {
    const a = [...arr].sort((p, q) => p - q)
    return a[Math.floor(a.length / 2)]
  }
  let k = 0
  while (k < samples.length) {
    if (!samples[k].valid) { k++; continue }
    let e = k
    while (e + 1 < samples.length && samples[e + 1].valid && samples[e + 1].t - samples[e].t < 120) e++
    for (let i = k; i <= e; i++) {
      const a = Math.max(k, i - half), b = Math.min(e, i + half)
      const xs: number[] = [], ys: number[] = []
      for (let j = a; j <= b; j++) { xs.push(samples[j].x); ys.push(samples[j].y) }
      out[i].x = med(xs)
      out[i].y = med(ys)
    }
    k = e + 1
  }
  return out
}

/** Smooth + adaptive dispersion: the I-DT threshold scales with measured noise, within word-scale limits. */
export function detectFixationsAdaptive(samples: GazeSample[], opts: Partial<IdtOptions> = {}): { fixations: Fixation[]; noise: number; dispersion: number } {
  const noise = estimateNoise(samples)
  const win = noise > 18 ? 9 : noise > 6 ? 7 : 3
  const sm = medianSmooth(samples, win)
  const smNoise = estimateNoise(sm)
  const dispersion = opts.dispersion ?? Math.min(120, Math.max(55, 55 + 5 * smNoise))
  const mergeDistance = opts.mergeDistance ?? Math.max(22, 2.2 * smNoise)
  return { fixations: detectFixations(sm, { ...opts, dispersion, mergeDistance }), noise, dispersion }
}
