import { useMemo } from 'react'
import { Link } from 'react-router-dom'
import { Report } from '../components/Report'
import { buildDemoSession } from '../lib/demo'

export function Demo() {
  const session = useMemo(() => buildDemoSession(), [])
  return (
    <div>
      <div className="notice" style={{ marginBottom: 18, borderColor: '#115e59', background: '#04201f', color: '#99f6e4' }}>
        Demo report — no webcam needed. This recording is a simulated reader with webcam-level noise and vertical drift, run through the same analysis pipeline as a live test. Notice the orange look-back near the bottom of the passage. <Link to="/test">Take the real test →</Link>
      </div>
      <Report session={session} />
    </div>
  )
}
