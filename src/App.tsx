import { useState } from 'react'
import { BrowserRouter, NavLink, Route, Routes, Link } from 'react-router-dom'
import { AuthProvider, useAuth } from './lib/auth'
import { AuthModal } from './components/AuthModal'
import { Home } from './pages/Home'
import { TestFlow } from './pages/TestFlow'
import { Results } from './pages/Results'
import { Demo } from './pages/Demo'
import { History } from './pages/History'

function Nav() {
  const { user, checking, refresh, signOut } = useAuth()
  const [open, setOpen] = useState(false)
  return (
    <nav className="nav">
      <Link to="/" className="brand"><img src="/favicon.svg" alt="" />GazeTrace</Link>
      <NavLink to="/test" className="link">Take the test</NavLink>
      <NavLink to="/demo" className="link">Demo report</NavLink>
      <NavLink to="/history" className="link">History</NavLink>
      <div className="spacer" />
      {checking ? null : user ? (
        <div className="row"><span className="small muted">{user.email}</span><button className="btn small ghost" onClick={signOut}>Sign out</button></div>
      ) : (
        <button className="btn small" onClick={() => setOpen(true)}>Sign in</button>
      )}
      {open && <AuthModal onClose={() => setOpen(false)} onAuthed={refresh} />}
    </nav>
  )
}

export default function App() {
  return (
    <AuthProvider>
      <BrowserRouter>
        <div className="shell">
          <Nav />
          <main>
            <Routes>
              <Route path="/" element={<Home />} />
              <Route path="/test" element={<TestFlow />} />
              <Route path="/demo" element={<Demo />} />
              <Route path="/results/:id" element={<Results />} />
              <Route path="/history" element={<History />} />
              <Route path="*" element={<Home />} />
            </Routes>
          </main>
          <footer>
            GazeTrace is an educational reading-screening aid, not a medical device, and does not diagnose any condition. Webcam tracking is less accurate than clinical infrared eye trackers. Video is processed on your device and never uploaded. Built for the AWS Amplify “Amplify Your Ideas” competition · MIT licensed.
          </footer>
        </div>
      </BrowserRouter>
    </AuthProvider>
  )
}
