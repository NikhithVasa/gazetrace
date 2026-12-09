import { useEffect, useRef } from 'react'
import { engine } from '../gaze/engine'

export function GazeDot() {
  const ref = useRef<HTMLDivElement>(null)
  useEffect(() => engine.subscribe((s) => {
    const el = ref.current
    if (!el) return
    el.style.opacity = s.valid ? '1' : '0'
    if (s.valid) el.style.transform = `translate(${s.x}px, ${s.y}px)`
  }), [])
  return <div ref={ref} className="gaze-dot" style={{ left: 0, top: 0 }} />
}
