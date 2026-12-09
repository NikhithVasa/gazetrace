import { useEffect, useMemo, useState } from 'react'
import { Link } from 'react-router-dom'
import { analyze } from '../analysis/analyze'
import { buildDemoSession } from '../lib/demo'
import { ScanpathView } from '../components/ScanpathView'

function LivePreview() {
  const session = useMemo(() => buildDemoSession(7), [])
  const analysis = useMemo(() => analyze(session.samples, session.layout), [session])
  const t0 = analysis.fixations[0]?.start ?? 0
  const t1 = analysis.fixations[analysis.fixations.length - 1]?.end ?? 1
  const [cursor, setCursor] = useState(t0)
  useEffect(() => {
    let raf = 0, last = performance.now()
    const step = (now: number) => {
      setCursor((c) => (c > t1 + 2500 ? t0 : c + (now - last) * 1.6))
      last = now
      raf = requestAnimationFrame(step)
    }
    raf = requestAnimationFrame(step)
    return () => cancelAnimationFrame(raf)
  }, [t0, t1])
  return (
    <div className="svgwrap" style={{ boxShadow: '0 30px 80px #0008' }}>
      <ScanpathView layout={session.layout} analysis={analysis} samples={session.samples} cursor={cursor}
        opts={{ showPath: true, showNumbers: true, showHeat: true, showRaw: false, corrected: true, onlyRegressions: false }} />
    </div>
  )
}

export function Home() {
  return (
    <div>
      <section className="hero">
        <div>
          <div className="eyebrow">Reading eye-movement test · webcam only</div>
          <h1>See <span>exactly how your eyes read</span>, word by word.</h1>
          <p className="lead">GazeTrace brings the eye-doctor's reading test to any laptop. Read a short paragraph while your webcam tracks your eyes, then replay every fixation, saccade, return sweep and look-back on the text — with clinical-style metrics you can save and compare.</p>
          <div className="row" style={{ marginTop: 22 }}>
            <Link to="/test" className="btn primary">Start the 3-minute test</Link>
            <Link to="/demo" className="btn">View a demo report</Link>
          </div>
          <p className="small muted" style={{ marginTop: 16 }}>No install, no account needed. Video never leaves your device.</p>
        </div>
        <LivePreview />
      </section>

      <section className="grid g3" style={{ marginBottom: 28 }}>
        <div className="card feature">
          <h3>👁️ In-browser eye tracking</h3>
          <p>MediaPipe iris landmarks, a 13-point personal calibration with validation in degrees, head-pose compensation and One Euro smoothing — all on-device.</p>
        </div>
        <div className="card feature">
          <h3>📖 Word-level analysis</h3>
          <p>Fixations (I-DT), saccades, regressions, return sweeps and skipped words, with drift-corrected line snapping from reading research.</p>
        </div>
        <div className="card feature">
          <h3>📊 Clinical-style report</h3>
          <p>Animated scanpath replay, dwell heat map, an eye-movement recording chart, reading rate and regression metrics — export as PDF or PNG.</p>
        </div>
      </section>

      <section className="grid g2" style={{ marginBottom: 28 }}>
        <div className="card">
          <h3>Why it matters</h3>
          <p className="muted">Eye-movement patterns during reading — many fixations, frequent regressions, losing the line — are among the signs specialists look at for reading difficulties such as dyslexia or binocular vision problems. Clinical infrared trackers are expensive and only found in specialist offices. GazeTrace makes a first look free and accessible to parents, teachers and adults anywhere, so they know when to ask a professional.</p>
        </div>
        <div className="card">
          <h3>How the test works</h3>
          <ol className="muted" style={{ lineHeight: 1.9, paddingLeft: 18, margin: 0 }}>
            <li>Camera check: sit about an arm's length away with your face evenly lit.</li>
            <li>Calibration: look at and click 13 dots; a 5-point validation measures accuracy.</li>
            <li>Read a passage at your level (or paste your own text) silently, at your normal pace.</li>
            <li>Answer two quick questions, then explore your report.</li>
          </ol>
        </div>
      </section>
      <div className="notice">GazeTrace is an educational screening aid, not a medical device. It cannot diagnose dyslexia or any eye condition. Webcam eye tracking is typically accurate to 1.5–4° of visual angle, compared with about 0.5° for clinical infrared trackers, so results are approximate.</div>
    </div>
  )
}
