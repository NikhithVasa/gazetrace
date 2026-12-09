import type { Analysis, Fixation, GazeSample, Layout, LineStat, Metrics, Saccade, SaccadeKind, WordStat } from './types'
import { detectFixationsAdaptive, type IdtOptions } from './fixations'
import { assignLines, snapWords, type LineMethod } from './snapping'

export function classifySaccades(fix: Fixation[], layout: Layout): Saccade[] {
  const out: Saccade[] = []
  const width = Math.max(1, ...layout.lines.map((l) => l.right - l.left))
  for (let k = 1; k < fix.length; k++) {
    const a = fix[k - 1], b = fix[k]
    const dx = b.x - a.x, dy = b.cy - a.cy
    let kind: SaccadeKind
    let skipped = 0
    if (a.word < 0 || b.word < 0) kind = 'off-text'
    else if (b.line === a.line) {
      if (b.word > a.word) { kind = 'progressive'; skipped = b.word - a.word - 1 }
      else if (b.word < a.word) kind = 'regression'
      else kind = dx < -layout.fontSize * 0.6 ? 'regression' : 'refixation'
    } else if (b.line === a.line + 1) {
      kind = dx < -0.25 * width ? 'return-sweep' : 'line-skip'
    } else if (b.line > a.line + 1) kind = 'line-skip'
    else kind = 'line-regression'
    out.push({ from: a.i, to: b.i, kind, skipped, dx, dy })
  }
  return out
}

export function analyze(samples: GazeSample[], layout: Layout, opts: { idt?: Partial<IdtOptions>; lineMethod?: LineMethod } = {}): Analysis {
  const { fixations, noise } = detectFixationsAdaptive(samples, opts.idt)
  const a = analyzeFixations(fixations, layout, opts.lineMethod)
  a.noisePx = noise
  return a
}

export function analyzeFixations(fixations: Fixation[], layout: Layout, lineMethod: LineMethod = 'stretch-chain'): Analysis {
  const { words, lines } = layout
  const drift = assignLines(fixations, lines, lineMethod)
  snapWords(fixations, words, lines, layout.fontSize)
  const saccades = classifySaccades(fixations, layout)

  const wstats: WordStat[] = words.map((w) => ({ word: w.i, dwell: 0, fixations: 0, firstPassDwell: 0, regressionsIn: 0, skipped: false }))
  const lstats: LineStat[] = lines.map((l) => ({ line: l.i, fixations: 0, regressions: 0, dwell: 0, visits: 0 }))
  let furthest = -1
  for (const f of fixations) {
    if (f.word >= 0) {
      const ws = wstats[f.word]
      ws.dwell += f.dur
      ws.fixations++
      if (f.word >= furthest) ws.firstPassDwell += f.dur
      furthest = Math.max(furthest, f.word)
    }
    if (f.line >= 0 && lstats[f.line]) { lstats[f.line].fixations++; lstats[f.line].dwell += f.dur }
  }
  for (const s of saccades) {
    const b = fixations[s.to]
    if (s.kind === 'regression' || s.kind === 'line-regression') {
      if (b.word >= 0) wstats[b.word].regressionsIn++
      if (lstats[fixations[s.from].line]) lstats[fixations[s.from].line].regressions++
    }
  }
  let prevLine = -2
  for (const f of fixations) {
    if (f.line !== prevLine && lstats[f.line]) lstats[f.line].visits++
    prevLine = f.line
  }
  // a word is skipped if, on a line the reader visited, it never received a fixation
  const maxLine = Math.max(-1, ...fixations.filter((f) => f.word >= 0).map((f) => f.line))
  for (const ws of wstats) {
    const w = words[ws.word]
    if (w.line <= maxLine && lstats[w.line]?.fixations > 0 && ws.fixations === 0) ws.skipped = true
  }

  const onText = fixations.filter((f) => f.word >= 0)
  const durs = onText.map((f) => f.dur).sort((a, b) => a - b)
  const first = onText[0], last = onText[onText.length - 1]
  const readingTimeSec = first && last ? (last.end - first.start) / 1000 : 0
  const wordsCovered = maxLine >= 0 ? lines[maxLine].lastWord + 1 : 0
  const count = (k: SaccadeKind) => saccades.filter((s) => s.kind === k).length
  const regressionCount = count('regression')
  const lineRegressionCount = count('line-regression')
  const textSacc = saccades.filter((s) => s.kind !== 'off-text')
  const progressive = saccades.filter((s) => s.kind === 'progressive')
  const skippedWords = wstats.filter((w) => w.skipped).length
  const wc = Math.max(1, wordsCovered)
  const metrics: Metrics = {
    wordCount: words.length,
    readingTimeSec,
    wpm: readingTimeSec > 0 ? (wordsCovered / readingTimeSec) * 60 : 0,
    fixationCount: onText.length,
    fixationsPer100: (onText.length / wc) * 100,
    avgFixationMs: durs.length ? durs.reduce((a, b) => a + b, 0) / durs.length : 0,
    medianFixationMs: durs.length ? durs[Math.floor(durs.length / 2)] : 0,
    regressionCount,
    lineRegressionCount,
    regressionsPer100: ((regressionCount + lineRegressionCount) / wc) * 100,
    regressionRate: textSacc.length ? ((regressionCount + lineRegressionCount) / textSacc.length) * 100 : 0,
    returnSweeps: count('return-sweep'),
    skippedWords,
    skipRate: (skippedWords / wc) * 100,
    onTextRatio: fixations.length ? onText.length / fixations.length : 0,
    avgSpan: progressive.length ? progressive.reduce((a, s) => a + s.skipped + 1, 0) / progressive.length : 0,
  }
  return { fixations, saccades, words: wstats, lines: lstats, metrics, drift }
}
