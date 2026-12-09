import { analyze } from '../analysis/analyze'
import { backend } from './backend'
import { compact, type Session } from './session'

const KEY = 'gazetrace.sessions.v1'
const MAX_LOCAL = 12

export function listLocal(): Session[] {
  try { return JSON.parse(localStorage.getItem(KEY) || '[]') } catch { return [] }
}

export function getLocal(id: string): Session | undefined {
  return listLocal().find((s) => s.id === id)
}

export function saveLocal(s: Session) {
  const all = [compact(s), ...listLocal().filter((x) => x.id !== s.id)].slice(0, MAX_LOCAL)
  try { localStorage.setItem(KEY, JSON.stringify(all)) } catch {
    localStorage.setItem(KEY, JSON.stringify(all.slice(0, 3)))
  }
}

export function deleteLocal(id: string) {
  localStorage.setItem(KEY, JSON.stringify(listLocal().filter((x) => x.id !== id)))
}

export async function currentUser(): Promise<{ id: string; email: string; name?: string } | null> {
  const b = backend()
  if (!b) return null
  const { data } = await b.auth.getSession()
  const u = data?.session?.user ?? (data as any)?.user
  return u ? { id: u.id, email: u.email, name: u.name } : null
}

/** Save to Postgres through the Amplify Data API (RLS limits every row to its owner). */
export async function saveCloud(s: Session): Promise<{ ok: boolean; error?: string }> {
  const b = backend()
  if (!b) return { ok: false, error: 'Cloud sync is not configured.' }
  const m = analyze(s.samples, s.layout).metrics
  const c = compact(s)
  const { data, error } = await b
    .from('reading_sessions')
    .insert({
      passage_id: s.passage.id,
      passage_title: s.passage.title,
      word_count: m.wordCount,
      wpm: Math.round(m.wpm * 10) / 10,
      fixations_per_100: Math.round(m.fixationsPer100 * 10) / 10,
      regression_rate: Math.round(m.regressionRate * 10) / 10,
      avg_fixation_ms: Math.round(m.avgFixationMs * 10) / 10,
      accuracy_deg: s.calibration ? Math.round(s.calibration.accuracyDeg * 100) / 100 : null,
      source: s.source,
      payload: c,
    })
    .select('id')
  if (error) return { ok: false, error: error.message }
  return { ok: true, error: data ? undefined : undefined }
}

export interface CloudRow {
  id: number
  passage_title: string
  wpm: number
  regression_rate: number
  fixations_per_100: number
  created_at: string
  source: string
}

export async function listCloud(): Promise<CloudRow[]> {
  const b = backend()
  if (!b) return []
  const { data, error } = await b
    .from('reading_sessions')
    .select('id, passage_title, wpm, regression_rate, fixations_per_100, created_at, source')
    .order('created_at', { ascending: false })
    .limit(50)
  if (error || !data) return []
  return data as CloudRow[]
}

export async function getCloud(id: number): Promise<Session | null> {
  const b = backend()
  if (!b) return null
  const { data, error } = await b.from('reading_sessions').select('id, payload').eq('id', id).maybeSingle()
  if (error || !data) return null
  return { ...(data as any).payload, cloudId: (data as any).id }
}

export async function deleteCloud(id: number) {
  const b = backend()
  if (!b) return
  await b.from('reading_sessions').delete().eq('id', id)
}
