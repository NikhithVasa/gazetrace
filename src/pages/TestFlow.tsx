import { useEffect, useRef, useState } from 'react'
import { useNavigate, useSearchParams } from 'react-router-dom'
import { engine, type EngineStatus, type GazeMode } from '../gaze/engine'
import { Calibration } from '../components/Calibration'
import { Validation } from '../components/Validation'
import { ReadingStage } from '../components/ReadingStage'
import { GazeDot } from '../components/GazeDot'
import { PASSAGES, type Passage } from '../data/passages'
import type { CalibrationQuality, Session } from '../lib/session'
import type { GazeSample, Layout } from '../analysis/types'
import { saveLocal } from '../lib/storage'

type Step = 'setup' | 'calibrate' | 'validate' | 'pick' | 'read' | 'questions'
const STEP_LABELS: [Step, string][] = [['setup', 'Camera check'], ['calibrate', 'Calibrate'], ['validate', 'Validate'], ['pick', 'Choose text'], ['read', 'Read'], ['questions', 'Questions']]

const enterFs = () => { document.documentElement.requestFullscreen?.().catch(() => {}) }
const exitFs = () => { if (document.fullscreenElement) document.exitFullscreen().catch(() => {}) }

export function TestFlow() {
  const [params] = useSearchParams()
  const nav = useNavigate()
  const [step, setStep] = useState<Step>('setup')
  const [mode, setMode] = useState<GazeMode | null>(null)
  const [status, setStatus] = useState<EngineStatus>(engine.status)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState('')
  const [calibN, setCalibN] = useState(13)
  const [quality, setQuality] = useState<CalibrationQuality | null>(null)
  const [passage, setPassage] = useState<Passage>(PASSAGES[3])
  const [custom, setCustom] = useState('')
  const [useCustom, setUseCustom] = useState(false)
  const [fontSize, setFontSize] = useState(28)
  const [recorded, setRecorded] = useState<{ layout: Layout; samples: GazeSample[] } | null>(null)
  const [answers, setAnswers] = useState<number[]>([])
  const camRef = useRef<HTMLDivElement>(null)

  useEffect(() => engine.onStatus(setStatus), [])
  useEffect(() => () => { engine.stop(); exitFs() }, [])
  useEffect(() => {
    if (camRef.current && engine.video && !camRef.current.contains(engine.video)) camRef.current.prepend(engine.video)
  })

  const start = async (m: GazeMode) => {
    setLoading(true)
    setError('')
    try {
      await engine.start(m)
      engine.resetCalibration()
      setMode(m)
    } catch (e: any) {
      setError(e?.name === 'NotAllowedError' ? 'Camera permission was denied. Allow camera access in your browser, or use mouse mode.' : `Could not start the camera (${e?.message ?? e}). You can use mouse mode instead.`)
    } finally {
      setLoading(false)
    }
  }
  useEffect(() => { if (params.get('mode') === 'mouse' && !mode) start('mouse') }, []) // eslint-disable-line

  const text = useCustom && custom.trim().split(/\s+/).length >= 15 ? custom.trim() : passage.text
  const activePassage = useCustom && text === custom.trim() ? { id: 'custom', title: 'Your text', level: 'Custom', text, questions: [] } : passage

  const finish = (comp?: { correct: number; total: number }) => {
    if (!recorded) return
    const s: Session = {
      id: `s${Date.now().toString(36)}`,
      createdAt: new Date().toISOString(),
      passage: { id: activePassage.id, title: activePassage.title, level: activePassage.level },
      layout: recorded.layout,
      samples: recorded.samples,
      source: mode === 'mouse' ? 'mouse' : 'webcam',
      calibration: quality,
      comprehension: comp,
    }
    saveLocal(s)
    exitFs()
    engine.stop()
    nav(`/results/${s.id}`, { state: { session: s, fresh: true } })
  }

  const distOk = status.distanceCm > 35 && status.distanceCm < 90
  const idx = STEP_LABELS.findIndex(([k]) => k === step)

  return (
    <div>
      <div className="steps">{STEP_LABELS.map(([k, l], i) => <div key={k} className={i === idx ? 'on' : i < idx ? 'done' : ''}>{i + 1}. {l}</div>)}</div>

      {step === 'setup' && (
        <div className="grid g2">
          <div className="card">
            <h2>Camera check</h2>
            {!mode && (
              <>
                <p className="muted">GazeTrace uses your webcam to find your irises (on-device, nothing is uploaded). For best accuracy: sit 50–70 cm from the screen, light your face from the front, and keep your head still.</p>
                <div className="row">
                  <button className="btn primary" onClick={() => start('webcam')} disabled={loading}>{loading ? 'Loading face model…' : 'Use my webcam'}</button>
                  <button className="btn" onClick={() => start('mouse')} disabled={loading}>No camera? Use mouse simulation</button>
                </div>
                {error && <p className="pill bad" style={{ marginTop: 14, borderRadius: 8, padding: '8px 12px' }}>{error}</p>}
              </>
            )}
            {mode === 'webcam' && (
              <>
                <div className="cam" ref={camRef}><div className="frame" /></div>
                <div className="row" style={{ marginTop: 12 }}>
                  <span className={`pill ${status.face ? 'ok' : 'bad'}`}><span className="dot" style={{ background: status.face ? '#2dd4bf' : '#f43f5e' }} />{status.face ? 'Face found' : 'No face'}</span>
                  <span className={`pill ${distOk ? 'ok' : 'warn'}`}>Distance ≈ {status.distanceCm ? Math.round(status.distanceCm) : '–'} cm</span>
                  <span className={`pill ${status.fps >= 15 ? 'ok' : 'warn'}`}>{status.fps} fps</span>
                </div>
              </>
            )}
            {mode === 'mouse' && <p className="muted">Mouse simulation: the pointer stands in for your gaze. Move it along the words as you read to see how the analysis works.</p>}
            {mode && (
              <div className="row" style={{ marginTop: 16 }}>
                <button className="btn primary" disabled={mode === 'webcam' && !status.face} onClick={() => { enterFs(); setStep('calibrate') }}>Start calibration</button>
                <button className="btn ghost" onClick={() => { engine.stop(); setMode(null) }}>Change mode</button>
              </div>
            )}
          </div>
          <div className="card">
            <h3>Before you start</h3>
            <ul className="muted" style={{ lineHeight: 1.8, paddingLeft: 18 }}>
              <li>Wear your usual glasses or contacts.</li>
              <li>Avoid strong light behind you (windows).</li>
              <li>Keep your head still — rest your chin on your hand if it helps.</li>
              <li>The test takes about 3 minutes and switches to full screen.</li>
            </ul>
            <div className="notice">Not a medical device. Results are an approximate, educational view of your reading pattern.</div>
          </div>
        </div>
      )}

      {step === 'calibrate' && <Calibration onDone={(n) => { setCalibN(n); setStep('validate') }} onCancel={() => { exitFs(); setStep('setup') }} />}
      {step === 'validate' && <Validation calibPoints={calibN} onRecalibrate={() => { engine.resetCalibration(); setStep('calibrate') }} onAccept={(q) => { setQuality(q); setStep('pick') }} />}

      {step === 'pick' && (
        <div className="grid" style={{ gap: 18 }}>
          <div className="row between">
            <div><h2 style={{ margin: 0 }}>Choose a passage</h2><p className="muted" style={{ margin: '6px 0 0' }}>Pick the level that suits the reader. Each passage has two short comprehension questions.</p></div>
            <div className="row">
              <label className="small muted">Text size</label>
              <select value={fontSize} onChange={(e) => setFontSize(Number(e.target.value))} style={{ width: 110 }}>
                {[24, 28, 32, 36].map((s) => <option key={s} value={s}>{s}px</option>)}
              </select>
              <button className="btn primary" onClick={() => { enterFs(); setStep('read') }}>Start reading</button>
            </div>
          </div>
          <div className="grid g4">
            {PASSAGES.map((p) => (
              <div key={p.id} className={`card passage-pick ${!useCustom && passage.id === p.id ? 'sel' : ''}`} onClick={() => { setPassage(p); setUseCustom(false) }}>
                <div className="pill">{p.level}</div>
                <h3 style={{ marginTop: 10 }}>{p.title}</h3>
                <p className="small muted" style={{ margin: 0 }}>{p.text.slice(0, 110)}…</p>
              </div>
            ))}
          </div>
          <div className={`card passage-pick ${useCustom ? 'sel' : ''}`} onClick={() => setUseCustom(true)}>
            <h3>Or paste your own text</h3>
            <textarea rows={4} placeholder="Paste 40–120 words — a page from a school book, a work document…" value={custom} onChange={(e) => { setCustom(e.target.value); setUseCustom(true) }} />
            {useCustom && custom.trim().split(/\s+/).length < 15 && <p className="small muted">At least 15 words, please.</p>}
          </div>
          <GazeDot />
        </div>
      )}

      {step === 'read' && (
        <ReadingStage text={text} fontSize={fontSize} onCancel={() => { exitFs(); setStep('pick') }}
          onDone={(layout, samples) => { setRecorded({ layout, samples }); exitFs(); setStep('questions') }} />
      )}

      {step === 'questions' && recorded && (
        <div className="card" style={{ maxWidth: 680 }}>
          <h2>Quick comprehension check</h2>
          {activePassage.questions.length === 0 ? <p className="muted">No questions for custom text.</p> : activePassage.questions.map((q, qi) => (
            <div key={qi} style={{ marginBottom: 16 }}>
              <p style={{ fontWeight: 600, marginBottom: 6 }}>{qi + 1}. {q.q}</p>
              <div className="row">
                {q.options.map((o, oi) => (
                  <label key={oi} className="toggle" style={{ border: '1px solid var(--line)', borderRadius: 8, padding: '6px 10px', color: answers[qi] === oi ? '#e2e8f0' : undefined }}>
                    <input type="radio" name={`q${qi}`} checked={answers[qi] === oi} onChange={() => { const a = [...answers]; a[qi] = oi; setAnswers(a) }} />{o}
                  </label>
                ))}
              </div>
            </div>
          ))}
          <div className="row">
            <button className="btn primary" onClick={() => finish(activePassage.questions.length ? { correct: activePassage.questions.filter((q, i) => answers[i] === q.answer).length, total: activePassage.questions.length } : undefined)}>See my report</button>
            {activePassage.questions.length > 0 && <button className="btn ghost" onClick={() => finish()}>Skip</button>}
          </div>
        </div>
      )}
    </div>
  )
}
