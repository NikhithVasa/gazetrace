import { useState } from 'react'
import { backend, backendConfigured } from '../lib/backend'

export function AuthModal({ onClose, onAuthed }: { onClose: () => void; onAuthed: () => void }) {
  const [mode, setMode] = useState<'in' | 'up'>('in')
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [name, setName] = useState('')
  const [err, setErr] = useState('')
  const [busy, setBusy] = useState(false)

  const submit = async (e: React.FormEvent) => {
    e.preventDefault()
    const b = backend()
    if (!b) return
    setBusy(true)
    setErr('')
    const res = mode === 'in'
      ? await b.auth.signIn.email({ email, password })
      : await b.auth.signUp.email({ email, password, name: name || email.split('@')[0] })
    setBusy(false)
    if (res.error) {
      const code = (res.error as any).code as string | undefined
      setErr(code === 'INVALID_EMAIL_OR_PASSWORD' ? 'That email and password don’t match.' : code === 'USER_ALREADY_EXISTS_USE_ANOTHER_EMAIL' ? 'An account with this email already exists — sign in instead.' : code === 'PASSWORD_TOO_SHORT' ? 'Use at least 8 characters.' : 'Something went wrong. Please try again.')
      return
    }
    onAuthed()
    onClose()
  }

  return (
    <div className="modal-bg" onClick={onClose}>
      <div className="card modal" onClick={(e) => e.stopPropagation()}>
        <h2>{mode === 'in' ? 'Sign in' : 'Create account'}</h2>
        {!backendConfigured ? (
          <>
            <p className="muted">Cloud sync is available on the deployed app (Amplify Gen 3 backend). In this local build your sessions are saved in this browser only — everything else works without an account.</p>
            <button className="btn" onClick={onClose}>OK</button>
          </>
        ) : (
          <form onSubmit={submit} className="grid" style={{ gap: 12 }}>
            <p className="muted small" style={{ margin: 0 }}>Save your sessions and track progress over time. Only gaze coordinates are stored — never video.</p>
            {mode === 'up' && <input type="text" placeholder="Name (optional)" value={name} onChange={(e) => setName(e.target.value)} autoComplete="name" />}
            <input type="email" placeholder="Email" value={email} onChange={(e) => setEmail(e.target.value)} required autoComplete="email" />
            <input type="password" placeholder="Password (8+ characters)" value={password} onChange={(e) => setPassword(e.target.value)} required minLength={8} autoComplete={mode === 'in' ? 'current-password' : 'new-password'} />
            {err && <div className="pill bad" style={{ borderRadius: 8, padding: '8px 12px' }}>{err}</div>}
            <button className="btn primary" disabled={busy}>{busy ? 'Please wait…' : mode === 'in' ? 'Sign in' : 'Create account'}</button>
            <button type="button" className="btn ghost small" onClick={() => setMode(mode === 'in' ? 'up' : 'in')}>{mode === 'in' ? 'New here? Create an account' : 'Have an account? Sign in'}</button>
          </form>
        )}
      </div>
    </div>
  )
}
