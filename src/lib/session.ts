import type { GazeSample, Layout } from '../analysis/types'

export interface CalibrationQuality {
  accuracyPx: number
  accuracyDeg: number
  precisionPx: number
  distanceCm: number
  points: number
}

export interface Session {
  id: string
  createdAt: string
  passage: { id: string; title: string; level: string }
  layout: Layout
  samples: GazeSample[]
  source: 'webcam' | 'mouse' | 'demo'
  calibration: CalibrationQuality | null
  comprehension?: { correct: number; total: number }
  /** set when stored in the cloud */
  cloudId?: number
}

/** Round coordinates to keep stored sessions small (well under 100 KB per minute of reading). */
export function compact(s: Session): Session {
  const r = (v: number) => Math.round(v * 10) / 10
  return {
    ...s,
    samples: s.samples.map((p) => ({ t: Math.round(p.t), x: p.valid ? r(p.x) : 0, y: p.valid ? r(p.y) : 0, valid: p.valid })),
    layout: { ...s.layout, words: s.layout.words.map((w) => ({ ...w, x: r(w.x), y: r(w.y), w: r(w.w), h: r(w.h) })) },
  }
}
