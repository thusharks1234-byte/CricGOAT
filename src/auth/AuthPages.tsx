import { useState, type FormEvent } from 'react'
import { Link, useLocation, useNavigate } from 'react-router-dom'
import { useAuth } from './AuthContext'
import { getSupabaseClient, isSupabaseConfigured } from '../lib/supabase'
import { getAppUrl } from '../lib/appUrl'

export function AuthPage() {
  const navigate = useNavigate()
  const location = useLocation()
  const { session, loading, signOut } = useAuth()
  const requestedReturn = new URLSearchParams(location.search).get('returnTo')
  let redirectPath = '/dashboard'
  try {
    const returnToUrl = new URL(requestedReturn || '/dashboard', window.location.origin)
    if (returnToUrl.origin === window.location.origin) {
      redirectPath = `${returnToUrl.pathname}${returnToUrl.search}${returnToUrl.hash}`
    }
  } catch {
    // Malformed return destinations fall back to the private dashboard.
  }
  const [email, setEmail] = useState('')
  const [working, setWorking] = useState(false)
  const [sent, setSent] = useState(false)
  const [error, setError] = useState<string | null>(null)

  async function requestEmailLink(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    if (!isSupabaseConfigured) return
    setWorking(true)
    setError(null)
    try {
      const client = await getSupabaseClient()
      if (!client) throw new Error('Supabase is not configured')
      const { error: authError } = await client.auth.signInWithOtp({
        email: email.trim(),
      options: { emailRedirectTo: getAppUrl(redirectPath) },
      })
      if (authError) throw authError
      setSent(true)
    } catch {
      setError('We couldn’t send a sign-in link. Check the address and try again.')
    } finally {
      setWorking(false)
    }
  }

  async function signInWithGoogle() {
    if (!isSupabaseConfigured) return
    setWorking(true)
    setError(null)
    try {
      const client = await getSupabaseClient()
      if (!client) throw new Error('Supabase is not configured')
      const { error: authError } = await client.auth.signInWithOAuth({
        provider: 'google',
        options: { redirectTo: getAppUrl(redirectPath) },
      })
      if (authError) throw authError
    } catch {
      setWorking(false)
      setError('Google sign-in is unavailable right now. You can use email instead.')
    }
  }

  if (loading) return <section className="subpage page-width"><p className="loading-copy">Restoring your sign-in…</p></section>

  if (session?.user.is_anonymous) {
    return <section className="subpage page-width auth-page"><div className="auth-panel">
      <div className="eyebrow"><span className="eyebrow-dot" /> GUEST PLAYER</div>
      <h1>Playing as a<br /><span>guest.</span></h1>
      <p className="auth-intro">You don’t need an account to join a room. Sign out of this guest seat to host an auction with Google or email.</p>
      <button className="button button-lime button-large" type="button" onClick={() => void signOut()}>Continue to host sign-in <span>→</span></button>
    </div></section>
  }

  if (session) {
    return <section className="subpage page-width"><div className="auth-panel"><div className="eyebrow"><span className="eyebrow-dot" /> YOU’RE SIGNED IN</div><h1>Welcome back<span>.</span></h1><p>Head to your clubhouse to pick up where your crew left off.</p><button className="button button-lime button-large" type="button" onClick={() => navigate(redirectPath)}>Continue <span>→</span></button></div></section>
  }

  return <section className="subpage page-width auth-page"><div className="auth-panel">
    <div className="eyebrow"><span className="eyebrow-dot" /> YOUR CREW IS WAITING</div>
    <h1>Take your<br /><span>place.</span></h1>
    <p className="auth-intro">Sign in to host a private auction. Your friends can join with a room code and display name, without signing in.</p>
    {!isSupabaseConfigured && <div className="auth-message error" role="alert">Supabase is not configured. Add the project URL and publishable key to your local environment.</div>}
    {sent ? <div className="auth-message success" role="status"><strong>Check your inbox.</strong><span>We sent a secure sign-in link to <b>{email.trim()}</b>. Open it on this device to continue.</span><button type="button" className="text-button" onClick={() => setSent(false)}>Use a different email</button></div> : <>
      <button className="google-button" type="button" onClick={() => void signInWithGoogle()} disabled={!isSupabaseConfigured || working}><GoogleMark /> Continue with Google</button>
      <div className="auth-divider"><span>OR CONTINUE WITH EMAIL</span></div>
      <form className="auth-form" onSubmit={(event) => void requestEmailLink(event)}>
        <label htmlFor="signin-email">EMAIL ADDRESS</label>
        <input id="signin-email" type="email" autoComplete="email" required maxLength={254} placeholder="you@example.com" value={email} onChange={(event) => setEmail(event.target.value)} />
        <button className="button button-lime button-large" type="submit" disabled={!isSupabaseConfigured || working}>{working ? 'Sending link…' : 'Email me a sign-in link'} <span aria-hidden="true">→</span></button>
      </form>
    </>}
    {error && <div className="auth-message error" role="alert">{error}</div>}
    <div className="auth-privacy"><span>◈</span><p>We only use your email to sign you in. Room members see your display name, never your email address.</p></div>
    <p className="auth-terms">By continuing, you agree to our <Link to="/terms">Terms</Link> and <Link to="/privacy">Privacy Policy</Link>.</p>
  </div><aside className="auth-art"><div className="auth-art-label">THE AUCTION ROOM<br /><strong>IS OPEN.</strong></div><div className="auth-art-circle"><div className="auth-art-inner"><span>XI</span><small>YOUR NEXT<br />GREAT SQUAD</small></div></div><span className="auth-art-foot">CRICGOAT / PRIVATE MULTIPLAYER</span></aside></section>
}

export function DashboardPage() {
  const { profile, profileError, signOut } = useAuth()
  return <section className="dashboard-page page-width"><div className="dashboard-heading"><div><div className="eyebrow"><span className="eyebrow-dot" /> YOUR CLUBHOUSE</div><h1>Good to have<br />you here<span>.</span></h1><p>Welcome, {profile?.display_name ?? 'Manager'}. Bring your crew together for auction night.</p></div><button className="button button-outline" type="button" onClick={() => void signOut()}>Sign out</button></div>
    {profileError && <div className="auth-message error" role="alert">{profileError}</div>}
    <div className="dashboard-actions"><Link className="dashboard-action primary-action" to="/create"><span className="dashboard-action-icon">✳</span><span className="eyebrow">HOST A ROOM</span><strong>Create an auction</strong><small>Choose Mega or Mini and set up your private room.</small><span className="dashboard-arrow">↗</span></Link><Link className="dashboard-action" to="/join"><span className="dashboard-action-icon">↗</span><span className="eyebrow">JOIN YOUR CREW</span><strong>Enter a room code</strong><small>Join an auction using the invitation from your host.</small><span className="dashboard-arrow">↗</span></Link></div>
    <div className="rooms-empty"><span className="empty-mark">◌</span><div><h2>Your rooms will show up here.</h2><p>When you create or join a private auction, it’ll be ready and waiting in your clubhouse.</p></div></div>
  </section>
}

export function ProfilePage() {
  const { session, profile, profileError, updateProfile, signOut } = useAuth()
  const [name, setName] = useState(profile?.display_name ?? '')
  const [working, setWorking] = useState(false)
  const [message, setMessage] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)

  async function saveProfile(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    setWorking(true)
    setMessage(null)
    setError(null)
    const result = await updateProfile(name)
    setWorking(false)
    if (result.error) setError(result.error)
    else setMessage('Your display name is saved.')
  }

  if (!session) return <section className="subpage page-width"><div className="auth-panel"><div className="eyebrow"><span className="eyebrow-dot" /> ACCOUNT</div><h1>Your profile<span>.</span></h1><p>Sign in to manage your display name.</p><Link className="button button-lime button-large" to="/auth">Sign in <span>→</span></Link></div></section>

  return <section className="subpage page-width"><div className="profile-panel"><div className="eyebrow"><span className="eyebrow-dot" /> YOUR ACCOUNT</div><h1>Player card<span>.</span></h1><p className="profile-email">{session.user.email}</p><form className="auth-form" onSubmit={(event) => void saveProfile(event)}><label htmlFor="display-name">DISPLAY NAME</label><input id="display-name" value={name} onChange={(event) => setName(event.target.value)} minLength={2} maxLength={30} autoComplete="nickname" required /><small className="field-hint">This is how your crew will see you in the auction room.</small><button className="button button-lime button-large" type="submit" disabled={working}>{working ? 'Saving…' : 'Save display name'} <span>→</span></button></form>{message && <p className="auth-message success" role="status">{message}</p>}{(error || profileError) && <p className="auth-message error" role="alert">{error ?? profileError}</p>}<button type="button" className="text-button signout-button" onClick={() => void signOut()}>Sign out</button></div></section>
}

function GoogleMark() {
  return <svg aria-hidden="true" className="google-mark" viewBox="0 0 20 20"><path fill="#4285F4" d="M19.6 10.23c0-.68-.06-1.35-.18-2H10v3.8h5.38a4.6 4.6 0 0 1-2 3.02v2.47h3.24c1.9-1.75 2.98-4.32 2.98-7.29Z"/><path fill="#34A853" d="M10 20c2.7 0 4.96-.9 6.62-2.48l-3.24-2.47c-.9.6-2.04.96-3.38.96-2.6 0-4.8-1.76-5.58-4.12H1.07v2.55A10 10 0 0 0 10 20Z"/><path fill="#FBBC05" d="M4.42 11.89A6.01 6.01 0 0 1 4.1 10c0-.66.11-1.3.32-1.89V5.56H1.07A10 10 0 0 0 0 10c0 1.6.38 3.12 1.07 4.44l3.35-2.55Z"/><path fill="#EA4335" d="M10 3.99c1.47 0 2.78.5 3.82 1.52l2.87-2.87C14.95.99 12.7 0 10 0a10 10 0 0 0-8.93 5.56l3.35 2.55C5.2 5.75 7.4 3.99 10 3.99Z"/></svg>
}
