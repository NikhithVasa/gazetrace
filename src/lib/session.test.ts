import { describe, expect, it } from 'vitest'
import raw from '../../ios/fixtures/ios-session.json?raw'
import { analyze } from '../analysis/analyze'
import { parseSessionJson } from './session'

// ios/fixtures/ios-session.json is written by the Swift test suite (GazeTraceKit FixtureTests)
// from the Swift port of the pipeline. It proves an iPhone export opens in the web app and that
// the two implementations agree.

describe('iOS session interop', () => {
  it('parses an iPhone TrueDepth export in the web schema', () => {
    const s = parseSessionJson(raw)
    expect(s.source).toBe('truedepth')
    expect(s.ios?.frameRate).toBe(60)
    expect(s.layout.words[0]).toHaveProperty('line')
    expect(s.samples.length).toBeGreaterThan(500)
  })
  it('the TypeScript and Swift analysis pipelines agree', () => {
    const swift = JSON.parse(raw).swiftMetrics
    const s = parseSessionJson(raw)
    const a = analyze(s.samples, s.layout)
    expect(a.fixations.length).toBe(swift.fixations)
    expect(a.metrics.returnSweeps).toBe(swift.returnSweeps)
    expect(a.metrics.regressionCount).toBe(swift.regressionCount)
    expect(a.metrics.wpm).toBeCloseTo(swift.wpm, 3)
  })
  it('rejects files that are not sessions', () => {
    expect(() => parseSessionJson('{"hello":1}')).toThrow()
  })
})
