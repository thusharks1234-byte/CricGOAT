import { useEffect, useState, type ReactNode } from 'react'
import type { Session } from '@supabase/supabase-js'
import { getSupabaseClient, isSupabaseConfigured } from '../lib/supabase'
import { AuthContext, type AuthContextValue, type Profile } from './AuthContext'

export function AuthProvider({ children }: { children: ReactNode }) {
  const [session, setSession] = useState<Session | null>(null)
  const [profile, setProfile] = useState<Profile | null>(null)
  const [loading, setLoading] = useState(isSupabaseConfigured)
  const [profileError, setProfileError] = useState<string | null>(null)

  useEffect(() => {
    let active = true
    let unsubscribe = () => {}

    async function loadProfile(client: NonNullable<Awaited<ReturnType<typeof getSupabaseClient>>>, nextSession: Session | null) {
      setSession(nextSession)
      setProfileError(null)
      if (!nextSession) {
        setProfile(null)
        setLoading(false)
        return
      }
      const { data, error } = await client
        .from('profiles')
        .select('id, display_name, avatar_url')
        .eq('id', nextSession.user.id)
        .maybeSingle()
      if (!active) return
      setProfile(data)
      setProfileError(error ? 'Your account loaded, but your display profile could not be read.' : null)
      setLoading(false)
    }

    void (async () => {
      let client: Awaited<ReturnType<typeof getSupabaseClient>>
      try {
        client = await getSupabaseClient()
      } catch {
        if (active) {
          setProfileError('We could not connect to CricGOAT right now. Refresh and try again.')
          setLoading(false)
        }
        return
      }
      if (!active) return
      if (!client) { setLoading(false); return }
      const { data: { subscription } } = client.auth.onAuthStateChange((_event, nextSession) => {
        queueMicrotask(() => { if (active) void loadProfile(client, nextSession) })
      })
      unsubscribe = () => subscription.unsubscribe()
      const { data, error } = await client.auth.getSession()
      if (error) {
        if (active) {
          setSession(null)
          setProfile(null)
          setProfileError('We could not restore your sign-in. Please sign in again.')
          setLoading(false)
        }
        return
      }
      if (active) await loadProfile(client, data.session)
    })()

    return () => {
      active = false
      unsubscribe()
    }
  }, [])

  async function refreshProfile() {
    const client = await getSupabaseClient()
    if (!client || !session) return
    const { data, error } = await client
      .from('profiles')
      .select('id, display_name, avatar_url')
      .eq('id', session.user.id)
      .maybeSingle()
    setProfile(data)
    setProfileError(error ? 'Your account loaded, but your display profile could not be read.' : null)
  }

  async function updateProfile(displayName: string) {
    const client = await getSupabaseClient()
    if (!client || !session) return { error: 'Sign in to update your profile.' }
    const normalizedName = displayName.trim().replace(/\s+/g, ' ')
    if (normalizedName.length < 2 || normalizedName.length > 30 || normalizedName.split('').some((character) => {
      const code = character.charCodeAt(0)
      return code < 32 || code === 127
    })) {
      return { error: 'Use a display name between 2 and 30 characters.' }
    }
    const { data, error } = await client
      .from('profiles')
      .update({ display_name: normalizedName })
      .eq('id', session.user.id)
      .select('id, display_name, avatar_url')
      .single()
    if (error) return { error: 'Your display name could not be saved. Please try again.' }
    setProfile(data)
    setProfileError(null)
    return { error: null }
  }

  async function signOut() {
    const client = await getSupabaseClient()
    if (!client) return
    const { error } = await client.auth.signOut()
    if (error) setProfileError('Sign out failed. Please try again.')
  }

  const value: AuthContextValue = { session, profile, loading, profileError, updateProfile, signOut, refreshProfile }
  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>
}
