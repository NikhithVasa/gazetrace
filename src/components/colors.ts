import type { SaccadeKind } from '../analysis/types'

export const KIND_COLOR: Record<SaccadeKind | 'start', string> = {
  start: '#2dd4bf',
  progressive: '#2dd4bf',
  refixation: '#5eead4',
  regression: '#f43f5e',
  'line-regression': '#f59e0b',
  'return-sweep': '#94a3b8',
  'line-skip': '#a78bfa',
  'off-text': '#475569',
}

export const KIND_LABEL: Record<SaccadeKind, string> = {
  progressive: 'Forward saccade',
  refixation: 'Refixation',
  regression: 'Regression (within line)',
  'line-regression': 'Look-back to earlier line',
  'return-sweep': 'Return sweep',
  'line-skip': 'Line skip',
  'off-text': 'Off text',
}

/** dwell heat: transparent -> amber -> red */
export function heat(v: number): string {
  if (v <= 0) return 'transparent'
  const a = Math.min(1, v)
  const r = 245, g = Math.round(180 - 120 * a), b = Math.round(60 - 30 * a)
  return `rgba(${r},${g},${b},${0.12 + 0.55 * a})`
}
