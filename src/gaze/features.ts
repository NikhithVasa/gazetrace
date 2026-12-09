/** Landmark indices in the MediaPipe 478-point face mesh (with iris refinement). */
export const LM = {
  rOuter: 33, rInner: 133, rUpper: 159, rLower: 145, rIris: 468,
  lInner: 362, lOuter: 263, lUpper: 386, lLower: 374, lIris: 473,
  rIrisRing: [469, 470, 471, 472],
}

type P = { x: number; y: number; z?: number }

function eyeFeature(a: P, b: P, iris: P, upper: P, lower: P) {
  // eye-local frame from corner a -> b (left-to-right in the image), removes head roll
  const ux = b.x - a.x, uy = b.y - a.y
  const w = Math.hypot(ux, uy) || 1e-6
  const ex = ux / w, ey = uy / w
  const ox = (a.x + b.x) / 2, oy = (a.y + b.y) / 2
  const dx = iris.x - ox, dy = iris.y - oy
  const h = Math.hypot(upper.x - lower.x, upper.y - lower.y)
  return { x: (dx * ex + dy * ey) / w, y: (-dx * ey + dy * ex) / w, open: h / w, w }
}

export interface FaceFeatures {
  /** model input vector (without bias) */
  v: number[]
  /** eye-openness ratio (blink detection) */
  open: number
  /** iris diameter in video pixels (distance estimate) */
  irisPx: number
  /** normalised face centre for framing feedback */
  cx: number
  cy: number
}

/**
 * Gaze features: iris position inside each eye (eye-in-head) plus head pose from the
 * facial transformation matrix (head-pose compensation is learned by the regression).
 */
export function extractFeatures(lm: P[], matrix: number[] | null, videoW: number): FaceFeatures {
  const r = eyeFeature(lm[LM.rOuter], lm[LM.rInner], lm[LM.rIris], lm[LM.rUpper], lm[LM.rLower])
  const l = eyeFeature(lm[LM.lInner], lm[LM.lOuter], lm[LM.lIris], lm[LM.lUpper], lm[LM.lLower])
  const ex = (r.x + l.x) / 2
  const ey = (r.y + l.y) / 2
  const ring = LM.rIrisRing.map((k) => lm[k])
  const irisPx = (Math.hypot(ring[0].x - ring[2].x, ring[0].y - ring[2].y) * videoW + Math.hypot(ring[1].x - ring[3].x, ring[1].y - ring[3].y) * videoW) / 2
  // column-major 4x4: forward axis = column 2, translation = column 3 (cm)
  const m = matrix ?? [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, -50, 1]
  const fx = m[8], fy = m[9], tx = m[12] / 10, ty = m[13] / 10, tz = m[14] / 10
  const nose = lm[1]
  return {
    v: [ex, ey, ex * ex, ey * ey, ex * ey, fx, fy, tx, ty, tz, ex * tz, ey * tz],
    open: (r.open + l.open) / 2,
    irisPx,
    cx: nose.x,
    cy: nose.y,
  }
}

/** Approximate viewing distance from iris size (human iris ≈ 11.7 mm), assuming a ~60° webcam FOV. */
export function estimateDistanceCm(irisPx: number, videoW: number, fovDeg = 60): number {
  if (!irisPx) return 0
  const f = videoW / 2 / Math.tan((fovDeg * Math.PI) / 360)
  return (f * 1.17) / irisPx
}

/** CSS px -> visual degrees at a viewing distance (CSS px nominally 1/96 inch). */
export function pxToDeg(px: number, distanceCm: number): number {
  const cm = (px * 2.54) / 96
  return (Math.atan2(cm, Math.max(20, distanceCm || 60)) * 180) / Math.PI
}
