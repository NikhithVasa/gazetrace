import { buildLines } from '../analysis/layout'
import type { Layout, WordBox } from '../analysis/types'

/** Read word boxes of a rendered passage, relative to its container. */
export function measureContainer(container: HTMLElement, fontSize: number): Layout {
  const base = container.getBoundingClientRect()
  const spans = Array.from(container.querySelectorAll<HTMLElement>('[data-w]'))
  const words: WordBox[] = spans.map((el, i) => {
    const r = el.getBoundingClientRect()
    return { i, text: el.textContent || '', line: 0, x: r.left - base.left, y: r.top - base.top, w: r.width, h: r.height }
  })
  const lines = buildLines(words)
  return { width: base.width, height: base.height, words, lines, fontSize }
}

/** Lay a passage out off-screen with the reading-test typography (used for the demo replay). */
export function measureText(text: string, width: number, fontSize = 28): Layout {
  const box = document.createElement('div')
  box.className = 'passage'
  box.style.cssText = `position:absolute;left:-10000px;top:0;width:${width}px;font-size:${fontSize}px;`
  box.innerHTML = text.split(/\s+/).filter(Boolean).map((w) => `<span data-w>${w.replace(/</g, '&lt;')}</span>`).join(' ')
  document.body.appendChild(box)
  const layout = measureContainer(box, fontSize)
  box.remove()
  return layout
}
