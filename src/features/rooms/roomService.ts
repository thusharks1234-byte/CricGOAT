import type { Json } from '../../lib/database.types'
import { getSupabaseClient } from '../../lib/supabase'

export type AuctionFormat = 'mega' | 'mini' | 'legends'

export type PublishedPool = {
  id: string
  name: string
  season_label: string | null
}

export type RoomSummary = {
  id: string
  room_code: string
  name: string
  format: AuctionFormat
  status: 'waiting' | 'live' | 'paused' | 'completed' | 'cancelled'
  is_locked: boolean
  created_at: string
  is_host: boolean
  my_franchise: string | null
  manager_count: number
}

export type RoomTeam = {
  id: string
  franchise_id: string
  franchise_name: string
  short_name: string
  manager_user_id: string | null
  manager_name: string | null
  manager_avatar_url: string | null
  purse_initial_lakh: number
  purse_remaining_lakh: number
}

export type RoomMember = {
  user_id: string
  member_role: 'host' | 'manager'
  is_ready: boolean
  display_name: string
  avatar_url: string | null
  joined_at: string
}

export type RoomSnapshot = {
  id: string
  room_code: string
  name: string
  format: AuctionFormat
  status: RoomSummary['status']
  is_locked: boolean
  settings: Record<string, Json>
  state_version: number
  host_user_id: string
  teams: RoomTeam[]
  members: RoomMember[]
  current_user_id: string
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function requireString(value: unknown, field: string): string {
  if (typeof value !== 'string') throw new Error(`CricGOAT returned an invalid ${field}. Refresh and try again.`)
  return value
}

function requireNumber(value: unknown, field: string): number {
  if (typeof value !== 'number' || !Number.isFinite(value)) throw new Error(`CricGOAT returned an invalid ${field}. Refresh and try again.`)
  return value
}

function readFormat(value: unknown): AuctionFormat {
  if (value === 'mega' || value === 'mini' || value === 'legends') return value
  throw new Error('This room has an unsupported auction format.')
}

function readRoomStatus(value: unknown): RoomSummary['status'] {
  if (value === 'waiting' || value === 'live' || value === 'paused' || value === 'completed' || value === 'cancelled') return value
  throw new Error('This room has an unsupported status.')
}

export function readRoomResult(value: Json | null): { id: string; room_code: string } {
  if (!isRecord(value)) throw new Error('The room could not be created. Please try again.')
  if (typeof value.error === 'string') throw friendlyError(new Error(value.error))
  return { id: requireString(value.id, 'room ID'), room_code: requireString(value.room_code, 'room code') }
}

function friendlyError(error: unknown): Error {
  const message = error instanceof Error ? error.message : ''
  const code = isRecord(error) && typeof error.code === 'string' ? error.code : ''
  if (message.includes('PERMANENT_ACCOUNT_REQUIRED')) return new Error('Sign in with Google or email to create and host a room.')
  if (message.includes('INVALID_DISPLAY_NAME')) return new Error('Choose a display name between 2 and 30 characters.')
  if (message.includes('ROOM_NOT_AVAILABLE')) return new Error('This invitation is invalid, locked, full, or no longer accepting players.')
  if (code === '42P01') return new Error('Room setup encountered a server validation issue. Refresh the page and try again.')
  if (code === '23514' && message.includes('rooms_room_code_check')) return new Error('A valid room invitation code could not be generated. Please try again.')
  if (message.includes('ROOM_NOT_AVAILABLE') || message.includes('ROOM_NOT_FOUND')) return new Error('We couldn’t find an open room for that code. Check it with your host and try again.')
  if (message.includes('JOIN_RATE_LIMITED')) return new Error('Too many room-code attempts. Wait a few minutes and try again.')
  if (message.includes('FRANCHISE_ALREADY_CLAIMED')) return new Error('That franchise has already been claimed. Choose an available one.')
  if (message.includes('FRANCHISE_ALREADY_CLAIMED_BY_YOU')) return new Error('Release your current franchise before choosing another one.')
  if (message.includes('CLAIM_FRANCHISE_FIRST')) return new Error('Claim a franchise before marking yourself ready.')
  if (message.includes('ROOM_MEMBERSHIP_REQUIRED')) return new Error('You no longer have access to this room.')
  if (message.includes('HOST_OR_WAITING_ROOM_REQUIRED')) return new Error('Only the host can do that while the room is waiting.')
  if (message.includes('ROOM_NOT_AVAILABLE')) return new Error('This room is no longer available.')
  if (message.includes('INVALID_ROOM_NAME')) return new Error('Use a room name between 2 and 60 characters.')
  if (message.includes('INVALID_ROOM_SETTINGS')) return new Error('One or more room settings are outside the allowed range.')
  return new Error('That action could not be completed. Check your connection and try again.')
}

async function getClient() {
  const client = await getSupabaseClient()
  if (!client) throw new Error('Supabase is not configured. Refresh the page and try again.')
  return client
}

export async function getPublishedPools(format: AuctionFormat): Promise<PublishedPool[]> {
  const client = await getClient()
  const { data, error } = await client
    .from('player_pools')
    .select('id, name, season_label')
    .eq('format', format)
    .eq('status', 'published')
    .order('name')
  if (error) throw friendlyError(error)
  return data
}

export async function createRoom(input: {
  name: string
  format: AuctionFormat
  settings: Record<string, Json>
}): Promise<{ id: string; room_code: string }> {
  const client = await getClient()
  const { data, error } = await client.rpc('create_room', {
    p_name: input.name,
    p_format: input.format,
    p_settings: input.settings,
  })
  if (error) throw friendlyError(error)
  return readRoomResult(data)
}

export async function joinRoom(roomCode: string, displayName: string): Promise<{ id: string; room_code: string }> {
  const client = await getClient()
  const safeName = displayName.trim().replace(/\s+/g, ' ')
  if (safeName.length < 2 || safeName.length > 30 || /[\u0000-\u001f\u007f]/.test(safeName)) {
    throw new Error('Choose a display name between 2 and 30 characters.')
  }
  const { data: sessionResult, error: sessionError } = await client.auth.getSession()
  if (sessionError) throw new Error('Your room session could not be restored. Refresh and try again.')
  if (!sessionResult.session) {
    const { error: guestError } = await client.auth.signInAnonymously({
      options: { data: { display_name: safeName, full_name: safeName, name: safeName } },
    })
    if (guestError) {
      if (/anonymous.*disabled|disabled.*anonymous/i.test(guestError.message)) {
        throw new Error('Guest joining is not enabled for this project yet. Ask the host to enable anonymous sign-ins in Supabase Auth.')
      }
      throw new Error('A guest session could not be started. Please try again in a moment.')
    }
  }
  const { data, error } = await client.rpc('join_room', { p_room_code: roomCode, p_display_name: safeName })
  if (error) throw friendlyError(error)
  return readRoomResult(data)
}

export async function getRoomSnapshot(roomCode: string): Promise<RoomSnapshot> {
  const client = await getClient()
  const { data, error } = await client.rpc('get_room_snapshot', { p_room_code: roomCode })
  if (error) throw friendlyError(error)
  if (!isRecord(data)) throw new Error('The room information could not be read. Refresh and try again.')
  if (typeof data.id !== 'string' || !Array.isArray(data.teams) || !Array.isArray(data.members) || !isRecord(data.settings)) {
    throw new Error('The room information is incomplete. Refresh and try again.')
  }
  const teams: RoomTeam[] = data.teams.map((team: unknown) => {
    if (!isRecord(team)) throw new Error('The franchise list could not be read.')
    return {
      id: requireString(team.id, 'franchise ID'),
      franchise_id: requireString(team.franchise_id, 'franchise ID'),
      franchise_name: requireString(team.franchise_name, 'franchise name'),
      short_name: requireString(team.short_name, 'franchise abbreviation'),
      manager_user_id: typeof team.manager_user_id === 'string' ? team.manager_user_id : null,
      manager_name: typeof team.manager_name === 'string' ? team.manager_name : null,
      manager_avatar_url: typeof team.manager_avatar_url === 'string' ? team.manager_avatar_url : null,
      purse_initial_lakh: requireNumber(team.purse_initial_lakh, 'starting purse'),
      purse_remaining_lakh: requireNumber(team.purse_remaining_lakh, 'remaining purse'),
    }
  })
  const members: RoomMember[] = data.members.map((member: unknown) => {
    if (!isRecord(member) || typeof member.is_ready !== 'boolean') throw new Error('The manager list could not be read.')
    const memberRole = member.member_role === 'host' ? 'host' : member.member_role === 'manager' ? 'manager' : null
    if (!memberRole) throw new Error('The room contains an unsupported member role.')
    return {
      user_id: requireString(member.user_id, 'manager ID'),
      member_role: memberRole,
      is_ready: member.is_ready,
      display_name: requireString(member.display_name, 'display name'),
      avatar_url: typeof member.avatar_url === 'string' ? member.avatar_url : null,
      joined_at: requireString(member.joined_at, 'join date'),
    }
  })
  return {
    id: requireString(data.id, 'room ID'),
    room_code: requireString(data.room_code, 'room code'),
    name: requireString(data.name, 'room name'),
    format: readFormat(data.format),
    status: readRoomStatus(data.status),
    is_locked: data.is_locked === true,
    settings: data.settings as Record<string, Json>,
    state_version: requireNumber(data.state_version, 'room version'),
    host_user_id: requireString(data.host_user_id, 'host ID'),
    teams,
    members,
    current_user_id: requireString(data.current_user_id, 'current manager ID'),
  }
}

export async function getMyRooms(): Promise<RoomSummary[]> {
  const client = await getClient()
  const { data, error } = await client.rpc('list_my_rooms')
  if (error) throw friendlyError(error)
  if (!Array.isArray(data)) throw new Error('Your room list could not be read. Refresh and try again.')
  return data.map((value: unknown) => {
    if (!isRecord(value)) throw new Error('Your room list could not be read.')
    return {
      id: requireString(value.id, 'room ID'),
      room_code: requireString(value.room_code, 'room code'),
      name: requireString(value.name, 'room name'),
      format: readFormat(value.format),
      status: readRoomStatus(value.status),
      is_locked: value.is_locked === true,
      created_at: requireString(value.created_at, 'creation date'),
      is_host: value.is_host === true,
      my_franchise: typeof value.my_franchise === 'string' ? value.my_franchise : null,
      manager_count: requireNumber(value.manager_count, 'manager count'),
    }
  })
}

export async function runRoomAction(action: 'claim_franchise' | 'release_franchise' | 'set_ready' | 'set_room_locked' | 'remove_room_member' | 'leave_room' | 'cancel_room', args: Record<string, string | boolean>) {
  const client = await getClient()
  const result = await client.rpc(action, args as never)
  if (result.error) throw friendlyError(result.error)
  return result.data
}

export function formatPurse(lakh: number): string {
  if (lakh >= 100) return `₹${new Intl.NumberFormat('en-IN', { maximumFractionDigits: 2 }).format(lakh / 100)} Cr`
  return `₹${new Intl.NumberFormat('en-IN').format(lakh)} L`
}

export function formatAuctionFormat(format: AuctionFormat): string {
  return format === 'mini' ? 'Mini auction' : format === 'legends' ? 'Legends auction' : 'Mega auction'
}
