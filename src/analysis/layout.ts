import type { LineBox, WordBox, Layout } from './types'

/** Group words into lines by vertical position (words on one visual line share a top). */
export function buildLines(words: WordBox[]): LineBox[] {
  const lines: LineBox[] = []
  for (const w of words) {
    const cy = w.y + w.h / 2
    let line = lines.find((l) => Math.abs(l.cy - cy) < w.h * 0.5)
    if (!line) {
      line = { i: lines.length, cy, top: w.y, bottom: w.y + w.h, left: w.x, right: w.x + w.w, firstWord: w.i, lastWord: w.i }
      lines.push(line)
    }
    line.top = Math.min(line.top, w.y)
    line.bottom = Math.max(line.bottom, w.y + w.h)
    line.left = Math.min(line.left, w.x)
    line.right = Math.max(line.right, w.x + w.w)
    line.firstWord = Math.min(line.firstWord, w.i)
    line.lastWord = Math.max(line.lastWord, w.i)
    w.line = line.i
  }
  lines.sort((a, b) => a.cy - b.cy)
  lines.forEach((l, idx) => {
    for (let k = l.firstWord; k <= l.lastWord; k++) words[k].line = idx
    l.i = idx
  })
  return lines
}

/** Procedural layout for tests and server-free demos: monospace-ish word widths. */
export function syntheticLayout(text: string, opts: { width?: number; fontSize?: number; lineHeight?: number; left?: number; top?: number } = {}): Layout {
  const width = opts.width ?? 1000
  const fontSize = opts.fontSize ?? 26
  const lineHeight = opts.lineHeight ?? fontSize * 2.4
  const left = opts.left ?? 40
  const top = opts.top ?? 40
  const charW = fontSize * 0.55
  const space = charW
  const words: WordBox[] = []
  let x = left
  let row = 0
  text.split(/\s+/).filter(Boolean).forEach((t, i) => {
    const w = t.length * charW
    if (x + w > width - left && x > left) {
      row++
      x = left
    }
    words.push({ i, text: t, line: row, x, y: top + row * lineHeight + (lineHeight - fontSize * 1.3) / 2, w, h: fontSize * 1.3 })
    x += w + space
  })
  const lines = buildLines(words)
  return { width, height: top * 2 + (row + 1) * lineHeight, words, lines, fontSize }
}

export function lineSpacing(lines: LineBox[]): number {
  if (lines.length < 2) return (lines[0]?.bottom ?? 40) - (lines[0]?.top ?? 0)
  return (lines[lines.length - 1].cy - lines[0].cy) / (lines.length - 1)
}
