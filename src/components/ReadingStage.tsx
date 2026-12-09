import { useEffect, useRef, useState } from 'react'
import { engine } from '../gaze/engine'
import type { GazeSample, Layout } from '../analysis/types'
import { measureContainer } from '../lib/measure'
import { GazeDot } from './GazeDot'

/**
 * Full-screen reading test. A drift check at the first word removes residual offset, then
 * gaze samples are recorded in passage-local coordinates (each word is a span with a box).
 */
export function ReadingStage({ text, fontSize, onDone, onCancel }: { text: string; fontSize: number; onDone: (layout: Layout, samples: GazeSample[]) => void; onCancel: () => void }) {
  const box = useRef<HTMLDivElement>(null)
  const [phase, setPhase] = useState<'drift' | 'reading'>('drift')
  const [driftAt, setDriftAt] = useState<{ x: number; y: number } | null>(null)
  const [showGaze, setShowGaze] = useState(false)
  const samples = useRef<GazeSample[]>([])
  const layout = useRef<Layout | null>(null)
  const words = text.split(/\s+/).filter(Boolean)

  // drift check
  useEffect(() => {
    if (phase !== 'drift' || !box.current) return
    const first = box.current.querySelector<HTMLElement>('[data-w]')!.getBoundingClientRect()
    const target = { x: first.left + Math.min(first.width / 2, 12), y: first.top + first.height / 2 }
    setDriftAt(target)
    let cancelled = false
    ;(async () => {
      await new Promise((r) => setTimeout(r, 900))
      const g = await engine.collectGaze(800)
      if (cancelled) return
      if (g.length > 5 && engine.mode === 'webcam') {
        const med = (a: number[]) => { const s = [...a].sort((p, q) => p - q); return s[Math.floor(s.length / 2)] }
        const dx = target.x - med(g.map((s) => s.x)), dy = target.y - med(g.map((s) => s.y))
        if (Math.hypot(dx, dy) < 220) { engine.offset.x += dx; engine.offset.y += dy }
      }
      setPhase('reading')
    })()
    return () => { cancelled = true }
  }, [phase])

  // recording
  useEffect(() => {
    if (phase !== 'reading' || !box.current) return
    const el = box.current
    layout.current = measureContainer(el, fontSize)
    const rect = el.getBoundingClientRect()
    let t0 = -1
    samples.current = []
    const off = engine.subscribe((s) => {
      if (t0 < 0) t0 = s.t
      samples.current.push({ t: s.t - t0, x: s.x - rect.left, y: s.y - rect.top, valid: s.valid })
    })
    return off
  }, [phase, fontSize])

  const finish = () => {
    if (phase !== 'reading' || !layout.current) return
    onDone(layout.current, samples.current)
  }

  useEffect(() => {
    const k = (e: KeyboardEvent) => {
      if (e.code === 'Space') { e.preventDefault(); finish() }
      if (e.code === 'KeyG') setShowGaze((v) => !v)
      if (e.code === 'Escape') onCancel()
    }
    addEventListener('keydown', k)
    return () => removeEventListener('keydown', k)
  })

  return (
    <div className="reading-stage">
      <div ref={box} className="passage passage-box" style={{ fontSize, visibility: 'visible' }}>
        {words.map((w, i) => <span key={i} data-w>{w}</span>).reduce<React.ReactNode[]>((acc, el, i) => (i ? [...acc, ' ', el] : [el]), [])}
      </div>
      {phase === 'drift' && (
        <>
          <div style={{ position: 'fixed', inset: 0, background: '#0a0f1bee' }} />
          {driftAt && <div className="calib-target" style={{ position: 'fixed', left: driftAt.x, top: driftAt.y, zIndex: 2 }} />}
          <div className="hud" style={{ zIndex: 3 }}><span>Look at the dot — the passage appears in a moment. Then read it silently at your normal pace.</span></div>
        </>
      )}
      {phase === 'reading' && (
        <div className="hud">
          <span>Read silently at your normal pace.</span>
          <span>Finished? Press <span className="kbd">Space</span></span>
          <button className="btn small" onClick={finish}>Done</button>
          <span className="muted">· <span className="kbd">G</span> show gaze · <span className="kbd">Esc</span> cancel</span>
        </div>
      )}
      {showGaze && <GazeDot />}
    </div>
  )
}
