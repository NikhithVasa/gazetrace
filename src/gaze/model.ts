import { dot, ridgeFit } from './ridge'

export interface CalibPoint {
  x: number
  y: number
  feats: number[][]
}

export interface GazeModel {
  mean: number[]
  std: number[]
  wx: number[]
  wy: number[]
  n: number
}

function robustFilter(feats: number[][]): number[][] {
  if (feats.length < 5) return feats
  const d = feats[0].length
  const med = Array.from({ length: d }, (_, j) => {
    const c = feats.map((f) => f[j]).sort((a, b) => a - b)
    return c[Math.floor(c.length / 2)]
  })
  const mad = Array.from({ length: d }, (_, j) => {
    const c = feats.map((f) => Math.abs(f[j] - med[j])).sort((a, b) => a - b)
    return c[Math.floor(c.length / 2)] || 1e-9
  })
  // keep samples whose primary eye features (0,1) are within 3 MAD of the point median
  return feats.filter((f) => Math.abs(f[0] - med[0]) < 3 * mad[0] * 1.4826 && Math.abs(f[1] - med[1]) < 3 * mad[1] * 1.4826)
}

export function fitModel(points: CalibPoint[], lambda = 0.8): GazeModel | null {
  const rows: number[][] = [], xs: number[] = [], ys: number[] = []
  for (const p of points) for (const f of robustFilter(p.feats)) { rows.push(f); xs.push(p.x); ys.push(p.y) }
  if (rows.length < 20) return null
  const d = rows[0].length
  const mean = Array.from({ length: d }, (_, j) => rows.reduce((s, r) => s + r[j], 0) / rows.length)
  const std = Array.from({ length: d }, (_, j) => Math.sqrt(rows.reduce((s, r) => s + (r[j] - mean[j]) ** 2, 0) / rows.length) || 1)
  const X = rows.map((r) => [1, ...r.map((v, j) => (v - mean[j]) / std[j])])
  return { mean, std, wx: ridgeFit(X, xs, lambda), wy: ridgeFit(X, ys, lambda), n: rows.length }
}

export function predict(m: GazeModel, f: number[]): { x: number; y: number } {
  const v = [1, ...f.map((x, j) => (x - m.mean[j]) / m.std[j])]
  return { x: dot(m.wx, v), y: dot(m.wy, v) }
}
