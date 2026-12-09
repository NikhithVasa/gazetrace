import type { Analysis, GazeSample, Layout } from '../analysis/types'
import { KIND_COLOR, heat } from './colors'

export interface ScanpathOptions {
  showPath: boolean
  showNumbers: boolean
  showHeat: boolean
  showRaw: boolean
  corrected: boolean
  onlyRegressions: boolean
}

interface Props {
  layout: Layout
  analysis: Analysis
  samples: GazeSample[]
  /** ms; fixations that started after this are hidden */
  cursor: number
  opts: ScanpathOptions
}

export function ScanpathView({ layout, analysis, samples, cursor, opts }: Props) {
  const { fixations, saccades } = analysis
  const visible = fixations.filter((f) => f.start <= cursor)
  const maxDwell = Math.max(1, ...analysis.words.map((w) => w.dwell))
  // heat accumulates with the replay
  const dwellNow = new Map<number, number>()
  for (const f of visible) if (f.word >= 0) dwellNow.set(f.word, (dwellNow.get(f.word) ?? 0) + Math.min(f.dur, cursor - f.start))
  const fy = (f: { y: number; cy: number }) => (opts.corrected ? f.cy : f.y)
  const r = (dur: number) => Math.min(26, 5 + Math.sqrt(dur) * 0.85)
  const current = visible[visible.length - 1]
  const raw = opts.showRaw ? samples.filter((s) => s.valid && s.t <= cursor && s.t > cursor - 600) : []
  const kinds = Object.keys(KIND_COLOR)
  const pad = 20
  return (
    <svg viewBox={`${-pad} ${-pad} ${layout.width + pad * 2} ${layout.height + pad * 2}`} role="img" aria-label="Scanpath over the passage">
      <defs>
        {kinds.map((k) => (
          <marker key={k} id={`arr-${k}`} viewBox="0 0 10 10" refX="9" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">
            <path d="M0,0 L10,5 L0,10 z" fill={KIND_COLOR[k as keyof typeof KIND_COLOR]} />
          </marker>
        ))}
        <filter id="glow"><feGaussianBlur stdDeviation="3" result="b" /><feMerge><feMergeNode in="b" /><feMergeNode in="SourceGraphic" /></feMerge></filter>
      </defs>
      <rect x={-pad} y={-pad} width={layout.width + pad * 2} height={layout.height + pad * 2} fill="#0a0f1b" />
      {layout.words.map((w) => {
        const d = dwellNow.get(w.i) ?? 0
        const ws = analysis.words[w.i]
        const done = cursor >= (fixations[fixations.length - 1]?.end ?? 0)
        return (
          <g key={w.i}>
            {opts.showHeat && d > 0 && <rect x={w.x - 2} y={w.y - 2} width={w.w + 4} height={w.h + 4} rx={5} fill={heat(d / maxDwell)} />}
            <text x={w.x + w.w / 2} y={w.y + w.h * 0.74} fontSize={layout.fontSize} textAnchor="middle" fill="#e2e8f0" style={{ fontFamily: "'Atkinson Hyperlegible', Verdana, sans-serif" }}>
              {w.text}
            </text>
            {opts.showHeat && done && ws?.skipped && <line x1={w.x} x2={w.x + w.w} y1={w.y + w.h + 3} y2={w.y + w.h + 3} stroke="#64748b" strokeDasharray="3 4" strokeWidth={2} />}
          </g>
        )
      })}
      {raw.map((s, k) => <circle key={`r${k}`} cx={s.x} cy={s.y} r={2.2} fill="#f43f5e" opacity={0.25 + (0.6 * k) / raw.length} />)}
      {opts.showPath && saccades.map((s, k) => {
        const a = fixations[s.from], b = fixations[s.to]
        if (b.start > cursor) return null
        if (opts.onlyRegressions && s.kind !== 'regression' && s.kind !== 'line-regression') return null
        const ax = a.x, ay = fy(a), bx = b.x, by = fy(b)
        const len = Math.hypot(bx - ax, by - ay) || 1
        const ra = r(a.dur), rb = r(b.dur) + 2
        if (len < ra + rb + 2) return null
        const ux = (bx - ax) / len, uy = (by - ay) / len
        const back = s.kind === 'regression' || s.kind === 'line-regression'
        return (
          <line key={`s${k}`} x1={ax + ux * ra} y1={ay + uy * ra} x2={bx - ux * rb} y2={by - uy * rb}
            stroke={KIND_COLOR[s.kind]} strokeWidth={back ? 2.6 : 1.8} strokeDasharray={s.kind === 'return-sweep' ? '6 6' : undefined}
            opacity={s.kind === 'off-text' ? 0.4 : 0.9} markerEnd={`url(#arr-${s.kind})`} />
        )
      })}
      {visible.map((f, k) => {
        const into = saccades[k - 1]
        const kind = into?.kind ?? 'start'
        if (opts.onlyRegressions && kind !== 'regression' && kind !== 'line-regression') return null
        const col = KIND_COLOR[kind]
        const isCur = f === current && cursor < f.end + 400
        return (
          <g key={`f${f.i}`} opacity={f.word < 0 ? 0.45 : 1}>
            <circle cx={f.x} cy={fy(f)} r={r(f.dur)} fill={col} fillOpacity={0.28} stroke={col} strokeWidth={isCur ? 3 : 1.5} filter={isCur ? 'url(#glow)' : undefined} />
            {opts.showNumbers && <text x={f.x} y={fy(f) + 4} fontSize={11} fontWeight={700} textAnchor="middle" fill="#fff">{k + 1}</text>}
          </g>
        )
      })}
    </svg>
  )
}
