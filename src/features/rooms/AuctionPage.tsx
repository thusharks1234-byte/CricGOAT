import { useCallback, useEffect, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import type { RealtimeChannel } from '@supabase/supabase-js'
import { useAuth } from '../../auth/AuthContext'
import { getSupabaseClient } from '../../lib/supabase'
import { formatAuctionFormat, formatPurse, getAuctionSnapshot, placeBid, setAuctionPaused, setAuctionTimer, settleExpiredLot, type AuctionSnapshot } from './roomService'
import './auction.css'

export function AuctionPage({ roomCode }: { roomCode: string }) {
  const { session, loading: authLoading } = useAuth()
  const [snapshot, setSnapshot] = useState<AuctionSnapshot | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [actionError, setActionError] = useState<string | null>(null)
  const [working, setWorking] = useState(false)
  const [hostWorking, setHostWorking] = useState(false)
  const [timerDraft, setTimerDraft] = useState<number | null>(null)
  const settlingLot = useRef<string | null>(null)

  const refresh = useCallback(async () => {
    try {
      const next = await getAuctionSnapshot(roomCode)
      setSnapshot((current) => current?.state_version === next.state_version ? current : next)
      setError(null)
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'The auction could not be loaded. Check your connection and try again.')
    } finally {
      setLoading(false)
    }
  }, [roomCode])

  useEffect(() => {
    if (authLoading || !session) return
    let active = true
    setLoading(true)
    void refresh()
    const poll = window.setInterval(() => { if (active) void refresh() }, 4000)
    return () => {
      active = false
      window.clearInterval(poll)
    }
  }, [authLoading, refresh, roomCode, session])

  useEffect(() => {
    if (!session || !snapshot?.id) return
    let active = true
    let channel: RealtimeChannel | null = null
    void (async () => {
      const client = await getSupabaseClient()
      if (!active || !client) return
      channel = client.channel(`room:${snapshot.id}`, { config: { private: true } })
        .on('broadcast', { event: 'auction_changed' }, () => { if (active) void refresh() })
        .subscribe()
    })()
    return () => {
      active = false
      if (channel) void getSupabaseClient().then((client) => { if (client && channel) void client.removeChannel(channel) })
    }
  }, [refresh, session, snapshot?.id])

  async function submitBid(amountLakh: number) {
    const lot = snapshot?.current_lot
    if (!lot || working) return
    setWorking(true)
    setActionError(null)
    try {
      await placeBid(roomCode, amountLakh)
      await refresh()
    } catch (cause) {
      setActionError(cause instanceof Error ? cause.message : 'Your bid could not be accepted. Please try again.')
      await refresh()
    } finally {
      setWorking(false)
    }
  }

  async function controlAuction(action: 'pause' | 'resume' | 'timer', seconds?: number) {
    if (!snapshot || hostWorking) return
    setHostWorking(true)
    setActionError(null)
    try {
      if (action === 'timer') {
        if (seconds === undefined) return
        await setAuctionTimer(roomCode, seconds)
        setTimerDraft(null)
      } else {
        await setAuctionPaused(roomCode, action === 'pause')
      }
      await refresh()
    } catch (cause) {
      setActionError(cause instanceof Error ? cause.message : 'The auction control could not be applied. Try again.')
      await refresh()
    } finally {
      setHostWorking(false)
    }
  }

  const settleLot = useCallback(async (lotId: string): Promise<boolean> => {
    if (settlingLot.current === lotId) return true
    settlingLot.current = lotId
    try {
      const settled = await settleExpiredLot(roomCode)
      if (settled) {
        setActionError(null)
        await refresh()
      }
      return settled
    } catch (cause) {
      setActionError(cause instanceof Error ? cause.message : 'The lot could not be settled yet. Reconnecting…')
      return false
    } finally {
      window.setTimeout(() => { if (settlingLot.current === lotId) settlingLot.current = null }, 1200)
    }
  }, [refresh, roomCode])

  if (authLoading) return <section className="subpage page-width"><p className="loading-copy">Opening the auction room…</p></section>
  if (!session) return <section className="subpage page-width"><div className="room-auth-prompt"><div className="eyebrow"><span className="eyebrow-dot" /> PRIVATE AUCTION</div><h1>Your crew is bidding<span>.</span></h1><p>Open the host’s invitation and join with your name to enter this auction.</p><Link className="button button-lime button-large" to={`/join?code=${encodeURIComponent(roomCode)}`}>Join with room code <span aria-hidden="true">→</span></Link></div></section>
  if (loading) return <section className="subpage page-width"><p className="loading-copy">Opening the auction room…</p></section>
  if (error || !snapshot) return <section className="subpage page-width"><div className="room-auth-prompt"><div className="eyebrow"><span className="eyebrow-dot" /> PRIVATE AUCTION</div><h1>Auction unavailable<span>.</span></h1><p>{error ?? 'This auction could not be loaded.'}</p><Link className="button button-lime" to={`/room/${encodeURIComponent(roomCode)}`}>Return to the room</Link></div></section>
  if (snapshot.status === 'waiting') return <section className="subpage page-width"><div className="room-auth-prompt"><div className="eyebrow"><span className="eyebrow-dot" /> WAITING ROOM</div><h1>The host is getting ready<span>.</span></h1><p>The auction will open here when the host starts it.</p><Link className="button button-outline" to={`/room/${encodeURIComponent(roomCode)}`}>Return to the lobby</Link></div></section>
  if (snapshot.status === 'cancelled') return <section className="subpage page-width"><div className="room-auth-prompt"><div className="eyebrow"><span className="eyebrow-dot" /> PRIVATE AUCTION</div><h1>This room was cancelled<span>.</span></h1><p>The host closed the waiting room before the auction began.</p><Link className="button button-outline" to="/dashboard">Return to clubhouse</Link></div></section>

  const lot = snapshot.current_lot
  const myTeam = snapshot.teams.find((team) => team.id === snapshot.your_team_id) ?? null
  const isHost = snapshot.host_user_id === snapshot.current_user_id
  const timerSeconds = Number(snapshot.settings.lot_timer_seconds ?? 20)

  return <section className="auction-page page-width">
    <div className="auction-topline"><Link className="room-back-link" to={`/room/${encodeURIComponent(snapshot.room_code)}`}>← Room lobby</Link><span className="eyebrow"><span className="eyebrow-dot" /> {formatAuctionFormat(snapshot.format).toUpperCase()} / LIVE AUCTION</span><span className="auction-room-code">{snapshot.room_code}</span></div>
    <header className="auction-heading"><div><h1>{snapshot.name}<span>.</span></h1><p>{snapshot.finished_lots} of {snapshot.total_lots} players auctioned · {snapshot.sold_lots} sold</p></div><span className={`lobby-room-status${snapshot.status === 'completed' ? '' : ' is-active'}`}>{snapshot.status === 'completed' ? 'AUCTION COMPLETE' : snapshot.status === 'paused' ? 'PAUSED' : 'LIVE'}</span></header>

    {isHost && snapshot.status !== 'completed' && <section className="auction-admin-controls" aria-label="Host auction controls">
      <div className="auction-admin-heading"><span className="eyebrow"><span className="eyebrow-dot" /> HOST CONTROLS</span><strong>Manage this auction</strong><small>Only you can pause the room or change its lot timer.</small></div>
      <div className="auction-admin-actions">
        <div className="auction-timer-setting"><label htmlFor="auction-timer-select">LOT TIMER</label><select id="auction-timer-select" value={timerDraft ?? timerSeconds} onChange={(event) => setTimerDraft(Number(event.target.value))} disabled={hostWorking}><option value={10}>10 seconds</option><option value={15}>15 seconds</option><option value={20}>20 seconds</option><option value={30}>30 seconds</option><option value={45}>45 seconds</option><option value={60}>60 seconds</option><option value={90}>90 seconds</option></select><button className="auction-apply-timer" type="button" disabled={hostWorking || (timerDraft ?? timerSeconds) === timerSeconds} onClick={() => void controlAuction('timer', timerDraft ?? timerSeconds)}>{hostWorking ? 'Saving…' : 'Apply timer'}</button></div>
        <button className={`auction-pause-button${snapshot.status === 'paused' ? ' is-resume' : ''}`} type="button" disabled={hostWorking} onClick={() => void controlAuction(snapshot.status === 'paused' ? 'resume' : 'pause')}>{hostWorking ? 'Please wait…' : snapshot.status === 'paused' ? '▶ Resume auction' : 'Ⅱ Pause auction'}</button>
      </div>
    </section>}

    {actionError && <div className="room-inline-alert auction-action-alert" role="alert">{actionError}</div>}

    {snapshot.status === 'completed' ? <section className="auction-complete-card"><span className="eyebrow"><span className="eyebrow-dot" /> FINAL WHISTLE</span><h2>The auction is complete<span>.</span></h2><p>{snapshot.sold_lots} players were sold across {snapshot.teams.filter((team) => team.manager_user_id).length} participating franchises.</p><div className="auction-team-grid">{snapshot.teams.filter((team) => team.manager_user_id).map((team) => <article className="auction-team-card" key={team.id}><span className="auction-team-mark">{team.short_name}</span><div><strong>{team.franchise_name}</strong><small>{team.manager_name} · {team.squad_count} players</small></div><b>{formatPurse(team.purse_remaining_lakh)}</b></article>)}</div><Link className="button button-lime" to={`/room/${encodeURIComponent(snapshot.room_code)}`}>Back to room <span aria-hidden="true">→</span></Link></section>
      : snapshot.status === 'paused' ? <div className="auction-complete-card auction-paused-card"><span className="eyebrow"><span className="eyebrow-dot" /> HOST PAUSED THE ROOM</span><h2>Auction paused<span>.</span></h2><p>{isHost ? 'Resume when everyone is ready. The current player and remaining time are saved.' : 'The host paused the auction. Your current player and time are saved.'}</p>{lot && <div className="auction-paused-player"><span>{String(lot.sequence).padStart(3, '0')} / {snapshot.total_lots}</span><strong>{lot.player_name}</strong><small>Timer held at {snapshot.paused_remaining_seconds ?? 0} seconds</small></div>}</div>
        : !lot ? <div className="auction-complete-card"><span className="loading-mark" /><p>Loading the next lot…</p></div> : <div className="auction-layout">
          <aside className="auction-scoreboard"><div className="auction-section-heading"><div><span className="eyebrow muted"><span className="eyebrow-dot" /> AUCTION TEAMS</span><h2>Live standings</h2></div><span>{snapshot.teams.filter((team) => team.manager_user_id).length} online</span></div><ul>{snapshot.teams.filter((team) => team.manager_user_id).map((team) => <li key={team.id} className={team.id === myTeam?.id ? 'is-mine' : ''}><span className="auction-team-mark">{team.short_name}</span><span><strong>{team.short_name} · {team.manager_name}{team.id === myTeam?.id ? ' (you)' : ''}</strong><small>{team.squad_count} players · {team.overseas_count} overseas</small></span><b>{formatPurse(team.purse_remaining_lakh)}</b></li>)}</ul>{snapshot.teams.some((team) => !team.manager_user_id) && <p className="auction-vacant-note">{snapshot.teams.filter((team) => !team.manager_user_id).length} unclaimed franchise slots are staying vacant.</p>}<Link className="text-button auction-lobby-link" to={`/room/${encodeURIComponent(snapshot.room_code)}`}>Room lobby</Link></aside>
          <div className="auction-stage">
            <div className="auction-lot-card">
              <div className="auction-lot-top"><span className="eyebrow"><span className="eyebrow-dot" /> PLAYER {String(lot.sequence).padStart(3, '0')} / {snapshot.total_lots}</span><span className="auction-category">{lot.category ?? 'AUCTION POOL'}</span></div>
              <AuctionPlayerPortrait key={lot.id} imageUrl={lot.image_url} name={lot.player_name} country={lot.country} />
              <div className="auction-player-info"><span className="auction-player-role">{lot.role} <i /> {lot.country}</span><h2>{lot.player_name}<span>.</span></h2><span className="auction-base-price">BASE PRICE <strong>{formatPurse(lot.base_price_lakh)}</strong></span></div>
              <AuctionLiveControls lot={lot} myTeam={myTeam} status={snapshot.status} maxSquadSize={Number(snapshot.settings.max_squad_size ?? 25)} timerSeconds={timerSeconds} working={working} onBid={(amount) => void submitBid(amount)} onExpire={settleLot} />
              <small className="auction-bid-help">Bids are checked and recorded by CricGOAT before they count.</small>
            </div>
          </div>
          <section className="auction-bid-feed"><div className="auction-section-heading"><div><span className="eyebrow muted"><span className="eyebrow-dot" /> LIVE ACTIVITY</span><h2>Recent bids</h2></div><span>{lot.bids.length} bids</span></div>{lot.bids.length ? <ol>{lot.bids.map((bid) => <li key={bid.id}><span className="auction-team-mark">{bid.team_name}</span><span><strong>{bid.display_name}</strong><small>{new Date(bid.accepted_at).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', second: '2-digit' })}</small></span><b>{formatPurse(bid.amount_lakh)}</b></li>)}</ol> : <p className="auction-empty-feed">No bids yet. Make the opening bid.</p>}</section>
        </div>}
  </section>
}

function AuctionPlayerPortrait({ imageUrl, name, country }: { imageUrl: string | null; name: string; country: string }) {
  const [failedUrl, setFailedUrl] = useState<string | null>(null)
  const initials = name.trim().split(/\s+/).slice(0, 2).map((part) => part[0]).join('').toUpperCase()
  const showImage = Boolean(imageUrl && failedUrl !== imageUrl)

  return <div className={`auction-player-portrait${showImage ? '' : ' is-fallback'}`} role="img" aria-label={`${name}, ${country}`}>
    {showImage ? <img src={imageUrl!} alt="" fetchPriority="high" onError={() => setFailedUrl(imageUrl)} /> : <div className="auction-player-initials"><span aria-hidden="true">{initials}</span><small>PLAYER CARD</small></div>}
    <i>{country}</i>
  </div>
}

function AuctionLiveControls({
  lot, myTeam, status, maxSquadSize, timerSeconds, working, onBid, onExpire,
}: {
  lot: NonNullable<AuctionSnapshot['current_lot']>
  myTeam: AuctionSnapshot['teams'][number] | null
  status: AuctionSnapshot['status']
  maxSquadSize: number
  timerSeconds: number
  working: boolean
  onBid: (amountLakh: number) => void
  onExpire: (lotId: string) => Promise<boolean>
}) {
  const [now, setNow] = useState(Date.now())
  const expiryHandled = useRef(false)
  const secondsLeft = Math.max(0, Math.ceil((new Date(lot.ends_at).getTime() - now) / 1000))
  const percentRemaining = Math.max(0, Math.min(100, secondsLeft / timerSeconds * 100))
  const mayBid = status === 'live' && Boolean(myTeam)
    && lot.leading_team_id !== myTeam?.id
    && (myTeam?.squad_count ?? 0) < maxSquadSize
    && (myTeam?.purse_remaining_lakh ?? 0) >= lot.next_bid_lakh
    && secondsLeft > 0

  useEffect(() => {
    expiryHandled.current = false
    const update = () => {
      const current = Date.now()
      setNow(current)
      if (current >= new Date(lot.ends_at).getTime() && !expiryHandled.current) {
        expiryHandled.current = true
        void onExpire(lot.id).then((settled) => { if (!settled) expiryHandled.current = false })
          .catch(() => { expiryHandled.current = false })
      }
    }
    update()
    const tick = window.setInterval(update, 1000)
    return () => window.clearInterval(tick)
  }, [lot.ends_at, lot.id, onExpire])

  return <>
    <div className="auction-live-price"><span>{lot.leading_team_id ? 'CURRENT BID' : 'BASE PRICE'}</span><strong>{formatPurse(lot.leading_team_id ? lot.current_price_lakh : lot.base_price_lakh)}</strong><small>{lot.leading_team_name ? `LED BY ${lot.leading_team_name}` : 'OPEN FOR BIDS'}</small></div>
    <div className="auction-countdown" aria-label={`${secondsLeft} seconds remaining`}><span style={{ width: `${percentRemaining}%` }} /></div>
    <div className="auction-timer-line"><span>{secondsLeft > 0 ? 'TIME REMAINING' : 'CLOSING LOT'}</span><strong>{String(Math.floor(secondsLeft / 60)).padStart(2, '0')}:{String(secondsLeft % 60).padStart(2, '0')}</strong></div>
    <button className="button button-lime auction-bid-button" type="button" disabled={!mayBid || working} onClick={() => onBid(lot.next_bid_lakh)}>{working ? 'Placing bid…' : !myTeam ? 'Claim a franchise to bid' : lot.leading_team_id === myTeam.id ? 'Your franchise is leading' : secondsLeft === 0 ? 'Lot is closing…' : `Bid ${formatPurse(lot.next_bid_lakh)}`} {myTeam && lot.leading_team_id !== myTeam.id && secondsLeft > 0 && <span aria-hidden="true">↑</span>}</button>
  </>
}
