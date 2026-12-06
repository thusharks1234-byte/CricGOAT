import { useCallback, useEffect, useMemo, useState, type FormEvent } from 'react'
import { Link, useLocation, useNavigate, useSearchParams } from 'react-router-dom'
import type { RealtimeChannel } from '@supabase/supabase-js'
import { useAuth } from '../../auth/AuthContext'
import { getSupabaseClient } from '../../lib/supabase'
import { getAppUrl } from '../../lib/appUrl'
import {
  createRoom,
  formatAuctionFormat,
  formatPurse,
  getMyRooms,
  getPublishedPools,
  getRoomSnapshot,
  joinRoom,
  runRoomAction,
  startAuction,
  type AuctionFormat,
  type PublishedPool,
  type RoomSnapshot,
  type RoomSummary,
} from './roomService'
import './rooms.css'

const ROOM_FORMATS: { id: AuctionFormat; number: string; label: string; detail: string; symbol: string }[] = [
  { id: 'mega', number: '01', label: 'Mega Auction', detail: 'Start fresh and build your squad from the full pool.', symbol: '✳' },
  { id: 'mini', number: '02', label: 'Mini Auction', detail: 'Keep your core, then compete for the missing pieces.', symbol: '↗' },
  { id: 'legends', number: '03', label: 'Legends Auction', detail: 'Build a side from greats across cricket eras.', symbol: '✦' },
]

function routeToSignIn(path: string, search: string) {
  const returnTo = `${path}${search}`
  return `/auth?returnTo=${encodeURIComponent(returnTo)}`
}

function AuthPrompt({ title, description, returnTo }: { title: string; description: string; returnTo: string }) {
  return <div className="room-auth-prompt"><div className="eyebrow"><span className="eyebrow-dot" /> PRIVATE AUCTIONS</div><h1>{title}<span>.</span></h1><p>{description}</p><Link className="button button-lime button-large" to={returnTo}>Sign in to continue <span aria-hidden="true">→</span></Link></div>
}

export function CreateRoomPage() {
  const { session, loading: authLoading, profile } = useAuth()
  const location = useLocation()
  const navigate = useNavigate()
  const [searchParams] = useSearchParams()
  const initialFormat = searchParams.get('format')
  const [format, setFormat] = useState<AuctionFormat>(initialFormat === 'mini' || initialFormat === 'legends' ? initialFormat : 'mega')
  const [roomName, setRoomName] = useState('')
  const [teamsCount, setTeamsCount] = useState(10)
  const [purseCrore, setPurseCrore] = useState(120)
  const [minSquad, setMinSquad] = useState(18)
  const [maxSquad, setMaxSquad] = useState(25)
  const [maxOverseas, setMaxOverseas] = useState(8)
  const [timerSeconds, setTimerSeconds] = useState(20)
  const [pools, setPools] = useState<PublishedPool[]>([])
  const [poolId, setPoolId] = useState('')
  const [poolLoading, setPoolLoading] = useState(true)
  const [poolError, setPoolError] = useState<string | null>(null)
  const [working, setWorking] = useState(false)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    if (!roomName && profile?.display_name) setRoomName(`${profile.display_name}'s auction`)
  }, [profile?.display_name, roomName])

  useEffect(() => {
    let active = true
    setPoolLoading(true)
    setPoolError(null)
    setPools([])
    setPoolId('')
    void getPublishedPools(format).then((rows) => {
      if (!active) return
      setPools(rows)
      if (rows[0]) setPoolId(rows[0].id)
    }).catch((cause: unknown) => {
      if (active) setPoolError(cause instanceof Error ? cause.message : 'Published player pools could not be loaded.')
    }).finally(() => { if (active) setPoolLoading(false) })
    return () => { active = false }
  }, [format])

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    if (!session) return
    setWorking(true)
    setError(null)
    try {
      const created = await createRoom({
        name: roomName.trim(),
        format,
        settings: {
          teams_count: teamsCount,
          purse_lakh: purseCrore * 100,
          min_squad_size: minSquad,
          max_squad_size: maxSquad,
          max_overseas_players: maxOverseas,
          lot_timer_seconds: timerSeconds,
          late_bid_threshold_seconds: 3,
          late_bid_extension_seconds: 5,
          max_timer_extension_seconds: 30,
          reauction_enabled: true,
          pool_id: poolId || null,
        },
      })
      navigate(`/room/${created.room_code}`)
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Your room could not be created. Try again.')
    } finally {
      setWorking(false)
    }
  }

  if (authLoading) return <section className="subpage page-width"><p className="loading-copy">Restoring your sign-in…</p></section>
  if (!session || session.user.is_anonymous) return <section className="subpage page-width"><AuthPrompt title="Host your room" description="Room owners use a Google or email account. Your friends can join as guests without signing in." returnTo={routeToSignIn(location.pathname, location.search)} /></section>

  const teamRangeError = teamsCount < 2 || teamsCount > 10
  const purseRangeError = purseCrore < 1 || purseCrore > 10000
  const squadRangeError = minSquad > maxSquad || maxSquad > 25 || maxOverseas > maxSquad

  return <section className="room-wizard page-width">
    <div className="room-page-heading"><div><div className="eyebrow"><span className="eyebrow-dot" /> AUCTION SETUP</div><h1>Set the table<span>.</span></h1><p>Choose a format and make the room yours. You can share the invite as soon as it’s ready.</p></div><Link className="room-back-link" to="/dashboard">← Your clubhouse</Link></div>
    <form className="room-wizard-form" onSubmit={(event) => void submit(event)}>
      <section className="wizard-section">
        <div className="wizard-section-title"><span className="wizard-step">01</span><div><h2>Pick your auction</h2><p>Choose from the reviewed player pools currently available for each format.</p></div></div>
        <div className="room-format-options">
          {ROOM_FORMATS.map((item) => <button key={item.id} className={`room-format-option${format === item.id ? ' is-selected' : ''}`} type="button" aria-pressed={format === item.id} onClick={() => setFormat(item.id)}>
            <span className="room-format-top"><span>{item.number} / FORMAT</span><span className="room-format-symbol">{item.symbol}</span></span><strong>{item.label}</strong><small>{item.detail}</small>
          </button>)}
        </div>
        <label className="field-label" htmlFor="player-pool">PLAYER POOL</label>
        {poolLoading ? <div className="room-pool-state">Loading verified {format} pools…</div>
          : poolError ? <div className="room-inline-alert" role="alert">{poolError}</div>
            : pools.length ? <><select id="player-pool" className="room-select" value={poolId} onChange={(event) => setPoolId(event.target.value)} required><option value="" disabled>Select a player pool</option>{pools.map((pool) => <option key={pool.id} value={pool.id}>{pool.name}{pool.season_label ? ` · ${pool.season_label}` : ''}</option>)}</select><small className="room-field-help">Published by CricGOAT and reviewed against its listed source.</small></>
              : <div className="room-pool-state"><strong>No published {format} pool yet.</strong><span>A reviewed player pool is required before a room can be created. Choose a format with a published pool or return when one is available.</span></div>}
      </section>

      <section className="wizard-section">
        <div className="wizard-section-title"><span className="wizard-step">02</span><div><h2>Name your room</h2><p>This is what your friends will see in their clubhouse.</p></div></div>
        <label className="field-label" htmlFor="room-name">ROOM NAME</label>
        <input id="room-name" className="room-input" value={roomName} onChange={(event) => setRoomName(event.target.value)} maxLength={60} minLength={2} placeholder="Friday night auction" required />
      </section>

      <section className="wizard-section">
        <div className="wizard-section-title"><span className="wizard-step">03</span><div><h2>Set the ground rules</h2><p>These defaults are for your game and are not official league rules.</p></div></div>
        <div className="room-settings-grid">
          <label className="room-setting-field"><span>Franchise slots</span><select value={teamsCount} onChange={(event) => setTeamsCount(Number(event.target.value))}>{Array.from({ length: 9 }, (_, index) => index + 2).map((value) => <option key={value} value={value}>{value} teams</option>)}</select></label>
          <label className="room-setting-field"><span>Starting purse</span><span className="setting-with-suffix"><input type="number" min={1} max={10000} value={purseCrore} onChange={(event) => setPurseCrore(Number(event.target.value))} /><i>crore</i></span></label>
          <label className="room-setting-field"><span>Minimum squad</span><input type="number" min={0} max={25} value={minSquad} onChange={(event) => setMinSquad(Number(event.target.value))} /></label>
          <label className="room-setting-field"><span>Maximum squad</span><input type="number" min={1} max={25} value={maxSquad} onChange={(event) => setMaxSquad(Number(event.target.value))} /></label>
          <label className="room-setting-field"><span>Overseas players</span><input type="number" min={0} max={25} value={maxOverseas} onChange={(event) => setMaxOverseas(Number(event.target.value))} /></label>
          <label className="room-setting-field"><span>Lot timer</span><select value={timerSeconds} onChange={(event) => setTimerSeconds(Number(event.target.value))}>{[10, 15, 20, 25, 30, 45, 60, 90].map((value) => <option key={value} value={value}>{value} seconds</option>)}</select></label>
        </div>
        <p className="room-default-note">Late bids add 5 seconds when they arrive in the final 3 seconds. The timer can extend by up to 30 seconds.</p>
      </section>

      {error && <div className="room-inline-alert" role="alert">{error}</div>}
      <div className="room-wizard-submit"><p><span>◈</span> Private by default · Your code works only for signed-in members</p><button className="button button-lime button-large" disabled={working || teamRangeError || purseRangeError || squadRangeError || poolLoading || pools.length === 0 || !poolId} type="submit">{working ? 'Creating your room…' : 'Create private room'} <span aria-hidden="true">→</span></button></div>
    </form>
  </section>
}

export function JoinRoomPage() {
  const { profile, loading: authLoading } = useAuth()
  const navigate = useNavigate()
  const [searchParams] = useSearchParams()
  const [code, setCode] = useState(searchParams.get('code') ?? '')
  const [displayName, setDisplayName] = useState('')
  const [working, setWorking] = useState(false)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    if (!displayName && profile?.display_name) setDisplayName(profile.display_name)
  }, [displayName, profile?.display_name])

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    setWorking(true)
    setError(null)
    try {
      const joined = await joinRoom(code, displayName)
      navigate(`/room/${joined.room_code}`)
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'You couldn’t join this room. Check the invite and try again.')
    } finally {
      setWorking(false)
    }
  }

  if (authLoading) return <section className="subpage page-width"><p className="loading-copy">Preparing your room…</p></section>

  return <section className="room-wizard page-width join-room-page">
    <div className="room-page-heading"><div><div className="eyebrow"><span className="eyebrow-dot" /> ROOM INVITATION</div><h1>Your seat is waiting<span>.</span></h1><p>Enter your name and your host’s room code. Guests can join without Google or email sign-in.</p></div><Link className="room-back-link" to="/">← Back to CricGOAT</Link></div>
    <form className="join-room-card" onSubmit={(event) => void submit(event)}>
      <span className="room-step-mark">CG</span><label className="field-label" htmlFor="guest-name">YOUR NAME</label>
      <input id="guest-name" className="room-input guest-name-input" autoComplete="nickname" maxLength={30} minLength={2} value={displayName} onChange={(event) => setDisplayName(event.target.value)} placeholder="e.g. Thushar" required />
      <label className="field-label guest-code-label" htmlFor="room-code">ROOM CODE</label>
      <input id="room-code" className="room-code-input" autoComplete="off" autoCapitalize="characters" spellCheck={false} value={code} onChange={(event) => setCode(event.target.value.toUpperCase().replace(/[^A-Z0-9-]/g, '').slice(0, 14))} placeholder="CG-XXXXXXXXXX" required aria-describedby="room-code-help" />
      <small id="room-code-help" className="room-field-help">Dashes and spaces are ignored. Room codes are case-insensitive.</small>
      {error && <div className="room-inline-alert" role="alert">{error}</div>}
      <button className="button button-lime button-large" disabled={working || displayName.trim().length < 2 || displayName.trim().length > 30 || code.replace(/[^A-Z0-9]/g, '').replace(/^CG/, '').length !== 10} type="submit">{working ? 'Joining your room…' : 'Join private room'} <span aria-hidden="true">→</span></button>
      <div className="room-privacy-line"><span>◈</span> No account required. Your guest seat stays on this device until you clear browser data.</div>
    </form>
  </section>
}

export function RoomsDashboardPage() {
  const { profile } = useAuth()
  const [rooms, setRooms] = useState<RoomSummary[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [copiedRoom, setCopiedRoom] = useState<string | null>(null)

  const refresh = useCallback(async () => {
    try { setRooms(await getMyRooms()); setError(null) }
    catch (cause) { setError(cause instanceof Error ? cause.message : 'Your rooms could not be loaded.') }
    finally { setLoading(false) }
  }, [])

  useEffect(() => { void refresh() }, [refresh])

  async function copyInvite(code: string) {
    try {
      await navigator.clipboard.writeText(getAppUrl(`/join?code=${encodeURIComponent(code)}`))
      setCopiedRoom(code)
      window.setTimeout(() => setCopiedRoom((current) => current === code ? null : current), 1800)
    } catch { setError('Copy was unavailable. Open the room and copy its invitation there.') }
  }

  return <section className="dashboard-page page-width">
    <div className="dashboard-heading"><div><div className="eyebrow"><span className="eyebrow-dot" /> YOUR CLUBHOUSE</div><h1>Good to have<br />you here<span>.</span></h1><p>Welcome, {profile?.display_name ?? 'Manager'}. Bring your crew together for auction night.</p></div><Link className="button button-outline" to="/profile">Your profile <span aria-hidden="true">↗</span></Link></div>
    {error && <div className="room-inline-alert dashboard-alert" role="alert">{error}</div>}
    <div className="dashboard-actions"><Link className="dashboard-action primary-action" to="/create"><span className="dashboard-action-icon">✳</span><span className="eyebrow">HOST A ROOM</span><strong>Create an auction</strong><small>Choose your format, set the rules and invite your crew.</small><span className="dashboard-arrow">↗</span></Link><Link className="dashboard-action" to="/join"><span className="dashboard-action-icon">↗</span><span className="eyebrow">JOIN YOUR CREW</span><strong>Enter a room code</strong><small>Join an auction using the invitation from your host.</small><span className="dashboard-arrow">↗</span></Link></div>
    <div className="rooms-list-heading"><div><div className="eyebrow muted"><span className="eyebrow-dot" /> THE LOCKER ROOM</div><h2>Your rooms</h2></div>{!loading && <span className="room-count">{rooms.length} {rooms.length === 1 ? 'room' : 'rooms'}</span>}</div>
    {loading ? <div className="rooms-loading" aria-live="polite"><span className="loading-mark" /> Loading your clubhouse…</div>
      : rooms.length ? <div className="rooms-card-list">{rooms.map((room) => <article className="rooms-card" key={room.id}>
        <div className="rooms-card-main"><span className="rooms-card-mark">{room.my_franchise ?? 'XI'}</span><div><div className="rooms-card-kicker">{formatAuctionFormat(room.format)} <i /> {room.is_host ? 'HOST' : 'MANAGER'}</div><h3>{room.name}</h3><p>{room.manager_count} {room.manager_count === 1 ? 'franchise' : 'franchises'} claimed <span>·</span> {room.is_locked ? 'Invite locked' : 'Invite open'}</p></div></div>
        <div className="rooms-card-actions"><span className={`room-status-badge status-${room.status}`}>{room.status === 'waiting' ? 'WAITING ROOM' : room.status.toUpperCase()}</span><Link className="button button-outline" to={`/room/${room.room_code}`}>Open room <span aria-hidden="true">→</span></Link><button type="button" className="room-copy-small" onClick={() => void copyInvite(room.room_code)}>{copiedRoom === room.room_code ? 'COPIED ✓' : 'COPY INVITE'}</button></div>
      </article>)}</div>
        : <div className="rooms-empty rooms-empty-welcome"><span className="empty-mark">◌</span><div><h2>Your rooms will show up here.</h2><p>Create a room for your crew or join one with a code from your host.</p></div></div>}
  </section>
}

export function RoomLobbyPage({ roomCode }: { roomCode: string }) {
  const { session } = useAuth()
  const navigate = useNavigate()
  const [snapshot, setSnapshot] = useState<RoomSnapshot | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [actionError, setActionError] = useState<string | null>(null)
  const [notice, setNotice] = useState<string | null>(null)
  const [onlineIds, setOnlineIds] = useState<Set<string>>(() => new Set())
  const [connected, setConnected] = useState(false)
  const [copied, setCopied] = useState(false)
  const [retryKey, setRetryKey] = useState(0)
  const [startingAuction, setStartingAuction] = useState(false)

  const reload = useCallback(async () => {
    try { setSnapshot(await getRoomSnapshot(roomCode)); setError(null) }
    catch (cause) { setError(cause instanceof Error ? cause.message : 'This room could not be opened.') }
    finally { setLoading(false) }
  }, [roomCode])

  useEffect(() => {
    let active = true
    let channel: RealtimeChannel | null = null
    setLoading(true)
    setConnected(false)
    void (async () => {
      try {
        const initialSnapshot = await getRoomSnapshot(roomCode)
        if (!active) return
        setSnapshot(initialSnapshot)
        setError(null)
        const client = await getSupabaseClient()
        if (!client || !session) return
        channel = client.channel(`room:${initialSnapshot.id}`, {
          config: { private: true, presence: { key: session.user.id } },
        })
          .on('broadcast', { event: 'lobby_changed' }, () => { if (active) void reload() })
          .on('presence', { event: 'sync' }, () => {
            if (!active || !channel) return
            setOnlineIds(new Set(Object.keys(channel.presenceState())))
          })
          .subscribe((status) => {
            if (!active || !channel) return
            if (status === 'SUBSCRIBED') {
              setConnected(true)
              void channel.track({ user_id: session.user.id })
              void reload()
            } else if (status === 'CHANNEL_ERROR' || status === 'TIMED_OUT' || status === 'CLOSED') {
              setConnected(false)
            }
          })
      } catch (cause) {
        if (active) setError(cause instanceof Error ? cause.message : 'This room could not be opened.')
      } finally { if (active) setLoading(false) }
    })()
    return () => {
      active = false
      if (channel) void getSupabaseClient().then((client) => { if (client && channel) void client.removeChannel(channel) })
    }
  }, [roomCode, reload, retryKey, session])

  useEffect(() => {
    if (snapshot && ['live', 'paused', 'completed'].includes(snapshot.status)) {
      navigate(`/auction/${encodeURIComponent(snapshot.room_code)}`, { replace: true })
    }
  }, [navigate, snapshot])

  const currentMember = useMemo(() => snapshot?.members.find((member) => member.user_id === snapshot.current_user_id) ?? null, [snapshot])
  const currentTeam = useMemo(() => snapshot?.teams.find((team) => team.manager_user_id === snapshot.current_user_id) ?? null, [snapshot])
  const isHost = Boolean(snapshot && snapshot.host_user_id === snapshot.current_user_id)
  const claimedManagerCount = snapshot?.teams.filter((team) => team.manager_user_id).length ?? 0
  const readyManagers = snapshot?.teams.filter((team) => team.manager_user_id && snapshot.members.some((member) => member.user_id === team.manager_user_id && member.is_ready)).length ?? 0
  const vacantSlots = (snapshot?.teams.length ?? 0) - claimedManagerCount
  const allReady = claimedManagerCount >= 2 && readyManagers === claimedManagerCount

  async function perform(action: Parameters<typeof runRoomAction>[0], args: Record<string, string | boolean>, message: string) {
    setActionError(null)
    setNotice(null)
    try { await runRoomAction(action, args); setNotice(message); await reload() }
    catch (cause) { setActionError(cause instanceof Error ? cause.message : 'That room action could not be completed.') }
  }

  async function copyInvite() {
    if (!snapshot) return
    try { await navigator.clipboard.writeText(getAppUrl(`/join?code=${encodeURIComponent(snapshot.room_code)}`)); setCopied(true); window.setTimeout(() => setCopied(false), 1800) }
    catch { setActionError('Copy was unavailable. Select the invite link and copy it manually.') }
  }

  async function beginAuction() {
    if (!snapshot || !allReady || startingAuction) return
    const openSlots = snapshot.teams.length - claimedManagerCount
    const details = openSlots > 0 ? ` ${openSlots} unclaimed franchise ${openSlots === 1 ? 'slot will' : 'slots will'} stay vacant.` : ''
    if (!window.confirm(`Start this auction with ${claimedManagerCount} ready franchise ${claimedManagerCount === 1 ? 'manager' : 'managers'}?${details}`)) return
    setStartingAuction(true)
    setActionError(null)
    try {
      await startAuction(snapshot.id)
      navigate(`/auction/${encodeURIComponent(snapshot.room_code)}`)
    } catch (cause) {
      setActionError(cause instanceof Error ? cause.message : 'The auction could not be started. Refresh and try again.')
    } finally {
      setStartingAuction(false)
    }
  }

  if (!session) return <section className="subpage page-width"><div className="room-auth-prompt"><div className="eyebrow"><span className="eyebrow-dot" /> PRIVATE INVITATION</div><h1>Join your crew<span>.</span></h1><p>Enter your name and the host’s invitation code. No sign-in is needed.</p><Link className="button button-lime button-large" to={`/join?code=${encodeURIComponent(roomCode)}`}>Join with room code <span aria-hidden="true">→</span></Link></div></section>
  if (loading) return <section className="subpage page-width"><p className="loading-copy">Opening your room…</p></section>
  if (error || !snapshot) return <section className="subpage page-width"><div className="room-auth-prompt"><div className="eyebrow"><span className="eyebrow-dot" /> PRIVATE INVITATION</div><h1>Room unavailable<span>.</span></h1><p>{error ?? 'We could not open this room.'}</p><div className="room-action-row"><Link className="button button-lime" to={`/join?code=${encodeURIComponent(roomCode)}`}>Try the invitation again</Link><Link className="button button-outline" to="/dashboard">Go to clubhouse</Link></div></div></section>

  const membersById = new Map(snapshot.members.map((member) => [member.user_id, member]))
  const formatLabel = formatAuctionFormat(snapshot.format).toUpperCase()
  const inviteUrl = getAppUrl(`/join?code=${encodeURIComponent(snapshot.room_code)}`)

  return <section className="lobby-page page-width">
    <div className="lobby-heading"><div><Link className="room-back-link" to="/dashboard">← Your clubhouse</Link><div className="lobby-title-line"><div><div className="eyebrow"><span className="eyebrow-dot" /> {formatLabel} / PRIVATE ROOM</div><h1>{snapshot.name}<span>.</span></h1></div><span className={`lobby-room-status${snapshot.status !== 'waiting' ? ' is-active' : ''}`}>{snapshot.status === 'waiting' ? 'WAITING ROOM' : snapshot.status.toUpperCase()}</span></div><div className="lobby-room-code"><span>ROOM CODE</span><strong>{snapshot.room_code}</strong><button type="button" onClick={() => void copyInvite()}>{copied ? 'COPIED ✓' : 'COPY INVITE'}</button></div></div>
      <div className="lobby-connection"><span className={`connection-dot${connected ? ' is-live' : ''}`} /><span>{connected ? 'LIVE LOBBY' : 'RECONNECTING'}</span><small>{onlineIds.size} online</small></div>
    </div>

    {snapshot.status === 'cancelled' ? <div className="room-inline-alert" role="status">The host cancelled this room. You can return to your clubhouse.</div> : <>
      <div className="lobby-invite-card"><div><span className="eyebrow muted"><span className="eyebrow-dot" /> BRING YOUR CREW</span><strong>Friends can join with this link and a display name. No account needed.</strong><span className="invite-url">{inviteUrl}</span></div><button className="button button-lime" type="button" onClick={() => void copyInvite()}>{copied ? 'Invite copied ✓' : 'Copy invite link'} <span aria-hidden="true">↗</span></button></div>
      <div className="lobby-columns">
        <section className="lobby-panel franchise-panel"><div className="lobby-panel-heading"><div><div className="eyebrow muted"><span className="eyebrow-dot" /> FRANCHISE DRAFT</div><h2>Pick your colours.</h2></div><span className="room-count">{snapshot.teams.filter((team) => team.manager_user_id).length} / {snapshot.teams.length} CLAIMED</span></div>
          <div className="franchise-grid">{snapshot.teams.map((team, index) => {
            const ownTeam = team.manager_user_id === snapshot.current_user_id
            const manager = team.manager_user_id ? membersById.get(team.manager_user_id) : null
            const isAvailable = !team.manager_user_id && snapshot.status === 'waiting'
            const isOnline = team.manager_user_id ? onlineIds.has(team.manager_user_id) : false
            return <article key={team.id} className={`franchise-card${ownTeam ? ' is-yours' : ''}${isAvailable ? ' is-available' : ''}`}>
              <span className="franchise-card-number">{String(index + 1).padStart(2, '0')}</span><span className="franchise-monogram">{team.short_name.slice(0, 2)}</span><div className="franchise-card-copy"><strong>{team.franchise_name}</strong><span>{manager ? manager.display_name : 'Available to claim'}</span></div>
              {manager ? <span className={`franchise-online${isOnline ? ' is-online' : ''}`} aria-label={isOnline ? 'Online' : 'Offline'} title={isOnline ? 'Online' : 'Offline'} /> : null}
              {ownTeam ? <span className="franchise-own-label">YOUR TEAM</span> : manager ? <span className="franchise-manager-label">{manager.is_ready ? 'READY' : 'CHOOSING'}</span> : <button className="franchise-claim-button" type="button" onClick={() => void perform('claim_franchise', { p_room_id: snapshot.id, p_franchise_id: team.franchise_id }, `${team.short_name} is yours.`)}>Claim <span aria-hidden="true">↗</span></button>}
            </article>
          })}</div>
          <div className="lobby-purse-line"><span>Starting purse per franchise</span><strong>{formatPurse(Number(snapshot.settings.purse_lakh ?? 12000))}</strong></div>
        </section>
        <aside className="lobby-side-column">
          <section className="lobby-panel managers-panel"><div className="lobby-panel-heading"><div><div className="eyebrow muted"><span className="eyebrow-dot" /> MANAGERS</div><h2>Your crew</h2></div><span className={`connection-pill${connected ? ' is-live' : ''}`}><i /> {connected ? 'CONNECTED' : 'CONNECTING'}</span></div>
            <ul className="manager-list">{snapshot.members.map((member) => {
              const managerTeam = snapshot.teams.find((team) => team.manager_user_id === member.user_id)
              const online = onlineIds.has(member.user_id)
              return <li key={member.user_id} className="manager-row"><span className={`manager-avatar${online ? ' is-online' : ''}`}>{member.avatar_url ? <img src={member.avatar_url} alt="" referrerPolicy="no-referrer" /> : member.display_name.trim().slice(0, 1).toUpperCase()}</span><span className="manager-name-block"><strong>{member.display_name}{member.user_id === snapshot.current_user_id ? ' (you)' : ''}</strong><small>{managerTeam ? managerTeam.short_name : member.member_role === 'host' ? 'HOST · NO FRANCHISE YET' : 'NO FRANCHISE YET'}</small></span><span className={`manager-ready${member.is_ready ? ' is-ready' : ''}`}>{member.is_ready ? 'READY' : 'NOT READY'}</span>{isHost && member.user_id !== snapshot.current_user_id && <button className="member-remove-button" type="button" aria-label={`Remove ${member.display_name} from room`} title="Remove from room" onClick={() => { if (window.confirm(`Remove ${member.display_name} from this room?`)) void perform('remove_room_member', { p_room_id: snapshot.id, p_user_id: member.user_id, p_ban: true }, `${member.display_name} was removed.`) }}>×</button>}</li>
            })}</ul>
            {currentMember && currentTeam && <button className={`button button-large lobby-ready-button${currentMember.is_ready ? ' is-ready' : ' button-lime'}`} type="button" onClick={() => void perform('set_ready', { p_room_id: snapshot.id, p_ready: !currentMember.is_ready }, currentMember.is_ready ? 'You are no longer ready.' : 'You are marked ready.')}>{currentMember.is_ready ? 'You’re ready ✓' : 'I’m ready'} <span aria-hidden="true">→</span></button>}
            {!currentTeam && <p className="lobby-hint">Claim a franchise to mark yourself ready.</p>}
            <p className="ready-summary">{readyManagers} of {claimedManagerCount} joined franchise managers ready{vacantSlots ? ` · ${vacantSlots} open ${vacantSlots === 1 ? 'slot' : 'slots'}` : ''}</p>
          </section>
          {isHost && <section className="lobby-panel host-panel"><div className="lobby-panel-heading"><div><div className="eyebrow muted"><span className="eyebrow-dot" /> HOST CONTROLS</div><h2>Room controls</h2></div></div><button className="lobby-control-row" type="button" disabled={snapshot.status !== 'waiting'} onClick={() => void perform('set_room_locked', { p_room_id: snapshot.id, p_locked: !snapshot.is_locked }, snapshot.is_locked ? 'New managers can join again.' : 'The room is locked to new managers.')}><span>{snapshot.is_locked ? 'Unlock invitations' : 'Lock invitations'}</span><i className={`toggle-track${snapshot.is_locked ? ' is-on' : ''}`}><b /></i></button><div className="lobby-control-help">{snapshot.is_locked ? 'Only current managers can enter while locked.' : 'Anyone with the invite code can join while there is room.'}</div><div className="host-ready-status"><span className={allReady ? 'status-check is-done' : 'status-check'}>{allReady ? '✓' : '·'}</span><span>{allReady ? `${readyManagers} managers are ready${vacantSlots ? `; ${vacantSlots} open franchise ${vacantSlots === 1 ? 'slot stays' : 'slots stay'} vacant.` : '.'}` : claimedManagerCount < 2 ? 'At least two managers must claim a franchise before the auction can start.' : 'Every joined franchise manager needs to mark ready before the host starts.'}</span></div><button className="button button-lime button-large start-auction-button" type="button" disabled={snapshot.status !== 'waiting' || !allReady || startingAuction} onClick={() => void beginAuction()}>{startingAuction ? 'Starting auction…' : 'Start auction'} <span aria-hidden="true">→</span></button><p className="start-auction-note">{vacantSlots ? `${vacantSlots} unclaimed ${vacantSlots === 1 ? 'franchise slot stays' : 'franchise slots stay'} out of this auction.` : 'Every configured franchise is ready to play.'}</p><button className="text-button cancel-room-button" type="button" disabled={snapshot.status !== 'waiting' || startingAuction} onClick={() => { if (window.confirm('Cancel this waiting room? Your managers will lose access to it.')) void perform('cancel_room', { p_room_id: snapshot.id }, 'This room has been cancelled.') }}>Cancel waiting room</button></section>}
          {!isHost && <section className="lobby-panel member-info-panel"><div className="eyebrow muted"><span className="eyebrow-dot" /> ROOM DETAILS</div><h2>Ready for auction night.</h2><p>Your franchise stays yours if you disconnect. Come back to this room link to rejoin your crew.</p><button type="button" className="text-button" onClick={() => { if (window.confirm('Leave this waiting room? Your franchise will become available again.')) void perform('leave_room', { p_room_id: snapshot.id }, 'You left this room.').then(() => navigate('/dashboard')) }}>Leave room</button></section>}
        </aside>
      </div>
    </>}
    {(actionError || error) && <div className="room-inline-alert lobby-action-alert" role="alert">{actionError ?? error}</div>}
    {notice && <p className="room-toast" role="status">{notice}</p>}
    <div className="lobby-footer-line"><span>CG / PRIVATE MULTIPLAYER</span><button type="button" onClick={() => setRetryKey((value) => value + 1)}>Refresh room</button></div>
  </section>
}
