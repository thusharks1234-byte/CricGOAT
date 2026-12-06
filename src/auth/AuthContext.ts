import { createContext, useContext } from 'react'
import type { Session } from '@supabase/supabase-js'

export type Profile = { id: string; display_name: string; avatar_url: string | null }
export type AuthContextValue = {
  session: Session | null
  profile: Profile | null
  loading: boolean
  profileError: string | null
  updateProfile: (displayName: string) => Promise<{ error: string | null }>
  signOut: () => Promise<void>
  refreshProfile: () => Promise<void>
}

export const AuthContext = createContext<AuthContextValue | null>(null)

export function useAuth() {
  const value = useContext(AuthContext)
  if (!value) throw new Error('useAuth must be used inside AuthProvider')
  return value
}
