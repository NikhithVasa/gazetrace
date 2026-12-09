import type { Analysis, Layout } from '../analysis/types'
import { KIND_COLOR } from './colors'

/**
 * Clinical-style eye-movement recording (as in Visagraph/ReadAlyzer printouts):
 * horizontal eye position over time — reading a line climbs like a staircase, a return
 * sweep drops back — plus a line-number track that makes look-backs obvious.
 */
export function EyeTrace({ layout, analysis, cursor }: { layout: Layout; analysis: Analysis; cursor: number }) {
  const fx = analysis.fixations.filter((f) => f.word >= 0)
  if (!fx.length) return <div className="muted small">No on-text fixations to plot.</div>
  const t0 = fx[0].start, t1 = fx[fx.length - 1].end
  const W = 1000, H1 = 190, H2 = 120, G = 34, L = 46
  const tx = (t: number) => L + ((t - t0) / Math.max(1, t1 - t0)) * (W - L - 10)
  const pos = (f: (typeof fx)[number]) => {
    const ln = layout.lines[f.line]
    return Math.max(0, Math.min(1, (f.x - ln.left) / Math.max(1, ln.right - ln.left)))
  }
  const y1 = (p: number) => 12 + (1 - p) * (H1 - 24)
  const nL = layout.lines.length
  const y2 = (line: number) => H1 + G + 10 + (line / Math.max(1, nL - 1)) * (H2 - 20)
  const kindOf = new Map(analysis.saccades.map((s) => [s.to, s.kind]))
  const segs1: React.ReactNode[] = [], segs2: React.ReactNode[] = []
  fx.forEach((f, k) => {
    const visible = f.start <= cursor
    if (!visible) return
    const end = Math.min(f.end, cursor)
    const kind = kindOf.get(f.i) ?? 'progressive'
    const col = kind === 'regression' || kind === 'line-regression' ? KIND_COLOR[kind] : '#2dd4bf'
    segs1.push(<line key={`h${k}`} x1={tx(f.start)} x2={tx(end)} y1={y1(pos(f))} y2={y1(pos(f))} stroke={col} strokeWidth={3} strokeLinecap="round" />)
    segs2.push(<line key={`l${k}`} x1={tx(f.start)} x2={tx(end)} y1={y2(f.line)} y2={y2(f.line)} stroke={col} strokeWidth={3} strokeLinecap="round" />)
    const prev = fx[k - 1]
    if (prev) {
      const c = KIND_COLOR[kind]
      segs1.push(<line key={`v${k}`} x1={tx(prev.end)} x2={tx(f.start)} y1={y1(pos(prev))} y2={y1(pos(f))} stroke={c} strokeWidth={1.2} opacity={0.8} strokeDasharray={kind === 'return-sweep' ? '3 3' : undefined} />)
      if (prev.line !== f.line) segs2.push(<line key={`w${k}`} x1={tx(prev.end)} x2={tx(f.start)} y1={y2(prev.line)} y2={y2(f.line)} stroke={c} strokeWidth={1.2} />)
    }
  })
  const secs = Math.ceil((t1 - t0) / 1000)
  const ticks = Array.from({ length: secs + 1 }, (_, s) => s).filter((s) => s % Math.max(1, Math.round(secs / 12)) === 0)
  return (
    <svg viewBox={`0 0 ${W} ${H1 + G + H2 + 24}`} role="img" aria-label="Eye-movement recording">
      <rect width={W} height={H1 + G + H2 + 24} fill="#0a0f1b" />
      <text x={8} y={16} fontSize={11} fill="#94a3b8">line end</text>
      <text x={8} y={H1 - 6} fontSize={11} fill="#94a3b8">start</text>
      <line x1={L} x2={W - 10} y1={H1} y2={H1} stroke="#22304d" />
      <text x={L} y={H1 + 22} fontSize={12} fill="#cbd5e1" fontWeight={600}>Line being read (look-backs jump up)</text>
      {layout.lines.map((l) => <text key={l.i} x={20} y={y2(l.i) + 4} fontSize={10} fill="#64748b">L{l.i + 1}</text>)}
      {layout.lines.map((l) => <line key={`g${l.i}`} x1={L} x2={W - 10} y1={y2(l.i)} y2={y2(l.i)} stroke="#16213a" />)}
      {ticks.map((s) => (
        <g key={s}>
          <line x1={tx(t0 + s * 1000)} x2={tx(t0 + s * 1000)} y1={H1 + G + H2} y2={H1 + G + H2 + 5} stroke="#475569" />
          <text x={tx(t0 + s * 1000)} y={H1 + G + H2 + 18} fontSize={10} fill="#64748b" textAnchor="middle">{s}s</text>
        </g>
      ))}
      {segs1}
      {segs2}
      {cursor < t1 && <line x1={tx(Math.max(t0, cursor))} x2={tx(Math.max(t0, cursor))} y1={0} y2={H1 + G + H2} stroke="#f8fafc" opacity={0.4} />}
    </svg>
  )
}
