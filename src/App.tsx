import { useState, type ReactNode } from 'react'
import { BrowserRouter, Link, useLocation, useNavigate } from 'react-router-dom'
import { AuthProvider } from './auth/AuthProvider'
import { useAuth } from './auth/AuthContext'
import { AuthPage, DashboardPage, ProfilePage } from './auth/AuthPages'
import './App.css'

type Route = { path: string; title: string; description: string }

const routes: Route[] = [
  { path: '/', title: 'Home', description: 'Create a private cricket auction with your friends.' },
  { path: '/auth', title: 'Sign in', description: 'Sign in to create or join a CricGOAT room.' },
  { path: '/dashboard', title: 'Your clubhouse', description: 'Your rooms will appear here after you sign in.' },
  { path: '/create', title: 'Create auction', description: 'Choose an auction format and set up a private room.' },
  { path: '/join', title: 'Join a room', description: 'Enter the invitation code shared by your host.' },
  { path: '/guide', title: 'How to play', description: 'Create a room, claim a franchise and build your greatest XI.' },
  { path: '/privacy', title: 'Privacy', description: 'CricGOAT only asks for the details needed to run your game.' },
  { path: '/terms', title: 'Terms', description: 'CricGOAT is a fan-made cricket auction game.' },
  { path: '/profile', title: 'Your profile', description: 'Manage your display name and account settings.' },
]

function currentRoute(pathname: string): Route {
  const found = routes.find((route) => route.path === pathname)
  if (found) return found
  if (/^\/room\/[^/]+$/.test(pathname)) return { path: pathname, title: 'Room lobby', description: 'Room membership and lobby details will appear here.' }
  if (/^\/auction\/[^/]+\/results$/.test(pathname)) return { path: pathname, title: 'Auction results', description: 'Final squads, spending and unsold players will appear here.' }
  if (/^\/auction\/[^/]+$/.test(pathname)) return { path: pathname, title: 'Live auction', description: 'The live auction console will appear here.' }
  return { path: '/404', title: 'Page not found', description: 'That CricGOAT page does not exist.' }
}

function App() {
  return <BrowserRouter><AuthProvider><AppContent /></AuthProvider></BrowserRouter>
}

function AppContent() {
  const location = useLocation()
  const routerNavigate = useNavigate()
  const { session, loading: authLoading, profile } = useAuth()
  const route = currentRoute(location.pathname)
  const [mobileOpen, setMobileOpen] = useState(false)
  const [copied, setCopied] = useState(false)

  function navigate(path: string) {
    routerNavigate(path)
    setMobileOpen(false)
    window.scrollTo({ top: 0, behavior: 'instant' })
  }

  function link(path: string, label: ReactNode, className = '') {
    return <Link className={className} to={path} onClick={() => setMobileOpen(false)}>{label}</Link>
  }

  const landing = route.path === '/'
  const signInRoute = route.path === '/auth'
  const selectedFormat = new URLSearchParams(location.search).get('format')
  const formatName = selectedFormat === 'mini' ? 'Mini Auction' : selectedFormat === 'legends' ? 'Legends Auction' : 'Mega Auction'
  const returnTo = `${location.pathname}${location.search}`

  return (
    <div className="app-shell">
      <header className="topbar">
        <div className="nav-wrap">
          {link('/', <><span className="brand-mark"><span className="brand-seam" /></span><span className="brand-name">Cric<span>GOAT</span></span></>, 'brand')}
          <nav className={mobileOpen ? 'main-nav is-open' : 'main-nav'} aria-label="Main navigation">
            {link('/', 'Home', route.path === '/' ? 'nav-link active' : 'nav-link')}
            {link('/guide', 'How to play', 'nav-link')}
            {link('/dashboard', 'My rooms', 'nav-link')}
          </nav>
          <div className="nav-actions">
            {session ? link('/profile', profile?.display_name ?? 'Account', 'signin-link') : link('/auth', 'Sign in', 'signin-link')}
            {session ? link('/dashboard', <>My rooms <span aria-hidden="true">↗</span></>, 'button button-lime nav-cta') : link('/create', <>Create auction <span aria-hidden="true">↗</span></>, 'button button-lime nav-cta')}
            <button className="menu-toggle" type="button" aria-label="Toggle navigation" aria-expanded={mobileOpen} onClick={() => setMobileOpen((open) => !open)}><span /><span /><span /></button>
          </div>
        </div>
      </header>

      <main>
        {landing ? <>
          <section className="hero-section page-width">
            <div className="hero-copy">
              <div className="eyebrow"><span className="eyebrow-dot" /> THE AUCTION STARTS HERE</div>
              <h1>Own the bid.<br /><span>Build the greatest XI.</span></h1>
              <p className="hero-description">Your friends. Your franchise. One unforgettable auction night. Bring your cricket crew together and build a squad worthy of the crown.</p>
              <div className="hero-actions">
                {link('/create', <>Create an auction <span aria-hidden="true">↗</span></>, 'button button-lime button-large')}
                {link('/join', <>Join a room <span aria-hidden="true">→</span></>, 'button button-outline button-large')}
              </div>
              <div className="hero-note"><span className="lock-icon">◈</span> Private rooms · Built for your crew</div>
            </div>
            <div className="hero-art" aria-label="Original cricket stadium illustration" role="img">
              <div className="art-orbit orbit-one" /><div className="art-orbit orbit-two" />
              <div className="stadium-lights lights-left"><i /><i /><i /><i /></div><div className="stadium-lights lights-right"><i /><i /><i /><i /></div>
              <div className="scoreboard"><div className="score-top"><span>THE AUCTION ROOM</span><span className="live-pill"><i /> YOUR CREW</span></div><div className="score-number">XI</div><div className="score-caption">ONE SQUAD. ONE CROWN.</div><div className="score-rule"><i /></div><div className="score-bottom"><span>BUILD YOUR GREATEST XI</span><b>✦</b></div></div>
              <div className="art-ground"><div className="ground-ring ring-a" /><div className="ground-ring ring-b" /><div className="ground-pitch"><i /><i /><i /></div></div>
              <div className="art-tag tag-top"><span>01</span> STRATEGY MEETS SPORT</div><div className="art-tag tag-bottom"><span className="tag-ball" /> MADE FOR MATCH NIGHT</div>
            </div>
            <div className="hero-grain" />
          </section>

          <section className="format-section page-width">
            <div className="section-heading"><div><div className="eyebrow muted"><span className="eyebrow-dot" /> PICK YOUR PLAYING FIELD</div><h2>Every auction has<br className="desktop-break" /> its own <em>story.</em></h2></div><p>Choose the format that fits your crew. Set the rules, invite your people, and let the bidding begin.</p></div>
            <div className="format-grid">
              <FormatCard number="01" title="Mega Auction" detail="A fresh start. Build your squad from the ground up." icon="✳" onClick={() => navigate('/create?format=mega')} />
              <FormatCard number="02" title="Mini Auction" detail="Keep your core. Find the missing pieces." icon="↗" onClick={() => navigate('/create?format=mini')} />
              <FormatCard number="03" title="Legends Auction" detail="Greats from every era. A once-in-a-generation squad." icon="✦" onClick={() => navigate('/create?format=legends')} />
            </div>
            <div className="solo-coming-soon"><span className="solo-icon">◎</span><div><span className="format-number">PLAY SOLO</span><strong>Solo vs AI</strong><small>Practice your auction strategy on your own.</small></div><span className="soon-pill">COMING SOON</span></div>
          </section>

          <section className="join-band page-width"><div className="join-symbol"><span>↗</span></div><div className="join-text"><div className="eyebrow muted"><span className="eyebrow-dot" /> ALREADY HAVE A ROOM CODE?</div><h2>Your seat at the table<br /><em>is waiting.</em></h2></div><div className="join-callout">{link('/join', <>Join your room <span aria-hidden="true">→</span></>, 'button button-lime button-large')}<span>Private rooms · Sign-in required</span></div></section>

          <section className="steps-section page-width"><div className="steps-heading"><div className="eyebrow muted"><span className="eyebrow-dot" /> FROM FIRST PICK TO LAST BID</div><h2>Three moves.<br /><em>One legendary night.</em></h2></div><div className="steps-list"><Step number="01" title="Create your room" text="Pick your format and set the ground rules. Your private room is ready in moments." /><Step number="02" title="Call your crew" text="Share a room code. Everyone picks a franchise and takes their place." /><Step number="03" title="Build your XI" text="Read the room, make your bids and bring home a squad to remember." /></div></section>
        </> : signInRoute ? <AuthPage />
          : route.path === '/dashboard' ? authLoading ? <section className="subpage page-width"><p className="loading-copy">Restoring your sign-in…</p></section> : session ? <DashboardPage /> : <section className="subpage page-width"><div className="auth-panel"><div className="eyebrow"><span className="eyebrow-dot" /> PRIVATE AUCTIONS</div><h1>Your clubhouse<span>.</span></h1><p>Sign in to see your rooms, host an auction, or join your friends.</p>{link('/auth', 'Sign in to continue →', 'button button-lime button-large')}</div></section>
          : route.path === '/profile' ? authLoading ? <section className="subpage page-width"><p className="loading-copy">Restoring your sign-in…</p></section> : <ProfilePage key={profile?.id ?? 'profile'} />
          : route.path === '/create' ? <section className="subpage page-width"><div className="subpage-inner"><div className="eyebrow"><span className="eyebrow-dot" /> AUCTION SETUP</div><h1>{formatName}<span>.</span></h1><p>Choose Mega, Mini or Legends, then configure your private room. The room setup wizard is the next multiplayer phase.</p><div className="notice-card"><span className="notice-icon">✦</span><div><strong>{session ? 'Your account is ready for the next step' : 'Sign in before setting up your room'}</strong><p>{session ? 'Room settings, franchise selection and invitations are being connected to Supabase.' : 'Your selected auction format is in this page address, so it’ll be ready when you continue.'}</p></div>{session ? link('/dashboard', 'Go to clubhouse', 'button button-lime') : link(`/auth?returnTo=${encodeURIComponent(returnTo)}`, 'Sign in to continue', 'button button-lime')}</div>{link('/', '← Back to home', 'back-link')}</div></section>
          : route.path === '/join' ? <section className="subpage page-width"><div className="subpage-inner"><div className="eyebrow"><span className="eyebrow-dot" /> ROOM INVITATION</div><h1>Join your crew<span>.</span></h1><p>Room codes will be checked against the private room list when the multiplayer lobby phase is ready.</p><div className="notice-card"><span className="notice-icon">◈</span><div><strong>{session ? 'Room-code entry is the next step' : 'Sign in before joining a room'}</strong><p>{session ? 'Your account is ready. Room invitations and franchise claims are being connected next.' : 'Room codes only work for signed-in members; your email stays private.'}</p></div>{session ? link('/dashboard', 'Go to clubhouse', 'button button-lime') : link(`/auth?returnTo=${encodeURIComponent(returnTo)}`, 'Sign in to continue', 'button button-lime')}</div>{link('/', '← Back to home', 'back-link')}</div></section>
          : <section className="subpage page-width"><div className="subpage-inner"><div className="eyebrow"><span className="eyebrow-dot" /> CRICGOAT CLUBHOUSE</div><h1>{route.title}<span>.</span></h1><p>{route.description}</p>{/^\/(room|auction)\//.test(route.path) && <div className="notice-card"><span className="notice-icon">◈</span><div><strong>{session ? 'The multiplayer room flow is next' : 'Room access requires sign-in'}</strong><p>{session ? 'Room creation and lobby features are being connected to Supabase.' : 'Sign in to join a room with an invitation code.'}</p></div>{!session && link('/auth', 'Sign in', 'button button-lime')}</div>}{link('/', '← Back to home', 'back-link')}</div></section>}
      </main>

      <footer className="footer"><div className="footer-main page-width"><div className="footer-brand">{link('/', <><span className="brand-mark"><span className="brand-seam" /></span><span className="brand-name">Cric<span>GOAT</span></span></>, 'brand')}<p>Own the bid. Build the greatest XI.</p></div><div className="footer-links"><div><span className="footer-label">THE GAME</span>{link('/guide', 'How to play')}{link('/create', 'Create auction')}{link('/join', 'Join a room')}</div><div><span className="footer-label">THE DETAILS</span>{link('/privacy', 'Privacy')}{link('/terms', 'Terms')}</div></div></div><div className="footer-bottom page-width"><span>© 2026 CricGOAT. Made for the love of the game.</span><span className="fan-note">A fan-made cricket auction game. Not affiliated with any league or team.</span><button className="copy-button" type="button" onClick={async () => { try { await navigator.clipboard.writeText(window.location.origin); setCopied(true); window.setTimeout(() => setCopied(false), 1800) } catch { setCopied(false) } }}>{copied ? 'LINK COPIED ✓' : 'SHARE CRICGOAT ↗'}</button></div></footer>
    </div>
  )
}

function FormatCard({ number, title, detail, icon, onClick }: { number: string; title: string; detail: string; icon: string; onClick: () => void }) {
  return <button className="format-card" type="button" onClick={onClick}><span className="card-head"><span className="format-number">{number} / AUCTION FORMAT</span><span className="card-arrow">↗</span></span><span className="format-icon">{icon}</span><span className="format-title">{title}</span><span className="format-detail">{detail}</span></button>
}

function Step({ number, title, text }: { number: string; title: string; text: string }) {
  return <article className="step"><span className="step-number">{number}<i /></span><h3>{title}</h3><p>{text}</p></article>
}

export default App
