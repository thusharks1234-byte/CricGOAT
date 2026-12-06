-- Host-owned live controls. The room row lock serializes these updates with bids
-- and lot settlement so the auction clock cannot move during an accepted bid.

alter table public.rooms
  add column pause_started_at timestamptz,
  add column paused_remaining_seconds integer
    check (paused_remaining_seconds is null or paused_remaining_seconds between 0 and 210);

alter table public.auction_events drop constraint auction_events_event_type_check;
alter table public.auction_events add constraint auction_events_event_type_check
  check (event_type in ('auction_started', 'bid_placed', 'lot_sold', 'lot_unsold', 'auction_completed', 'auction_paused', 'auction_resumed', 'auction_timer_changed'));

create function public.set_auction_paused(p_room_code text, p_paused boolean)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  actor_id uuid := (select auth.uid());
  normalized text := upper(regexp_replace(coalesce(p_room_code, ''), '[^A-Za-z0-9]', '', 'g'));
  target public.rooms%rowtype;
  lot public.auction_lots%rowtype;
  next_version bigint;
  remaining integer;
  timer_seconds integer;
  max_extension integer;
  pause_duration interval;
begin
  if actor_id is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  if p_paused is null then raise exception 'INVALID_AUCTION_CONTROL' using errcode = '22023'; end if;
  if left(normalized, 2) = 'CG' then normalized := substr(normalized, 3); end if;

  select room.* into target from public.rooms room where room.room_code = 'CG-' || normalized for update;
  if not found or not private.is_room_member(target.id) then
    raise exception 'ROOM_NOT_AVAILABLE' using errcode = '42501';
  end if;
  if target.host_user_id <> actor_id then raise exception 'AUCTION_HOST_ONLY' using errcode = '42501'; end if;
  if p_paused and target.status <> 'live' then raise exception 'AUCTION_NOT_LIVE' using errcode = 'P0001'; end if;
  if not p_paused and target.status <> 'paused' then raise exception 'AUCTION_NOT_PAUSED' using errcode = 'P0001'; end if;

  select active.* into lot from public.auction_lots active
  where active.room_id = target.id and active.status = 'live' for update;
  if not found then raise exception 'NO_LIVE_LOT' using errcode = 'P0001'; end if;

  if p_paused then
    remaining := greatest(0, least(210, ceil(extract(epoch from (lot.ends_at - clock_timestamp())))::integer));
    update public.rooms room set status = 'paused', pause_started_at = clock_timestamp(),
      paused_remaining_seconds = remaining, updated_at = now(), state_version = room.state_version + 1
    where room.id = target.id returning room.state_version into next_version;
  else
    remaining := coalesce(target.paused_remaining_seconds, 0);
    pause_duration := greatest(interval '0 seconds', clock_timestamp() - coalesce(target.pause_started_at, clock_timestamp()));
    timer_seconds := greatest(10, least(90, coalesce((target.settings ->> 'lot_timer_seconds')::integer, 20)));
    max_extension := greatest(0, least(120, coalesce((target.settings ->> 'max_timer_extension_seconds')::integer, 30)));
    update public.auction_lots active set ends_at = clock_timestamp() + make_interval(secs => remaining),
      max_ends_at = clock_timestamp() + make_interval(secs => remaining + max_extension)
    where active.id = lot.id;
    update public.rooms room set status = 'live', pause_started_at = null,
      paused_remaining_seconds = null, updated_at = now(), state_version = room.state_version + 1
    where room.id = target.id returning room.state_version into next_version;
  end if;

  insert into public.auction_events (room_id, state_version, actor_user_id, event_type, payload)
  values (target.id, next_version, actor_id,
    case when p_paused then 'auction_paused' else 'auction_resumed' end,
    jsonb_build_object('lot_id', lot.id, 'seconds_remaining', remaining));
  perform realtime.send(jsonb_build_object('room_id', target.id), 'auction_changed', 'room:' || target.id::text, true);
  perform realtime.send(jsonb_build_object('room_id', target.id), 'lobby_changed', 'room:' || target.id::text, true);
  return jsonb_build_object('status', case when p_paused then 'paused' else 'live' end,
    'seconds_remaining', remaining, 'state_version', next_version);
end;
$$;

create function public.set_auction_timer(p_room_code text, p_seconds integer)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  actor_id uuid := (select auth.uid());
  normalized text := upper(regexp_replace(coalesce(p_room_code, ''), '[^A-Za-z0-9]', '', 'g'));
  target public.rooms%rowtype;
  lot public.auction_lots%rowtype;
  next_version bigint;
  max_extension integer;
begin
  if actor_id is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  if p_seconds is null or p_seconds not between 10 and 90 then
    raise exception 'INVALID_AUCTION_TIMER' using errcode = '22023';
  end if;
  if left(normalized, 2) = 'CG' then normalized := substr(normalized, 3); end if;

  select room.* into target from public.rooms room where room.room_code = 'CG-' || normalized for update;
  if not found or not private.is_room_member(target.id) then
    raise exception 'ROOM_NOT_AVAILABLE' using errcode = '42501';
  end if;
  if target.host_user_id <> actor_id then raise exception 'AUCTION_HOST_ONLY' using errcode = '42501'; end if;
  if target.status not in ('live', 'paused') then raise exception 'AUCTION_NOT_LIVE' using errcode = 'P0001'; end if;

  select active.* into lot from public.auction_lots active
  where active.room_id = target.id and active.status = 'live' for update;
  if not found then raise exception 'NO_LIVE_LOT' using errcode = 'P0001'; end if;
  max_extension := greatest(0, least(120, coalesce((target.settings ->> 'max_timer_extension_seconds')::integer, 30)));

  if target.status = 'paused' then
    update public.rooms room set settings = jsonb_set(room.settings, '{lot_timer_seconds}', to_jsonb(p_seconds), true),
      paused_remaining_seconds = p_seconds, updated_at = now(), state_version = room.state_version + 1
    where room.id = target.id returning room.state_version into next_version;
  else
    update public.auction_lots active set ends_at = clock_timestamp() + make_interval(secs => p_seconds),
      max_ends_at = clock_timestamp() + make_interval(secs => p_seconds + max_extension)
    where active.id = lot.id;
    update public.rooms room set settings = jsonb_set(room.settings, '{lot_timer_seconds}', to_jsonb(p_seconds), true),
      updated_at = now(), state_version = room.state_version + 1
    where room.id = target.id returning room.state_version into next_version;
  end if;

  insert into public.auction_events (room_id, state_version, actor_user_id, event_type, payload)
  values (target.id, next_version, actor_id, 'auction_timer_changed',
    jsonb_build_object('lot_id', lot.id, 'seconds', p_seconds));
  perform realtime.send(jsonb_build_object('room_id', target.id), 'auction_changed', 'room:' || target.id::text, true);
  return jsonb_build_object('status', target.status, 'seconds', p_seconds, 'state_version', next_version);
end;
$$;

create or replace function public.get_auction_snapshot(p_room_code text)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  actor_id uuid := (select auth.uid());
  normalized text := upper(regexp_replace(coalesce(p_room_code, ''), '[^A-Za-z0-9]', '', 'g'));
  target public.rooms%rowtype;
begin
  if actor_id is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  if left(normalized, 2) = 'CG' then normalized := substr(normalized, 3); end if;
  select room.* into target from public.rooms room where room.room_code = 'CG-' || normalized;
  if not found or not private.is_room_member(target.id) then
    raise exception 'ROOM_NOT_AVAILABLE' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'id', target.id, 'room_code', target.room_code, 'name', target.name, 'format', target.format,
    'status', target.status, 'settings', target.settings, 'state_version', target.state_version,
    'host_user_id', target.host_user_id, 'current_user_id', actor_id,
    'paused_remaining_seconds', target.paused_remaining_seconds,
    'your_team_id', (select team.id from public.room_teams team where team.room_id = target.id and team.manager_user_id = actor_id),
    'total_lots', (select count(*) from public.auction_lots lot where lot.room_id = target.id),
    'finished_lots', (select count(*) from public.auction_lots lot where lot.room_id = target.id and lot.status in ('sold', 'unsold')),
    'sold_lots', (select count(*) from public.auction_lots lot where lot.room_id = target.id and lot.status = 'sold'),
    'teams', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', team.id, 'short_name', franchise.short_name, 'franchise_name', franchise.name,
        'manager_user_id', team.manager_user_id, 'manager_name', member.display_name,
        'purse_remaining_lakh', team.purse_remaining_lakh,
        'squad_count', team.squad_count, 'overseas_count', team.overseas_count
      ) order by franchise.short_name)
      from public.room_teams team
      join public.franchises franchise on franchise.id = team.franchise_id
      left join public.room_members member on member.room_id = team.room_id and member.user_id = team.manager_user_id
      where team.room_id = target.id
    ), '[]'::jsonb),
    'current_lot', (
      select jsonb_build_object(
        'id', lot.id, 'sequence', lot.sequence, 'status', lot.status,
        'player_id', player.id, 'player_name', player.name, 'country', player.country,
        'role', player.role, 'image_url', player.image_url, 'category', membership.category,
        'base_price_lakh', lot.base_price_lakh, 'current_price_lakh', lot.current_price_lakh,
        'leading_team_id', lot.leading_team_id, 'leading_team_name', leading_franchise.short_name,
        'started_at', lot.started_at, 'ends_at', lot.ends_at,
        'next_bid_lakh', case when lot.leading_team_id is null then lot.base_price_lakh
          when lot.current_price_lakh < 100 then lot.current_price_lakh + 5
          when lot.current_price_lakh < 500 then lot.current_price_lakh + 10
          when lot.current_price_lakh < 1000 then lot.current_price_lakh + 25
          else lot.current_price_lakh + 50 end,
        'bids', coalesce((
          select jsonb_agg(jsonb_build_object(
            'id', recent.id, 'amount_lakh', recent.amount_lakh, 'accepted_at', recent.accepted_at,
            'display_name', coalesce(recent.display_name, 'Manager'), 'team_name', recent.short_name
          ) order by recent.accepted_at desc)
          from (
            select bid.id, bid.amount_lakh, bid.accepted_at, member.display_name, franchise.short_name
            from public.auction_bids bid
            join public.room_teams team on team.id = bid.team_id and team.room_id = bid.room_id
            join public.franchises franchise on franchise.id = team.franchise_id
            left join public.room_members member on member.room_id = bid.room_id and member.user_id = bid.user_id
            where bid.lot_id = lot.id order by bid.accepted_at desc limit 12
          ) recent
        ), '[]'::jsonb)
      )
      from public.auction_lots lot
      join public.players player on player.id = lot.player_id
      join public.player_pool_players membership on membership.player_id = player.id and membership.pool_id = (target.settings ->> 'pool_id')::uuid
      left join public.room_teams leader_team on leader_team.id = lot.leading_team_id and leader_team.room_id = lot.room_id
      left join public.franchises leading_franchise on leading_franchise.id = leader_team.franchise_id
      where lot.room_id = target.id and lot.status = 'live'
    )
  );
end;
$$;

revoke all on function public.set_auction_paused(text, boolean) from public, anon;
revoke all on function public.set_auction_timer(text, integer) from public, anon;
grant execute on function public.set_auction_paused(text, boolean) to authenticated;
grant execute on function public.set_auction_timer(text, integer) to authenticated;
revoke all on function public.get_auction_snapshot(text) from public, anon;
grant execute on function public.get_auction_snapshot(text) to authenticated;
