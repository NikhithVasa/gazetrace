import { useEffect, useState } from 'react'
import { engine } from '../gaze/engine'
import { pxToDeg } from '../gaze/features'
import type { CalibrationQuality } from '../lib/session'

const PTS = [[0.5, 0.5], [0.22, 0.25], [0.78, 0.25], [0.22, 0.75], [0.78, 0.75]]

export function Validation({ onAccept, onRecalibrate, calibPoints }: { onAccept: (q: CalibrationQuality) => void; onRecalibrate: () => void; calibPoints: number }) {
  const [idx, setIdx] = useState(0)
  const [results, setResults] = useState<{ tx: number; ty: number; mx: number; my: number; err: number; prec: number }[]>([])
  const done = idx >= PTS.length

  useEffect(() => {
    if (done) return
    let cancelled = false
    const [fx, fy] = PTS[idx]
    const tx = fx * innerWidth, ty = fy * innerHeight
    ;(async () => {
      await new Promise((r) => setTimeout(r, 700))
      const g = await engine.collectGaze(900)
      if (cancelled) return
      const med = (a: number[]) => { const s = [...a].sort((p, q) => p - q); return s[Math.floor(s.length / 2)] ?? NaN }
      const mx = med(g.map((s) => s.x)), my = med(g.map((s) => s.y))
      let ss = 0
      for (let k = 1; k < g.length; k++) ss += (g[k].x - g[k - 1].x) ** 2 + (g[k].y - g[k - 1].y) ** 2
      const prec = g.length > 1 ? Math.sqrt(ss / (g.length - 1)) : NaN
      setResults((r) => [...r, { tx, ty, mx, my, err: Number.isFinite(mx) ? Math.hypot(mx - tx, my - ty) : 999, prec }])
      setIdx((i) => i + 1)
    })()
    return () => { cancelled = true }
  }, [idx, done])

  const accuracyPx = results.length ? results.reduce((s, r) => s + r.err, 0) / results.length : 0
  const precisionPx = results.length ? results.reduce((s, r) => s + (Number.isFinite(r.prec) ? r.prec : 0), 0) / results.length : 0
  const distanceCm = engine.status.distanceCm || 60
  const deg = pxToDeg(accuracyPx, distanceCm)
  const quality = deg < 2 ? ['ok', 'Good — word-level mapping will be reliable'] : deg < 3.5 ? ['warn', 'Fair — line-level mapping is reliable, words approximate'] : ['bad', 'Poor — recalibrate with better lighting and a steadier head']

  return (
    <div className="calib-stage" style={{ cursor: 'default' }}>
      {!done && PTS[idx] && (
        <>
          <div className="calib-target" style={{ left: PTS[idx][0] * innerWidth, top: PTS[idx][1] * innerHeight, background: 'radial-gradient(circle,#fff 0 3px,#38bdf8 4px 9px,#38bdf855 10px)' }} key={idx} />
          <div className="calib-help" style={{ top: '90%' }}><p>Validation {idx + 1}/{PTS.length} — just look at the blue dot{engine.mode === 'mouse' ? ' (mouse mode: move the pointer onto it)' : ''}.</p></div>
        </>
      )}
      {done && (
        <>
          <svg style={{ position: 'absolute', inset: 0, width: '100%', height: '100%' }}>
            {results.map((r, k) => (
              <g key={k}>
                <circle cx={r.tx} cy={r.ty} r={8} fill="none" stroke="#38bdf8" strokeWidth={2} />
                {Number.isFinite(r.mx) && <><line x1={r.tx} y1={r.ty} x2={r.mx} y2={r.my} stroke="#f59e0b" /><circle cx={r.mx} cy={r.my} r={5} fill="#f59e0b" /></>}
                <text x={r.tx + 12} y={r.ty - 10} fill="#94a3b8" fontSize={12}>{Math.round(r.err)} px</text>
              </g>
            ))}
          </svg>
          <div className="card" style={{ position: 'absolute', left: '50%', top: '50%', transform: 'translate(-50%,-50%)', width: 'min(460px, 92vw)' }}>
            <h2>Calibration check</h2>
            <div className="grid g3" style={{ margin: '12px 0' }}>
              <div className="metric"><div className="v">{Math.round(accuracyPx)}<span className="small"> px</span></div><div className="l">Accuracy</div></div>
              <div className="metric"><div className="v">{deg.toFixed(1)}°</div><div className="l">Visual angle</div></div>
              <div className="metric"><div className="v">{Math.round(precisionPx)}<span className="small"> px</span></div><div className="l">Precision (RMS)</div></div>
            </div>
            <p><span className={`pill ${quality[0]}`}>{quality[1]}</span></p>
            <p className="small muted">Blue rings are targets, orange dots are where we estimated you looked. Viewing distance ≈ {Math.round(distanceCm)} cm (estimated from iris size). Clinical infrared trackers reach ≈0.5°.</p>
            <div className="row">
              <button className="btn" onClick={onRecalibrate}>Recalibrate</button>
              <button className="btn primary" onClick={() => onAccept({ accuracyPx, accuracyDeg: deg, precisionPx, distanceCm, points: calibPoints })}>Continue to reading</button>
            </div>
          </div>
        </>
      )}
    </div>
  )
}
