import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { analyze } from '../analysis/analyze'
import { deleteCloud, deleteLocal, listCloud, listLocal, type CloudRow } from '../lib/storage'
import { useAuth } from '../lib/auth'
import { backendConfigured } from '../lib/backend'

export function History() {
  const { user } = useAuth()
  const [local, setLocal] = useState(listLocal())
  const [cloud, setCloud] = useState<CloudRow[]>([])
  useEffect(() => { if (user) listCloud().then(setCloud) }, [user])

  return (
    <div className="grid" style={{ gap: 22 }}>
      <div>
        <h1>History</h1>
        <p className="muted">Compare sessions over time — useful for tracking reading practice or vision-therapy exercises.</p>
      </div>
      {user && (
        <div className="card">
          <h3>Your account ({cloud.length})</h3>
          {cloud.length === 0 ? <p className="muted small">No cloud sessions yet. Finish a test while signed in and it syncs automatically.</p> : (
            <table>
              <thead><tr><th>Date</th><th>Passage</th><th>WPM</th><th>Fix/100w</th><th>Regressions</th><th>Source</th><th /></tr></thead>
              <tbody>
                {cloud.map((r) => (
                  <tr key={r.id}>
                    <td>{new Date(r.created_at).toLocaleString()}</td>
                    <td><Link to={`/results/c${r.id}`}>{r.passage_title}</Link></td>
                    <td>{Math.round(r.wpm)}</td><td>{Math.round(r.fixations_per_100)}</td><td>{Math.round(r.regression_rate)}%</td><td>{r.source}</td>
                    <td><button className="btn small ghost" onClick={async () => { await deleteCloud(r.id); setCloud(cloud.filter((x) => x.id !== r.id)) }}>Delete</button></td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </div>
      )}
      <div className="card">
        <h3>This browser ({local.length})</h3>
        {!user && <p className="muted small">{backendConfigured ? 'Sign in to keep sessions across devices.' : 'Guest mode: sessions are stored locally in this browser.'}</p>}
        {local.length === 0 ? <p className="muted small">No sessions yet. <Link to="/test">Take the test</Link> or open the <Link to="/demo">demo report</Link>.</p> : (
          <table>
            <thead><tr><th>Date</th><th>Passage</th><th>WPM</th><th>Fix/100w</th><th>Regressions</th><th>Source</th><th /></tr></thead>
            <tbody>
              {local.map((s) => {
                const m = analyze(s.samples, s.layout).metrics
                return (
                  <tr key={s.id}>
                    <td>{new Date(s.createdAt).toLocaleString()}</td>
                    <td><Link to={`/results/${s.id}`}>{s.passage.title}</Link></td>
                    <td>{Math.round(m.wpm)}</td><td>{Math.round(m.fixationsPer100)}</td><td>{Math.round(m.regressionRate)}%</td><td>{s.source}</td>
                    <td><button className="btn small ghost" onClick={() => { deleteLocal(s.id); setLocal(listLocal()) }}>Delete</button></td>
                  </tr>
                )
              })}
            </tbody>
          </table>
        )}
      </div>
    </div>
  )
}
