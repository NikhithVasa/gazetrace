import { createContext, useCallback, useContext, useEffect, useState } from 'react'
import { backend } from './backend'
import { currentUser } from './storage'

type User = { id: string; email: string; name?: string } | null
const Ctx = createContext<{ user: User; checking: boolean; refresh: () => void; signOut: () => void }>({ user: null, checking: false, refresh: () => {}, signOut: () => {} })

export function AuthProvider({ children }: { children: React.ReactNode }) {
  const [user, setUser] = useState<User>(null)
  const [checking, setChecking] = useState(true)
  const refresh = useCallback(() => {
    currentUser().then(setUser).catch(() => setUser(null)).finally(() => setChecking(false))
  }, [])
  useEffect(refresh, [refresh])
  const signOut = useCallback(async () => {
    await backend()?.auth.signOut()
    setUser(null)
  }, [])
  return <Ctx.Provider value={{ user, checking, refresh, signOut }}>{children}</Ctx.Provider>
}

export const useAuth = () => useContext(Ctx)
