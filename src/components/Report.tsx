import { useEffect, useMemo, useRef, useState } from 'react'
import { analyze } from '../analysis/analyze'
import { ADULT_REFERENCE, band, plainSummary } from '../analysis/summary'
import { SOURCE_LABEL, type Session } from '../lib/session'
import { download, exportPdf, reportPng } from '../lib/exportReport'
import { ScanpathView, type ScanpathOptions } from './ScanpathView'
import { EyeTrace } from './EyeTrace'
import { KIND_COLOR, KIND_LABEL } from './colors'

function Metric({ v, l, range: refRange, b }: { v: string; l: string; range?: string; b?: 'low' | 'typical' | 'high' }) {
  return (
    <div className="metric">
      <div className="row between">
        <div className="v">{v}</div>
        {b && <span className={`pill ${b === 'typical' ? 'ok' : 'warn'}`}>{b}</span>}
      </div>
      <div className="l">{l}</div>
      {refRange && <div className="ref">Typical adult: {refRange}</div>}
    </div>
  )
}

export function Report({ session, actions }: { session: Session; actions?: React.ReactNode }) {
  const analysis = useMemo(() => analyze(session.samples, session.layout), [session])
  const m = analysis.metrics
  const fx = analysis.fixations
  const tStart = fx[0]?.start ?? 0
  const tEnd = fx[fx.length - 1]?.end ?? 0
  const [cursor, setCursor] = useState(tEnd)
  const [playing, setPlaying] = useState(false)
  const [speed, setSpeed] = useState(1)
  const [opts, setOpts] = useState<ScanpathOptions>({ showPath: true, showNumbers: true, showHeat: true, showRaw: false, corrected: true, onlyRegressions: false })
  const reportRef = useRef<HTMLDivElement>(null)
  const [busy, setBusy] = useState('')

  useEffect(() => {
    if (!playing) return
    let raf = 0, last = performance.now()
    const step = (now: number) => {
      setCursor((c) => {
        const n = c + (now - last) * speed
        if (n >= tEnd) { setPlaying(false); return tEnd }
        return n
      })
      last = now
      raf = requestAnimationFrame(step)
    }
    raf = requestAnimationFrame(step)
    return () => cancelAnimationFrame(raf)
  }, [playing, speed, tEnd])

  const play = () => {
    if (cursor >= tEnd) setCursor(tStart)
    setPlaying(!playing)
  }
  const summary = plainSummary(analysis)
  const tog = (k: keyof ScanpathOptions) => setOpts((o) => ({ ...o, [k]: !o[k] }))
  const topWords = [...analysis.words].filter((w) => w.dwell > 0).sort((a, b) => b.dwell - a.dwell).slice(0, 8)
  const skipped = analysis.words.filter((w) => w.skipped)
  const fname = `gazetrace-${session.passage.id}-${session.createdAt.slice(0, 10)}`
  const cal = session.calibration
  const curFix = fx.filter((f) => f.start <= cursor).length

  const exportAs = async (kind: 'png' | 'pdf' | 'json') => {
    if (!reportRef.current) return
    setBusy(kind)
    const was = cursor
    setCursor(tEnd)
    await new Promise((r) => setTimeout(r, 60))
    try {
      if (kind === 'png') download(await reportPng(reportRef.current), `${fname}.png`)
      else if (kind === 'pdf') await exportPdf(reportRef.current, `${fname}.pdf`)
      else download('data:application/json;charset=utf-8,' + encodeURIComponent(JSON.stringify({ session, metrics: m, fixations: fx, saccades: analysis.saccades }, null, 1)), `${fname}.json`)
    } finally {
      setCursor(was)
      setBusy('')
    }
  }

  return (
    <div>
      <div className="row between" style={{ marginBottom: 14 }}>
        <div className="row">
          <button className="btn small" onClick={() => exportAs('pdf')} disabled={!!busy}>{busy === 'pdf' ? 'Exporting…' : 'Export PDF'}</button>
          <button className="btn small" onClick={() => exportAs('png')} disabled={!!busy}>{busy === 'png' ? 'Exporting…' : 'Export PNG'}</button>
          <button className="btn small ghost" onClick={() => exportAs('json')}>Raw data (JSON)</button>
        </div>
        <div className="row">{actions}</div>
      </div>
      <div ref={reportRef} className="report grid" style={{ gap: 18 }}>
        <div className="card">
          <div className="row between">
            <div>
              <div className="eyebrow">Reading eye-movement report</div>
              <h2 style={{ margin: '6px 0 4px' }}>{session.passage.title} <span className="muted" style={{ fontWeight: 500, fontSize: 16 }}>· {session.passage.level}</span></h2>
              <div className="muted small">
                {new Date(session.createdAt).toLocaleString()} · {SOURCE_LABEL[session.source] ?? session.source} · {m.wordCount} words · {m.readingTimeSec.toFixed(1)} s
              </div>
            </div>
            <div className="row">
              {cal && <span className={`pill ${cal.accuracyDeg < 2 ? 'ok' : cal.accuracyDeg < 3.5 ? 'warn' : 'bad'}`}>Calibration ±{cal.accuracyDeg.toFixed(1)}° ({Math.round(cal.accuracyPx)} px)</span>}
              <span className="pill">Drift corr. {Math.round(analysis.drift.offset)} px · ×{analysis.drift.scale.toFixed(2)}</span>
              {session.comprehension && <span className="pill ok">Comprehension {session.comprehension.correct}/{session.comprehension.total}</span>}
            </div>
          </div>
        </div>

        <div className="grid g4">
          <Metric v={`${Math.round(m.wpm)}`} l="Reading rate (words / min)" range={`${ADULT_REFERENCE.wpm[0]}–${ADULT_REFERENCE.wpm[1]}`} b={band(m.wpm, ADULT_REFERENCE.wpm)} />
          <Metric v={`${Math.round(m.fixationsPer100)}`} l="Fixations per 100 words" range={`${ADULT_REFERENCE.fixationsPer100[0]}–${ADULT_REFERENCE.fixationsPer100[1]}`} b={band(m.fixationsPer100, ADULT_REFERENCE.fixationsPer100)} />
          <Metric v={`${Math.round(m.avgFixationMs)} ms`} l="Average fixation duration" range={`${ADULT_REFERENCE.avgFixationMs[0]}–${ADULT_REFERENCE.avgFixationMs[1]} ms`} b={band(m.avgFixationMs, ADULT_REFERENCE.avgFixationMs)} />
          <Metric v={`${Math.round(m.regressionRate)}%`} l={`Regression rate (${m.regressionCount} in-line, ${m.lineRegressionCount} look-back)`} range={`${ADULT_REFERENCE.regressionRate[0]}–${ADULT_REFERENCE.regressionRate[1]}%`} b={band(m.regressionRate, ADULT_REFERENCE.regressionRate)} />
          <Metric v={`${m.returnSweeps}`} l="Return sweeps" />
          <Metric v={`${m.skippedWords}`} l={`Words skipped (${Math.round(m.skipRate)}%)`} />
          <Metric v={m.avgSpan.toFixed(2)} l="Words per forward saccade" />
          <Metric v={`${Math.round(m.onTextRatio * 100)}%`} l="Fixations mapped to a word" />
        </div>

        <div className="card">
          <div className="row between" style={{ marginBottom: 12 }}>
            <h3 style={{ margin: 0 }}>Scanpath replay</h3>
            <div className="legend">
              {(['progressive', 'regression', 'line-regression', 'return-sweep', 'line-skip'] as const).map((k) => (
                <span key={k}><i style={{ background: KIND_COLOR[k] }} />{KIND_LABEL[k]}</span>
              ))}
            </div>
          </div>
          <div className="controls" style={{ marginBottom: 12 }}>
            <button className="btn small primary" onClick={play} aria-label={playing ? 'Pause' : 'Play'}>{playing ? '❚❚ Pause' : '▶ Replay'}</button>
            <select value={speed} onChange={(e) => setSpeed(Number(e.target.value))} style={{ width: 80 }}>
              {[0.25, 0.5, 1, 2, 4].map((s) => <option key={s} value={s}>{s}×</option>)}
            </select>
            <input type="range" min={tStart} max={tEnd} value={cursor} onChange={(e) => { setPlaying(false); setCursor(Number(e.target.value)) }} aria-label="Replay position" />
            <span className="small muted" style={{ minWidth: 150, textAlign: 'right' }}>{((cursor - tStart) / 1000).toFixed(1)} s · fixation {curFix}/{fx.length}</span>
          </div>
          <div className="row" style={{ marginBottom: 12, gap: 16 }}>
            <label className="toggle"><input type="checkbox" checked={opts.showPath} onChange={() => tog('showPath')} />Saccade arrows</label>
            <label className="toggle"><input type="checkbox" checked={opts.showNumbers} onChange={() => tog('showNumbers')} />Fixation order</label>
            <label className="toggle"><input type="checkbox" checked={opts.showHeat} onChange={() => tog('showHeat')} />Word dwell heat map</label>
            <label className="toggle"><input type="checkbox" checked={opts.onlyRegressions} onChange={() => tog('onlyRegressions')} />Regressions only</label>
            <label className="toggle"><input type="checkbox" checked={opts.corrected} onChange={() => tog('corrected')} />Line-snapped (drift corrected)</label>
            <label className="toggle"><input type="checkbox" checked={opts.showRaw} onChange={() => tog('showRaw')} />Raw gaze samples</label>
          </div>
          <div className="svgwrap">
            <ScanpathView layout={session.layout} analysis={analysis} samples={session.samples} cursor={cursor} opts={opts} />
          </div>
          <p className="small muted" style={{ marginBottom: 0 }}>Circles are fixations, numbered in order and sized by duration. Arrows show saccade direction; dashed grey arrows are return sweeps to the next line; orange arrows are jumps back to earlier lines.</p>
        </div>

        <div className="card">
          <h3>Eye-movement recording</h3>
          <div className="svgwrap"><EyeTrace layout={session.layout} analysis={analysis} cursor={cursor} /></div>
          <p className="small muted" style={{ marginBottom: 0 }}>Top: horizontal eye position across each line over time — each line climbs like a staircase and drops back at the return sweep. Bottom: which line was being read; a jump upward is a look-back.</p>
        </div>

        <div className="grid g2">
          <div className="card">
            <h3>What this pattern means</h3>
            <ul className="summary">{summary.map((s, k) => <li key={k}>{s}</li>)}</ul>
            {session.ios && (
            <div className="notice" data-testid="ios-extras">
              Recorded on {session.ios.device} with the TrueDepth camera at {Math.round(session.ios.frameRate)} fps ({session.ios.orientation}).{' '}
              {session.ios.blinks.length} blinks in {m.readingTimeSec.toFixed(0)} s ({(session.ios.blinks.length / Math.max(m.readingTimeSec / 60, 1 / 60)).toFixed(1)}/min).
            </div>
          )}
          <div className="notice">Educational screening aid, not a medical device or diagnosis. Webcam eye tracking is far less precise than clinical infrared trackers (typically 1.5–4° vs 0.5°). Talk to an optometrist or reading specialist about any concern.</div>
          </div>
          <div className="card">
            <h3>Per-line breakdown</h3>
            <table>
              <thead><tr><th>Line</th><th>Fixations</th><th>Regressions</th><th>Time</th><th>Visits</th></tr></thead>
              <tbody>
                {analysis.lines.map((l) => (
                  <tr key={l.line}><td>L{l.line + 1}</td><td>{l.fixations}</td><td style={{ color: l.regressions ? '#fda4af' : undefined }}>{l.regressions}</td><td>{(l.dwell / 1000).toFixed(1)} s</td><td style={{ color: l.visits > 1 ? '#fcd34d' : undefined }}>{l.visits}</td></tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>

        <div className="grid g2">
          <div className="card">
            <h3>Longest-dwell words</h3>
            <table>
              <thead><tr><th>Word</th><th>Total dwell</th><th>Fixations</th><th>Look-backs in</th></tr></thead>
              <tbody>
                {topWords.map((w) => (
                  <tr key={w.word}><td>{session.layout.words[w.word].text}</td><td>{Math.round(w.dwell)} ms</td><td>{w.fixations}</td><td>{w.regressionsIn}</td></tr>
                ))}
              </tbody>
            </table>
          </div>
          <div className="card">
            <h3>Skipped words</h3>
            <p className="small muted">Words on lines you read that never received a fixation. Skilled readers skip many short function words.</p>
            <div className="row" style={{ gap: 6 }}>
              {skipped.length ? skipped.map((w) => <span className="pill" key={w.word}>{session.layout.words[w.word].text}</span>) : <span className="muted small">None</span>}
            </div>
            {cal && (
              <>
                <h3 style={{ marginTop: 18 }}>Tracking quality</h3>
                <div className="small muted">Accuracy {Math.round(cal.accuracyPx)} px (≈{cal.accuracyDeg.toFixed(2)}°) · precision {Math.round(cal.precisionPx)} px RMS · viewing distance ≈{Math.round(cal.distanceCm)} cm · {cal.points}-point calibration · sample noise ≈{Math.round(analysis.noisePx ?? 0)} px</div>
              </>
            )}
          </div>
        </div>
      </div>
    </div>
  )
}
