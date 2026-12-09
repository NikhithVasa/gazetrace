import { useEffect, useMemo, useState } from 'react'
import { engine } from '../gaze/engine'
import type { CalibPoint } from '../gaze/model'

// 13 targets: 3x3 grid + 4 inner points, visited in shuffled order
const GRID = [[0.06, 0.08], [0.5, 0.08], [0.94, 0.08], [0.06, 0.5], [0.5, 0.5], [0.94, 0.5], [0.06, 0.92], [0.5, 0.92], [0.94, 0.92], [0.28, 0.29], [0.72, 0.29], [0.28, 0.71], [0.72, 0.71]]

export function Calibration({ onDone, onCancel }: { onDone: (n: number) => void; onCancel: () => void }) {
  const order = useMemo(() => {
    const rest = GRID.slice(1).filter((p) => !(p[0] === 0.5 && p[1] === 0.5))
    for (let i = rest.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [rest[i], rest[j]] = [rest[j], rest[i]] }
    return [[0.5, 0.5], GRID[0], ...rest]
  }, [])
  const [idx, setIdx] = useState(0)
  const [collecting, setCollecting] = useState(false)
  const [points, setPoints] = useState<CalibPoint[]>([])
  const [error, setError] = useState('')
  const mouse = engine.mode === 'mouse'

  const target = order[idx]
  const tx = target ? target[0] * innerWidth : 0
  const ty = target ? target[1] * innerHeight : 0

  const hit = async () => {
    if (collecting || !target) return
    setCollecting(true)
    await new Promise((r) => setTimeout(r, 250))
    const feats = await engine.collectFeatures(900)
    setCollecting(false)
    if (feats.length < 6 && !mouse) {
      setError('Lost track of your face — keep your head inside the frame and click the dot again.')
      return
    }
    setError('')
    const next = [...points, { x: tx, y: ty, feats }]
    setPoints(next)
    if (idx + 1 < order.length) setIdx(idx + 1)
    else {
      const ok = engine.calibrate(next)
      if (ok) onDone(next.length)
      else { setError('Calibration failed — please try again.'); setPoints([]); setIdx(0) }
    }
  }

  useEffect(() => {
    const k = (e: KeyboardEvent) => {
      if (e.code === 'Space') { e.preventDefault(); hit() }
      if (e.code === 'Escape') onCancel()
    }
    addEventListener('keydown', k)
    return () => removeEventListener('keydown', k)
  })

  return (
    <div className="calib-stage">
      <div style={{ position: 'absolute', top: 0, left: 0, right: 0 }}><div className="progress"><div style={{ width: `${(idx / order.length) * 100}%` }} /></div></div>
      {idx < 2 && (
        <div className="calib-help">
          <h2 style={{ color: '#e2e8f0' }}>Calibration</h2>
          <p>{mouse ? 'Mouse mode: click each dot.' : 'Keep your head still. Look at the centre of each dot and click it (or press Space) while you keep looking until it shrinks.'}</p>
          <p className="small">Point {idx + 1} of {order.length} · Esc to cancel</p>
        </div>
      )}
      {points.map((p, k) => <div key={`done${k}`} style={{ position: 'absolute', left: p.x - 4, top: p.y - 4, width: 8, height: 8, borderRadius: '50%', background: '#2dd4bf', opacity: 0.35 }} />)}
      {error && <div className="calib-help" style={{ top: '62%' }}><span className="pill bad">{error}</span></div>}
      {target && <button aria-label={`Calibration point ${idx + 1}`} className={`calib-target ${collecting ? 'collecting' : ''}`} style={{ left: tx, top: ty }} onClick={hit} key={idx} />}
    </div>
  )
}
