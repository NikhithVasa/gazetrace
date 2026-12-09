import type { GazeSample, Layout } from '../analysis/types'

export interface CalibrationQuality {
  accuracyPx: number
  accuracyDeg: number
  precisionPx: number
  distanceCm: number
  points: number
}

export interface IOSExtras {
  device: string
  frameRate: number
  orientation: string
  eyeSamples: { t: number; lx: number; ly: number; rx: number; ry: number; valid: boolean; d: number }[]
  blinks: { start: number; end: number }[]
}

export const SOURCE_LABEL: Record<string, string> = {
  webcam: 'Webcam eye tracking',
  mouse: 'Mouse simulation',
  demo: 'Demo recording (simulated reader)',
  truedepth: 'iPhone TrueDepth (Face ID camera) eye tracking',
  touch: 'iPhone touch simulation',
}

/** Accept a bare session or the raw-data export ({ session, metrics, ... }) from web or iOS. */
export function parseSessionJson(text: string): Session {
  const o = JSON.parse(text)
  const s = (o && o.session && o.session.layout ? o.session : o) as Session
  if (!s || !s.layout || !Array.isArray(s.layout.words) || !Array.isArray(s.samples) || !s.passage) throw new Error('Not a GazeTrace session file')
  return { ...s, id: s.id || 'imp' + Date.now().toString(36), calibration: s.calibration ?? null }
}

export interface Session {
  id: string
  createdAt: string
  passage: { id: string; title: string; level: string }
  layout: Layout
  samples: GazeSample[]
  /** truedepth = iPhone Face ID camera (ARKit) from the iOS app; touch = iOS finger simulation */
  source: 'webcam' | 'mouse' | 'demo' | 'truedepth' | 'touch'
  calibration: CalibrationQuality | null
  comprehension?: { correct: number; total: number }
  /** extras recorded by the iOS TrueDepth app (ignored by the analysis) */
  ios?: IOSExtras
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
