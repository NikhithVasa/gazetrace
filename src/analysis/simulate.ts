import type { GazeSample, Layout } from './types'

/** Small deterministic PRNG so tests and the demo replay are reproducible. */
export function mulberry32(seed: number) {
  let a = seed >>> 0
  return () => {
    a |= 0
    a = (a + 0x6d2b79f5) | 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

export interface SimOptions {
  seed?: number
  hz?: number
  /** gaussian sample noise, px (webcam trackers: 15–40) */
  noise?: number
  /** constant vertical bias, px */
  biasY?: number
  /** extra vertical drift reached on the last line, px */
  driftY?: number
  biasX?: number
  regressionProb?: number
  skipProb?: number
  blinkProb?: number
  /** scripted look-back: near line `from`, jump up to line `to`, then read back down */
  lookBack?: { from: number; to: number } | null
}

export interface TruthFixation {
  word: number
  line: number
  start: number
  end: number
  x: number
  y: number
}

export function simulateReading(layout: Layout, opts: SimOptions = {}) {
  const o = {
    seed: 7, hz: 60, noise: 14, biasY: 0, driftY: 0, biasX: 0,
    regressionProb: 0.07, skipProb: 0.35, blinkProb: 0.03, lookBack: null as SimOptions['lookBack'], ...opts,
  }
  const rnd = mulberry32(o.seed)
  const gauss = () => {
    const u = Math.max(1e-9, rnd()), v = rnd()
    return Math.sqrt(-2 * Math.log(u)) * Math.cos(2 * Math.PI * v)
  }
  const { words, lines } = layout
  const truth: TruthFixation[] = []
  const plan: number[] = []

  const readLine = (L: number, fromWord?: number, stopAt?: number) => {
    const l = lines[L]
    let pos = fromWord ?? l.firstWord
    // return-sweep undershoot: land one word in, then a corrective leftward fixation
    if (fromWord === undefined && pos + 1 <= l.lastWord && rnd() < 0.3) {
      plan.push(pos + 1)
    }
    while (pos <= l.lastWord) {
      if (stopAt !== undefined && pos === stopAt) return pos
      plan.push(pos)
      if (words[pos].text.length > 8 && rnd() < 0.3) plan.push(pos)
      if (pos > l.firstWord + 1 && rnd() < o.regressionProb) {
        const back = Math.max(l.firstWord, pos - 1 - Math.floor(rnd() * 2))
        plan.push(back)
      }
      let next = pos + 1
      if (next <= l.lastWord - 1 && words[next].text.replace(/\W/g, '').length <= 3 && rnd() < o.skipProb) next++
      pos = next
    }
    return pos
  }

  for (let L = 0; L < lines.length; L++) {
    const lb = o.lookBack
    if (lb && L === lb.from && lb.to < lb.from) {
      const l = lines[L]
      const mid = Math.floor((l.firstWord + l.lastWord) / 2)
      readLine(L, undefined, mid)
      // jump back up, re-read a few words, then skim back down one fixation per line
      const up = lines[lb.to]
      const start = Math.floor((up.firstWord + up.lastWord) / 2) - 1
      for (let k = 0; k < 4 && start + k <= up.lastWord; k++) plan.push(start + k)
      for (let M = lb.to + 1; M < L; M++) {
        const ml = lines[M]
        plan.push(ml.firstWord + Math.floor((ml.lastWord - ml.firstWord) * (0.3 + 0.4 * rnd())))
      }
      readLine(L, mid)
    } else readLine(L)
  }

  const samples: GazeSample[] = []
  const dt = 1000 / o.hz
  let t = 0
  let prev: { x: number; y: number } | null = null
  const lastLine = Math.max(1, lines.length - 1)
  const emit = (x: number, y: number, line: number, valid = true) => {
    const drift = o.biasY + o.driftY * (line / lastLine)
    samples.push({ t: Math.round(t), x: x + o.biasX + gauss() * o.noise, y: y + drift + gauss() * o.noise, valid })
    t += dt
  }
  for (const wi of plan) {
    const w = words[wi]
    const ln = lines[w.line]
    const x = w.x + w.w * (0.35 + 0.1 * gauss()) 
    const y = ln.cy
    if (prev) {
      // saccade: ~20ms + 2ms per degree (assume ~40px/deg)
      const dist = Math.hypot(x - prev.x, y - prev.y)
      const n = Math.max(1, Math.round((20 + (dist / 40) * 2) / dt))
      for (let k = 1; k <= n; k++) emit(prev.x + ((x - prev.x) * k) / (n + 1), prev.y + ((y - prev.y) * k) / (n + 1), w.line)
      if (rnd() < o.blinkProb) for (let k = 0; k < 7; k++) emit(NaN, NaN, w.line, false)
    }
    const dur = Math.min(520, Math.max(110, 190 + 7 * w.text.length + 55 * gauss()))
    const start = Math.round(t)
    const n = Math.max(2, Math.round(dur / dt))
    for (let k = 0; k < n; k++) emit(x, y, w.line)
    truth.push({ word: wi, line: w.line, start, end: Math.round(t - dt), x, y })
    prev = { x, y }
  }
  return { samples, truth }
}
