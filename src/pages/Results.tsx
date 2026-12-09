import { useEffect, useState } from 'react'
import { Link, useLocation, useParams } from 'react-router-dom'
import { Report } from '../components/Report'
import { getCloud, getLocal, saveCloud } from '../lib/storage'
import type { Session } from '../lib/session'
import { useAuth } from '../lib/auth'

export function Results() {
  const { id = '' } = useParams()
  const loc = useLocation()
  const { user } = useAuth()
  const [session, setSession] = useState<Session | null | undefined>((loc.state as any)?.session)
  const [cloud, setCloud] = useState<'idle' | 'saving' | 'saved' | 'error'>('idle')
  const [cloudErr, setCloudErr] = useState('')

  useEffect(() => {
    if (session) return
    if (id.startsWith('c')) getCloud(Number(id.slice(1))).then((s) => setSession(s))
    else setSession(getLocal(id) ?? null)
  }, [id, session])

  useEffect(() => {
    // auto-sync fresh sessions for signed-in users
    if (session && user && !session.cloudId && (loc.state as any)?.fresh && cloud === 'idle') {
      setCloud('saving')
      saveCloud(session).then((r) => { setCloud(r.ok ? 'saved' : 'error'); setCloudErr(r.error ?? '') })
    }
  }, [session, user, loc.state, cloud])

  if (session === undefined) return <p className="muted">Loading…</p>
  if (session === null) return <div className="card"><h2>Session not found</h2><p className="muted">It may have been recorded in another browser. <Link to="/history">See history</Link></p></div>

  const actions = (
    <>
      {session.cloudId ? <span className="pill ok">Saved to your account</span>
        : user ? (
          cloud === 'saved' ? <span className="pill ok">Saved to your account</span>
          : <button className="btn small" disabled={cloud === 'saving'} onClick={async () => { setCloud('saving'); const r = await saveCloud(session); setCloud(r.ok ? 'saved' : 'error'); setCloudErr(r.error ?? '') }}>{cloud === 'saving' ? 'Saving…' : 'Save to account'}</button>
        ) : <span className="pill">Saved in this browser · sign in to sync</span>}
      {cloud === 'error' && <span className="pill bad" title={cloudErr}>Cloud save failed</span>}
      <Link className="btn small primary" to="/test">New test</Link>
    </>
  )
  return <Report session={session} actions={actions} />
}
