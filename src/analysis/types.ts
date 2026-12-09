/** A single gaze estimate, in passage-local CSS pixels. */
export interface GazeSample {
  /** milliseconds since the start of the recording */
  t: number
  x: number
  y: number
  /** false during blinks / face lost */
  valid: boolean
}

export interface WordBox {
  i: number
  text: string
  line: number
  x: number
  y: number
  w: number
  h: number
}

export interface LineBox {
  i: number
  /** vertical centre */
  cy: number
  top: number
  bottom: number
  left: number
  right: number
  firstWord: number
  lastWord: number
}

export interface Fixation {
  i: number
  start: number
  end: number
  dur: number
  /** mean raw position */
  x: number
  y: number
  /** drift-corrected y used for line assignment */
  cy: number
  line: number
  /** index into words, -1 if the fixation is off-text */
  word: number
}

export type SaccadeKind =
  | 'progressive'
  | 'refixation'
  | 'regression'
  | 'line-regression'
  | 'return-sweep'
  | 'line-skip'
  | 'off-text'

export interface Saccade {
  from: number
  to: number
  kind: SaccadeKind
  /** words skipped by a progressive saccade */
  skipped: number
  dx: number
  dy: number
}

export interface WordStat {
  word: number
  dwell: number
  fixations: number
  firstPassDwell: number
  regressionsIn: number
  skipped: boolean
}

export interface LineStat {
  line: number
  fixations: number
  regressions: number
  dwell: number
  visits: number
}

export interface Metrics {
  wordCount: number
  readingTimeSec: number
  wpm: number
  fixationCount: number
  fixationsPer100: number
  avgFixationMs: number
  medianFixationMs: number
  regressionCount: number
  lineRegressionCount: number
  regressionsPer100: number
  /** percent of saccades that move backwards */
  regressionRate: number
  returnSweeps: number
  skippedWords: number
  skipRate: number
  /** fraction of fixations mapped to a word */
  onTextRatio: number
  /** average words advanced per progressive saccade */
  avgSpan: number
}

export interface Analysis {
  fixations: Fixation[]
  saccades: Saccade[]
  words: WordStat[]
  lines: LineStat[]
  metrics: Metrics
  drift: { offset: number; scale: number }
  /** estimated raw sample noise, px */
  noisePx?: number
}

export interface Layout {
  width: number
  height: number
  words: WordBox[]
  lines: LineBox[]
  fontSize: number
}
