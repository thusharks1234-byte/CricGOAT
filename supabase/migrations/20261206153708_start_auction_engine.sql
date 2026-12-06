-- Server-authoritative auction start, bidding and lot settlement.

create table public.auction_lots (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  player_id uuid not null references public.players (id) on delete restrict,
  sequence integer not null check (sequence > 0),
  status text not null default 'queued' check (status in ('queued', 'live', 'sold', 'unsold')),
  base_price_lakh integer not null check (base_price_lakh >= 0),
  current_price_lakh integer not null default 0 check (current_price_lakh >= 0),
  leading_team_id uuid,
  started_at timestamptz,
  ends_at timestamptz,
  max_ends_at timestamptz,
  sold_to_team_id uuid,
  sold_price_lakh integer check (sold_price_lakh is null or sold_price_lakh >= 0),
  settled_at timestamptz,
  created_at timestamptz not null default now(),
  unique (room_id, sequence),
  unique (id, room_id),
  foreign key (leading_team_id, room_id) references public.room_teams (id, room_id) on delete cascade,
  foreign key (sold_to_team_id, room_id) references public.room_teams (id, room_id) on delete cascade,
  check ((status = 'live') = (ends_at is not null)),
  check (status <> 'sold' or (sold_to_team_id is not null and sold_price_lakh is not null and settled_at is not null))
);
create unique index auction_lots_one_live_per_room_idx on public.auction_lots (room_id) where status = 'live';
create index auction_lots_queue_idx on public.auction_lots (room_id, sequence) where status = 'queued';

create table public.auction_bids (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  lot_id uuid not null,
  user_id uuid not null references auth.users (id) on delete restrict,
  team_id uuid not null,
  amount_lakh integer not null check (amount_lakh >= 0),
  client_request_id uuid not null,
  accepted_at timestamptz not null default now(),
  unique (room_id, user_id, client_request_id),
  foreign key (lot_id, room_id) references public.auction_lots (id, room_id) on delete cascade,
  foreign key (team_id, room_id) references public.room_teams (id, room_id) on delete cascade
);
create index auction_bids_room_time_idx on public.auction_bids (room_id, accepted_at desc);
create index auction_bids_lot_time_idx on public.auction_bids (lot_id, accepted_at desc);

create table public.team_squad_players (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  room_team_id uuid not null,
  player_id uuid not null references public.players (id) on delete restrict,
  lot_id uuid not null,
  price_lakh integer not null check (price_lakh >= 0),
  acquired_at timestamptz not null default now(),
  unique (room_id, player_id),
  unique (lot_id),
  foreign key (room_team_id, room_id) references public.room_teams (id, room_id) on delete cascade,
  foreign key (lot_id, room_id) references public.auction_lots (id, room_id) on delete cascade
);
create index team_squad_players_team_idx on public.team_squad_players (room_team_id, acquired_at);

create table public.auction_events (
  id bigint generated always as identity primary key,
  room_id uuid not null references public.rooms (id) on delete cascade,
  state_version bigint not null check (state_version > 0),
  actor_user_id uuid references auth.users (id) on delete set null,
  event_type text not null check (event_type in ('auction_started', 'bid_placed', 'lot_sold', 'lot_unsold', 'auction_completed')),
  payload jsonb not null default '{}'::jsonb check (jsonb_typeof(payload) = 'object'),
  created_at timestamptz not null default now(),
  unique (room_id, state_version)
);
create index auction_events_room_recent_idx on public.auction_events (room_id, id desc);

alter table public.auction_lots enable row level security;
alter table public.auction_bids enable row level security;
alter table public.team_squad_players enable row level security;
alter table public.auction_events enable row level security;
revoke all on public.auction_lots, public.auction_bids, public.team_squad_players, public.auction_events from anon, authenticated;

create function public.start_auction(p_room_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  actor_id uuid := (select auth.uid());
  target public.rooms%rowtype;
  pool_uuid uuid;
  player_total integer;
  next_version bigint;
  first_lot public.auction_lots%rowtype;
  timer_seconds integer;
  max_extension integer;
begin
  if actor_id is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  select room.* into target from public.rooms room where room.id = p_room_id for update;
  if not found then raise exception 'ROOM_NOT_AVAILABLE' using errcode = 'P0001'; end if;
  if target.host_user_id <> actor_id then raise exception 'AUCTION_HOST_ONLY' using errcode = '42501'; end if;
  if target.status in ('live', 'paused', 'completed') then
    return jsonb_build_object('room_code', target.room_code, 'status', target.status);
  end if;
  if target.status <> 'waiting' then raise exception 'ROOM_NOT_AVAILABLE' using errcode = 'P0001'; end if;

  if (select count(*) from public.room_teams team
      where team.room_id = target.id and team.manager_user_id is not null) < 2
    or exists (
      select 1 from public.room_teams team
      left join public.room_members member
        on member.room_id = team.room_id and member.user_id = team.manager_user_id
      where team.room_id = target.id and team.manager_user_id is not null
        and (member.user_id is null or member.is_ready is not true)
    ) then
    raise exception 'AUCTION_NOT_READY' using errcode = 'P0001';
  end if;

  begin
    pool_uuid := nullif(target.settings ->> 'pool_id', '')::uuid;
  exception when invalid_text_representation then
    raise exception 'AUCTION_POOL_REQUIRED' using errcode = 'P0001';
  end;
  if pool_uuid is null or not exists (
    select 1 from public.player_pools pool
    where pool.id = pool_uuid and pool.status = 'published' and pool.format = target.format
  ) then
    raise exception 'AUCTION_POOL_REQUIRED' using errcode = 'P0001';
  end if;

  if exists (select 1 from public.auction_lots lot where lot.room_id = target.id) then
    raise exception 'AUCTION_ALREADY_INITIALIZED' using errcode = 'P0001';
  end if;
  if exists (
    select 1 from public.player_pool_players membership
    join public.players player on player.id = membership.player_id
    where membership.pool_id = pool_uuid and player.is_active
      and (membership.base_price_lakh is null or membership.base_price_lakh < 0
        or nullif(btrim(player.role), '') is null or nullif(btrim(player.country), '') is null)
  ) then
    raise exception 'AUCTION_POOL_INVALID' using errcode = 'P0001';
  end if;

  timer_seconds := greatest(10, least(90, coalesce((target.settings ->> 'lot_timer_seconds')::integer, 20)));
  max_extension := greatest(0, least(120, coalesce((target.settings ->> 'max_timer_extension_seconds')::integer, 30)));
  insert into public.auction_lots (room_id, player_id, sequence, base_price_lakh)
  select target.id, player.id,
    row_number() over (order by coalesce(membership.category, 'ZZZ'), membership.order_hint nulls last, player.id)::integer,
    membership.base_price_lakh
  from public.player_pool_players membership
  join public.players player on player.id = membership.player_id
  where membership.pool_id = pool_uuid and player.is_active;
  get diagnostics player_total = row_count;
  if player_total < 1 then raise exception 'AUCTION_POOL_EMPTY' using errcode = 'P0001'; end if;

  update public.auction_lots lot
  set status = 'live', started_at = clock_timestamp(),
      ends_at = clock_timestamp() + make_interval(secs => timer_seconds),
      max_ends_at = clock_timestamp() + make_interval(secs => timer_seconds + max_extension)
  where lot.room_id = target.id and lot.sequence = 1
  returning lot.* into first_lot;
  update public.rooms room
  set status = 'live', updated_at = now(), state_version = room.state_version + 1
  where room.id = target.id returning room.state_version into next_version;
  insert into public.auction_events (room_id, state_version, actor_user_id, event_type, payload)
  values (target.id, next_version, actor_id, 'auction_started',
    jsonb_build_object('player_total', player_total, 'active_manager_count',
      (select count(*) from public.room_teams team where team.room_id = target.id and team.manager_user_id is not null)));
  perform realtime.send(jsonb_build_object('room_id', target.id), 'auction_changed', 'room:' || target.id::text, true);
  perform realtime.send(jsonb_build_object('room_id', target.id), 'lobby_changed', 'room:' || target.id::text, true);
  return jsonb_build_object('room_code', target.room_code, 'status', 'live', 'current_lot_id', first_lot.id);
end;
$$;

create function public.get_auction_snapshot(p_room_code text)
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

create function public.place_bid(p_room_code text, p_amount_lakh integer, p_client_request_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  actor_id uuid := (select auth.uid());
  normalized text := upper(regexp_replace(coalesce(p_room_code, ''), '[^A-Za-z0-9]', '', 'g'));
  target public.rooms%rowtype;
  lot public.auction_lots%rowtype;
  bidder_team public.room_teams%rowtype;
  required_amount integer;
  minimum_price integer;
  minimum_squad integer;
  maximum_squad integer;
  overseas_max integer;
  next_version bigint;
  current_time timestamptz := clock_timestamp();
begin
  if actor_id is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  if p_client_request_id is null then raise exception 'BID_REQUEST_ID_REQUIRED' using errcode = '22023'; end if;
  if left(normalized, 2) = 'CG' then normalized := substr(normalized, 3); end if;
  select room.* into target from public.rooms room where room.room_code = 'CG-' || normalized for update;
  if not found or not private.is_room_member(target.id) then raise exception 'ROOM_NOT_AVAILABLE' using errcode = '42501'; end if;
  if exists (select 1 from public.auction_bids bid where bid.room_id = target.id and bid.user_id = actor_id and bid.client_request_id = p_client_request_id) then
    return jsonb_build_object('accepted', true, 'idempotent', true, 'status', target.status);
  end if;
  if target.status <> 'live' then raise exception 'AUCTION_NOT_LIVE' using errcode = 'P0001'; end if;
  select lot.* into lot from public.auction_lots lot where lot.room_id = target.id and lot.status = 'live' for update;
  if not found then raise exception 'NO_LIVE_LOT' using errcode = 'P0001'; end if;
  if lot.ends_at <= current_time then raise exception 'BID_TOO_LATE' using errcode = 'P0001'; end if;
  select team.* into bidder_team from public.room_teams team
  where team.room_id = target.id and team.manager_user_id = actor_id for update;
  if not found then raise exception 'FRANCHISE_REQUIRED' using errcode = '42501'; end if;
  if bidder_team.id = lot.leading_team_id then raise exception 'TEAM_ALREADY_LEADING' using errcode = 'P0001'; end if;
  required_amount := case when lot.leading_team_id is null then lot.base_price_lakh
    when lot.current_price_lakh < 100 then lot.current_price_lakh + 5
    when lot.current_price_lakh < 500 then lot.current_price_lakh + 10
    when lot.current_price_lakh < 1000 then lot.current_price_lakh + 25
    else lot.current_price_lakh + 50 end;
  if p_amount_lakh <> required_amount then raise exception 'BID_AMOUNT_CHANGED' using errcode = 'P0001'; end if;
  if bidder_team.squad_count >= coalesce((target.settings ->> 'max_squad_size')::integer, 25) then
    raise exception 'SQUAD_FULL' using errcode = 'P0001';
  end if;
  select coalesce(min(lot_row.base_price_lakh), 0) into minimum_price from public.auction_lots lot_row
  where lot_row.room_id = target.id and lot_row.status in ('queued', 'live');
  minimum_squad := greatest(0, coalesce((target.settings ->> 'min_squad_size')::integer, 0) - bidder_team.squad_count - 1);
  if bidder_team.purse_remaining_lakh - p_amount_lakh < minimum_squad * minimum_price then
    raise exception 'PURSE_RESERVE_REQUIRED' using errcode = 'P0001';
  end if;
  overseas_max := coalesce((target.settings ->> 'max_overseas_players')::integer, 8);
  if (select lower(player.country) <> 'india' from public.players player where player.id = lot.player_id)
    and bidder_team.overseas_count >= overseas_max then
    raise exception 'OVERSEAS_LIMIT_REACHED' using errcode = 'P0001';
  end if;
  insert into public.auction_bids (room_id, lot_id, user_id, team_id, amount_lakh, client_request_id)
  values (target.id, lot.id, actor_id, bidder_team.id, p_amount_lakh, p_client_request_id);
  update public.auction_lots current_lot set current_price_lakh = p_amount_lakh, leading_team_id = bidder_team.id,
    ends_at = case
      when current_lot.ends_at - current_time <= make_interval(secs => coalesce((target.settings ->> 'late_bid_threshold_seconds')::integer, 3))
      then least(current_lot.ends_at + make_interval(secs => coalesce((target.settings ->> 'late_bid_extension_seconds')::integer, 5)), current_lot.max_ends_at)
      else current_lot.ends_at end
  where current_lot.id = lot.id;
  update public.rooms room set updated_at = now(), state_version = room.state_version + 1
  where room.id = target.id returning room.state_version into next_version;
  insert into public.auction_events (room_id, state_version, actor_user_id, event_type, payload)
  values (target.id, next_version, actor_id, 'bid_placed', jsonb_build_object('lot_id', lot.id, 'team_id', bidder_team.id, 'amount_lakh', p_amount_lakh));
  perform realtime.send(jsonb_build_object('room_id', target.id), 'auction_changed', 'room:' || target.id::text, true);
  return jsonb_build_object('accepted', true, 'amount_lakh', p_amount_lakh, 'state_version', next_version);
end;
$$;

create function public.settle_expired_lot(p_room_code text)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  actor_id uuid := (select auth.uid());
  normalized text := upper(regexp_replace(coalesce(p_room_code, ''), '[^A-Za-z0-9]', '', 'g'));
  target public.rooms%rowtype;
  lot public.auction_lots%rowtype;
  next_lot public.auction_lots%rowtype;
  next_version bigint;
  timer_seconds integer;
  max_extension integer;
  overseas boolean;
begin
  if actor_id is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  if left(normalized, 2) = 'CG' then normalized := substr(normalized, 3); end if;
  select room.* into target from public.rooms room where room.room_code = 'CG-' || normalized for update;
  if not found or not private.is_room_member(target.id) then raise exception 'ROOM_NOT_AVAILABLE' using errcode = '42501'; end if;
  if target.status = 'completed' then return jsonb_build_object('settled', false, 'status', 'completed'); end if;
  if target.status <> 'live' then raise exception 'AUCTION_NOT_LIVE' using errcode = 'P0001'; end if;
  select active.* into lot from public.auction_lots active where active.room_id = target.id and active.status = 'live' for update;
  if not found then raise exception 'NO_LIVE_LOT' using errcode = 'P0001'; end if;
  if lot.ends_at > clock_timestamp() then return jsonb_build_object('settled', false, 'ends_at', lot.ends_at); end if;

  if lot.leading_team_id is not null then
    select lower(player.country) <> 'india' into overseas from public.players player where player.id = lot.player_id;
    update public.room_teams team set purse_remaining_lakh = team.purse_remaining_lakh - lot.current_price_lakh,
      spent_lakh = team.spent_lakh + lot.current_price_lakh,
      squad_count = team.squad_count + 1,
      overseas_count = team.overseas_count + case when overseas then 1 else 0 end
    where team.id = lot.leading_team_id and team.room_id = target.id;
    insert into public.team_squad_players (room_id, room_team_id, player_id, lot_id, price_lakh)
    values (target.id, lot.leading_team_id, lot.player_id, lot.id, lot.current_price_lakh);
    update public.auction_lots settled set status = 'sold', sold_to_team_id = lot.leading_team_id,
      sold_price_lakh = lot.current_price_lakh, settled_at = now(), ends_at = null
    where settled.id = lot.id;
  else
    update public.auction_lots settled set status = 'unsold', settled_at = now(), ends_at = null
    where settled.id = lot.id;
  end if;

  select queued.* into next_lot from public.auction_lots queued
  where queued.room_id = target.id and queued.status = 'queued' order by queued.sequence limit 1 for update;
  if found then
    timer_seconds := greatest(10, least(90, coalesce((target.settings ->> 'lot_timer_seconds')::integer, 20)));
    max_extension := greatest(0, least(120, coalesce((target.settings ->> 'max_timer_extension_seconds')::integer, 30)));
    update public.auction_lots active set status = 'live', started_at = clock_timestamp(),
      ends_at = clock_timestamp() + make_interval(secs => timer_seconds),
      max_ends_at = clock_timestamp() + make_interval(secs => timer_seconds + max_extension)
    where active.id = next_lot.id;
  else
    update public.rooms room set status = 'completed' where room.id = target.id;
  end if;
  update public.rooms room set updated_at = now(), state_version = room.state_version + 1
  where room.id = target.id returning room.state_version into next_version;
  insert into public.auction_events (room_id, state_version, actor_user_id, event_type, payload)
  values (target.id, next_version, actor_id,
    case when next_lot.id is null then 'auction_completed'
      when lot.leading_team_id is not null then 'lot_sold' else 'lot_unsold' end,
    jsonb_build_object('lot_id', lot.id, 'player_id', lot.player_id, 'team_id', lot.leading_team_id,
      'price_lakh', case when lot.leading_team_id is not null then lot.current_price_lakh else null end));
  perform realtime.send(jsonb_build_object('room_id', target.id), 'auction_changed', 'room:' || target.id::text, true);
  return jsonb_build_object('settled', true, 'status', case when next_lot.id is null then 'completed' else 'live' end);
end;
$$;

revoke all on function public.start_auction(uuid) from public, anon;
revoke all on function public.get_auction_snapshot(text) from public, anon;
revoke all on function public.place_bid(text, integer, uuid) from public, anon;
revoke all on function public.settle_expired_lot(text) from public, anon;
grant execute on function public.start_auction(uuid) to authenticated;
grant execute on function public.get_auction_snapshot(text) to authenticated;
grant execute on function public.place_bid(text, integer, uuid) to authenticated;
grant execute on function public.settle_expired_lot(text) to authenticated;
