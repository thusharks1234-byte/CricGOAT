-- CricGOAT Phase 2: authenticated private rooms and franchise lobby.
-- Exposed room tables are read-only; checked RPCs own every mutation.

create table public.rooms (
  id uuid primary key default gen_random_uuid(),
  room_code text not null unique check (room_code ~ '^CG-[A-HJ-NP-Z2-9]{10}$'),
  host_user_id uuid not null references auth.users (id) on delete restrict,
  name text not null check (char_length(btrim(name)) between 2 and 60),
  format text not null check (format in ('mega', 'mini', 'legends')),
  status text not null default 'waiting' check (status in ('waiting', 'live', 'paused', 'completed', 'cancelled')),
  is_locked boolean not null default false,
  settings jsonb not null default '{}'::jsonb check (jsonb_typeof(settings) = 'object'),
  state_version bigint not null default 1 check (state_version > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index rooms_host_created_idx on public.rooms (host_user_id, created_at desc);
create index rooms_waiting_idx on public.rooms (created_at desc) where status = 'waiting';

create table public.room_members (
  room_id uuid not null references public.rooms (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  member_role text not null default 'manager' check (member_role in ('host', 'manager')),
  is_ready boolean not null default false,
  joined_at timestamptz not null default now(),
  primary key (room_id, user_id)
);
create index room_members_user_idx on public.room_members (user_id, joined_at desc);

create table public.room_teams (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  franchise_id uuid not null references public.franchises (id) on delete restrict,
  manager_user_id uuid references auth.users (id) on delete set null,
  purse_initial_lakh integer not null check (purse_initial_lakh > 0),
  purse_remaining_lakh integer not null check (purse_remaining_lakh between 0 and purse_initial_lakh),
  spent_lakh integer not null default 0 check (spent_lakh >= 0),
  squad_count integer not null default 0 check (squad_count >= 0),
  overseas_count integer not null default 0 check (overseas_count >= 0),
  created_at timestamptz not null default now(),
  unique (room_id, franchise_id),
  unique (id, room_id)
);
create unique index room_teams_manager_unique_idx
  on public.room_teams (room_id, manager_user_id) where manager_user_id is not null;
create index room_teams_room_idx on public.room_teams (room_id);

create table public.room_bans (
  room_id uuid not null references public.rooms (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  banned_by uuid not null references auth.users (id) on delete restrict,
  reason text check (reason is null or char_length(reason) <= 240),
  created_at timestamptz not null default now(),
  primary key (room_id, user_id)
);
create table public.room_join_attempts (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  code_fingerprint text not null check (code_fingerprint ~ '^[a-f0-9]{32}$'),
  succeeded boolean not null default false,
  attempted_at timestamptz not null default now()
);
create index room_join_attempts_rate_idx on public.room_join_attempts (user_id, attempted_at desc);
alter table public.room_join_attempts enable row level security;
alter table public.room_bans enable row level security;
revoke all on public.room_join_attempts, public.room_bans from anon, authenticated;

create function private.is_room_member(p_room_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.room_members member
    where member.room_id = p_room_id and member.user_id = (select auth.uid())
  );
$$;
revoke all on function private.is_room_member(uuid) from public, anon;
grant execute on function private.is_room_member(uuid) to authenticated;
grant usage on schema private to authenticated;

create function private.broadcast_lobby_change()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  affected_room_id uuid;
  next_version bigint;
begin
  if tg_op = 'DELETE' then affected_room_id := old.room_id;
  else affected_room_id := new.room_id; end if;
  update public.rooms
  set state_version = state_version + 1, updated_at = now()
  where id = affected_room_id
  returning state_version into next_version;
  if next_version is not null then
    perform realtime.send(
      jsonb_build_object('room_id', affected_room_id, 'state_version', next_version),
      'lobby_changed', 'room:' || affected_room_id::text, true
    );
  end if;
  if tg_op = 'DELETE' then return old; else return new; end if;
end;
$$;
revoke all on function private.broadcast_lobby_change() from public, anon, authenticated;
create trigger room_members_broadcast_lobby after insert or update or delete on public.room_members
for each row execute function private.broadcast_lobby_change();
create trigger room_teams_broadcast_lobby after insert or update or delete on public.room_teams
for each row execute function private.broadcast_lobby_change();

alter table public.rooms enable row level security;
alter table public.room_members enable row level security;
alter table public.room_teams enable row level security;
revoke all on public.rooms, public.room_members, public.room_teams from anon, authenticated;
grant select on public.rooms, public.room_members, public.room_teams to authenticated;
create policy "rooms_read_members" on public.rooms for select to authenticated
using (private.is_room_member(id));
create policy "room_members_read_members" on public.room_members for select to authenticated
using (private.is_room_member(room_id));
create policy "room_teams_read_members" on public.room_teams for select to authenticated
using (private.is_room_member(room_id));
create policy "profiles_read_room_mates" on public.profiles for select to authenticated
using (
  exists (
    select 1 from public.room_members own_member
    join public.room_members other_member on other_member.room_id = own_member.room_id
    where own_member.user_id = (select auth.uid()) and other_member.user_id = profiles.id
  )
);

create policy "room_member_private_channel_read" on realtime.messages for select to authenticated
using (
  realtime.messages.extension in ('broadcast', 'presence')
  and case when realtime.topic() ~ '^room:[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
    then private.is_room_member((split_part(realtime.topic(), ':', 2))::uuid) else false end
);
create policy "room_member_private_channel_write" on realtime.messages for insert to authenticated
with check (
  realtime.messages.extension in ('broadcast', 'presence')
  and case when realtime.topic() ~ '^room:[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
    then private.is_room_member((split_part(realtime.topic(), ':', 2))::uuid) else false end
);

create function public.create_room(p_name text, p_format text, p_settings jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  actor_id uuid := (select auth.uid());
  safe_name text := btrim(coalesce(p_name, ''));
  team_count integer;
  purse_lakh integer;
  squad_min integer;
  squad_max integer;
  overseas_max integer;
  lot_seconds integer;
  late_threshold integer;
  late_extension integer;
  max_extension integer;
  room_id uuid;
  generated_code text;
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  random_bytes bytea;
  attempt integer := 0;
  franchise_row record;
begin
  if actor_id is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  if char_length(safe_name) not between 2 and 60 or safe_name ~ '[[:cntrl:]]' then
    raise exception 'INVALID_ROOM_NAME' using errcode = '22023';
  end if;
  if p_format not in ('mega', 'mini', 'legends') then
    raise exception 'INVALID_AUCTION_FORMAT' using errcode = '22023';
  end if;
  if p_settings is null or jsonb_typeof(p_settings) <> 'object' then
    raise exception 'INVALID_ROOM_SETTINGS' using errcode = '22023';
  end if;

  team_count := coalesce(nullif(p_settings ->> 'teams_count', '')::integer, 10);
  purse_lakh := coalesce(nullif(p_settings ->> 'purse_lakh', '')::integer, 12000);
  squad_min := coalesce(nullif(p_settings ->> 'min_squad_size', '')::integer, 18);
  squad_max := coalesce(nullif(p_settings ->> 'max_squad_size', '')::integer, 25);
  overseas_max := coalesce(nullif(p_settings ->> 'max_overseas_players', '')::integer, 8);
  lot_seconds := coalesce(nullif(p_settings ->> 'lot_timer_seconds', '')::integer, 20);
  late_threshold := coalesce(nullif(p_settings ->> 'late_bid_threshold_seconds', '')::integer, 3);
  late_extension := coalesce(nullif(p_settings ->> 'late_bid_extension_seconds', '')::integer, 5);
  max_extension := coalesce(nullif(p_settings ->> 'max_timer_extension_seconds', '')::integer, 30);
  if team_count not between 2 and 10 or purse_lakh not between 100 and 1000000
    or squad_min not between 0 and 25 or squad_max not between 1 and 25
    or squad_min > squad_max or overseas_max not between 0 and squad_max
    or lot_seconds not between 10 and 90 or late_threshold not between 1 and lot_seconds - 1
    or late_extension not between 1 and 30 or max_extension not between late_extension and 120 then
    raise exception 'INVALID_ROOM_SETTINGS' using errcode = '22023';
  end if;

  loop
    attempt := attempt + 1;
    if attempt > 5 then raise exception 'ROOM_CODE_GENERATION_FAILED' using errcode = '40001'; end if;
    random_bytes := extensions.gen_random_bytes(10);
    generated_code := 'CG-';
    for i in 0..9 loop
      generated_code := generated_code || substr(alphabet, get_byte(random_bytes, i) + 1, 1);
    end loop;
    exit when not exists (
      select 1 from public.rooms room where room.room_code = generated_code
    );
  end loop;

  insert into public.rooms (room_code, host_user_id, name, format, settings)
  values (
    generated_code, actor_id, safe_name, p_format,
    jsonb_build_object(
      'teams_count', team_count, 'purse_lakh', purse_lakh,
      'min_squad_size', squad_min, 'max_squad_size', squad_max,
      'max_overseas_players', overseas_max, 'lot_timer_seconds', lot_seconds,
      'late_bid_threshold_seconds', late_threshold,
      'late_bid_extension_seconds', late_extension,
      'max_timer_extension_seconds', max_extension,
      'currency', 'INR', 'reauction_enabled', coalesce((p_settings ->> 'reauction_enabled')::boolean, true),
      'pool_id', nullif(p_settings ->> 'pool_id', '')
    )
  ) returning id into room_id;

  insert into public.room_members (room_id, user_id, member_role)
  values (room_id, actor_id, 'host');
  for franchise_row in
    select franchise.id from public.franchises franchise
    where franchise.is_active order by franchise.short_name limit team_count
  loop
    insert into public.room_teams (room_id, franchise_id, purse_initial_lakh, purse_remaining_lakh)
    values (room_id, franchise_row.id, purse_lakh, purse_lakh);
  end loop;
  if (select count(*) from public.room_teams team where team.room_id = create_room.room_id) <> team_count then
    raise exception 'FRANCHISE_CATALOG_UNAVAILABLE' using errcode = '55000';
  end if;
  return jsonb_build_object('id', room_id, 'room_code', generated_code);
end;
$$;

create function public.join_room(p_room_code text)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  actor_id uuid := (select auth.uid());
  normalized text := upper(regexp_replace(coalesce(p_room_code, ''), '[^A-Za-z0-9]', '', 'g'));
  clean_code text;
  target public.rooms%rowtype;
  recent_failures integer;
  room_team_count integer;
begin
  if actor_id is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  if left(normalized, 2) = 'CG' then normalized := substr(normalized, 3); end if;
  clean_code := 'CG-' || normalized;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('room-join:' || actor_id::text, 0));
  select count(*) into recent_failures from public.room_join_attempts attempt
  where attempt.user_id = actor_id and not attempt.succeeded
    and attempt.attempted_at > now() - interval '10 minutes';
  if recent_failures >= 8 then
    return jsonb_build_object('error', 'ROOM_NOT_AVAILABLE');
  end if;

  select room.* into target from public.rooms room where room.room_code = clean_code;
  if not found or target.status <> 'waiting' or target.is_locked
    or exists (select 1 from public.room_bans ban where ban.room_id = target.id and ban.user_id = actor_id) then
    insert into public.room_join_attempts (user_id, code_fingerprint, succeeded)
    values (actor_id, md5(clean_code), false);
    return jsonb_build_object('error', 'ROOM_NOT_AVAILABLE');
  end if;
  if exists (select 1 from public.room_members member where member.room_id = target.id and member.user_id = actor_id) then
    return jsonb_build_object('id', target.id, 'room_code', target.room_code);
  end if;
  select count(*) into room_team_count from public.room_teams team
  where team.room_id = target.id and team.manager_user_id is not null;
  if room_team_count >= (target.settings ->> 'teams_count')::integer
    or (select count(*) from public.room_members member where member.room_id = target.id)
       >= (target.settings ->> 'teams_count')::integer + 1 then
    insert into public.room_join_attempts (user_id, code_fingerprint, succeeded)
    values (actor_id, md5(clean_code), false);
    return jsonb_build_object('error', 'ROOM_NOT_AVAILABLE');
  end if;

  insert into public.room_members (room_id, user_id, member_role)
  values (target.id, actor_id, 'manager');
  insert into public.room_join_attempts (user_id, code_fingerprint, succeeded)
  values (actor_id, md5(clean_code), true);
  return jsonb_build_object('id', target.id, 'room_code', target.room_code);
end;
$$;

create function public.claim_franchise(p_room_id uuid, p_franchise_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  actor_id uuid := (select auth.uid());
  claimed_team public.room_teams%rowtype;
begin
  if actor_id is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  if not exists (select 1 from public.room_members member join public.rooms room on room.id = member.room_id
    where member.room_id = p_room_id and member.user_id = actor_id and room.status = 'waiting') then
    raise exception 'ROOM_MEMBERSHIP_REQUIRED' using errcode = '42501';
  end if;
  select * into claimed_team from public.room_teams team
  where team.room_id = p_room_id and team.franchise_id = p_franchise_id for update;
  if not found then raise exception 'FRANCHISE_NOT_AVAILABLE' using errcode = 'P0001'; end if;
  if claimed_team.manager_user_id = actor_id then
    return jsonb_build_object('room_team_id', claimed_team.id, 'franchise_id', p_franchise_id);
  end if;
  if claimed_team.manager_user_id is not null then raise exception 'FRANCHISE_ALREADY_CLAIMED' using errcode = 'P0001'; end if;
  if exists (select 1 from public.room_teams team where team.room_id = p_room_id and team.manager_user_id = actor_id) then
    raise exception 'FRANCHISE_ALREADY_CLAIMED_BY_YOU' using errcode = 'P0001';
  end if;
  update public.room_teams team set manager_user_id = actor_id
  where team.id = claimed_team.id returning * into claimed_team;
  update public.room_members member set is_ready = false
  where member.room_id = p_room_id and member.user_id = actor_id;
  return jsonb_build_object('room_team_id', claimed_team.id, 'franchise_id', p_franchise_id);
end;
$$;

create function public.release_franchise(p_room_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare actor_id uuid := (select auth.uid());
begin
  if actor_id is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  if not exists (select 1 from public.room_members member join public.rooms room on room.id = member.room_id
    where member.room_id = p_room_id and member.user_id = actor_id and room.status = 'waiting') then
    raise exception 'ROOM_MEMBERSHIP_REQUIRED' using errcode = '42501';
  end if;
  update public.room_teams team set manager_user_id = null
  where team.room_id = p_room_id and team.manager_user_id = actor_id;
  update public.room_members member set is_ready = false
  where member.room_id = p_room_id and member.user_id = actor_id;
end;
$$;

create function public.set_ready(p_room_id uuid, p_ready boolean)
returns void language plpgsql security definer set search_path = ''
as $$
declare actor_id uuid := (select auth.uid());
begin
  if actor_id is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  if not exists (select 1 from public.room_members member join public.rooms room on room.id = member.room_id
    where member.room_id = p_room_id and member.user_id = actor_id and room.status = 'waiting') then
    raise exception 'ROOM_MEMBERSHIP_REQUIRED' using errcode = '42501';
  end if;
  if p_ready and not exists (
    select 1 from public.room_teams team where team.room_id = p_room_id and team.manager_user_id = actor_id
  ) then raise exception 'CLAIM_FRANCHISE_FIRST' using errcode = 'P0001'; end if;
  update public.room_members member set is_ready = p_ready
  where member.room_id = p_room_id and member.user_id = actor_id;
end;
$$;

create function public.get_room_snapshot(p_room_code text)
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
    'status', target.status, 'is_locked', target.is_locked, 'settings', target.settings,
    'state_version', target.state_version, 'host_user_id', target.host_user_id,
    'teams', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', team.id, 'franchise_id', franchise.id, 'franchise_name', franchise.name,
        'short_name', franchise.short_name, 'manager_user_id', team.manager_user_id,
        'manager_name', profile.display_name, 'manager_avatar_url', profile.avatar_url,
        'purse_initial_lakh', team.purse_initial_lakh,
        'purse_remaining_lakh', team.purse_remaining_lakh
      ) order by franchise.short_name)
      from public.room_teams team
      join public.franchises franchise on franchise.id = team.franchise_id
      left join public.profiles profile on profile.id = team.manager_user_id
      where team.room_id = target.id
    ), '[]'::jsonb),
    'members', coalesce((
      select jsonb_agg(jsonb_build_object(
        'user_id', member.user_id, 'member_role', member.member_role,
        'is_ready', member.is_ready, 'display_name', profile.display_name,
        'avatar_url', profile.avatar_url, 'joined_at', member.joined_at
      ) order by member.joined_at)
      from public.room_members member
      join public.profiles profile on profile.id = member.user_id
      where member.room_id = target.id
    ), '[]'::jsonb),
    'current_user_id', actor_id
  );
end;
$$;

create function public.list_my_rooms()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare actor_id uuid := (select auth.uid());
begin
  if actor_id is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', room.id, 'room_code', room.room_code, 'name', room.name,
      'format', room.format, 'status', room.status, 'is_locked', room.is_locked,
      'created_at', room.created_at, 'is_host', room.host_user_id = actor_id,
      'my_franchise', franchise.short_name,
      'manager_count', (
        select count(*) from public.room_teams team
        where team.room_id = room.id and team.manager_user_id is not null
      )
    ) order by room.created_at desc)
    from public.rooms room
    join public.room_members member on member.room_id = room.id and member.user_id = actor_id
    left join public.room_teams my_team on my_team.room_id = room.id and my_team.manager_user_id = actor_id
    left join public.franchises franchise on franchise.id = my_team.franchise_id
  ), '[]'::jsonb);
end;
$$;

create function public.set_room_locked(p_room_id uuid, p_locked boolean)
returns void language plpgsql security definer set search_path = ''
as $$
declare actor_id uuid := (select auth.uid());
begin
  if actor_id is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  update public.rooms room set is_locked = p_locked, updated_at = now(), state_version = state_version + 1
  where room.id = p_room_id and room.host_user_id = actor_id and room.status = 'waiting';
  if not found then raise exception 'HOST_OR_WAITING_ROOM_REQUIRED' using errcode = '42501'; end if;
  perform realtime.send(jsonb_build_object('room_id', p_room_id), 'lobby_changed', 'room:' || p_room_id::text, true);
end;
$$;

create function public.remove_room_member(p_room_id uuid, p_user_id uuid, p_ban boolean default false)
returns void language plpgsql security definer set search_path = ''
as $$
declare actor_id uuid := (select auth.uid());
begin
  if actor_id is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  if actor_id = p_user_id then raise exception 'CANNOT_REMOVE_YOURSELF' using errcode = '22023'; end if;
  if not exists (select 1 from public.rooms room
    where room.id = p_room_id and room.host_user_id = actor_id and room.status = 'waiting') then
    raise exception 'HOST_OR_WAITING_ROOM_REQUIRED' using errcode = '42501';
  end if;
  update public.room_teams team set manager_user_id = null
  where team.room_id = p_room_id and team.manager_user_id = p_user_id;
  delete from public.room_members member where member.room_id = p_room_id and member.user_id = p_user_id;
  if p_ban then
    insert into public.room_bans (room_id, user_id, banned_by)
    values (p_room_id, p_user_id, actor_id)
    on conflict (room_id, user_id) do update set banned_by = excluded.banned_by, created_at = now();
  end if;
end;
$$;

create function public.leave_room(p_room_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare actor_id uuid := (select auth.uid());
begin
  if actor_id is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  if not exists (select 1 from public.rooms room where room.id = p_room_id and room.status = 'waiting') then
    raise exception 'ROOM_NOT_AVAILABLE' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.rooms room where room.id = p_room_id and room.host_user_id = actor_id) then
    raise exception 'HOST_CANNOT_LEAVE' using errcode = 'P0001';
  end if;
  update public.room_teams team set manager_user_id = null
  where team.room_id = p_room_id and team.manager_user_id = actor_id;
  delete from public.room_members member where member.room_id = p_room_id and member.user_id = actor_id;
end;
$$;

create function public.cancel_room(p_room_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare actor_id uuid := (select auth.uid());
begin
  if actor_id is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  update public.rooms room set status = 'cancelled', updated_at = now(), state_version = state_version + 1
  where room.id = p_room_id and room.host_user_id = actor_id and room.status = 'waiting';
  if not found then raise exception 'HOST_OR_WAITING_ROOM_REQUIRED' using errcode = '42501'; end if;
  perform realtime.send(jsonb_build_object('room_id', p_room_id), 'lobby_changed', 'room:' || p_room_id::text, true);
end;
$$;

revoke all on function public.create_room(text, text, jsonb) from public, anon;
revoke all on function public.join_room(text) from public, anon;
revoke all on function public.claim_franchise(uuid, uuid) from public, anon;
revoke all on function public.release_franchise(uuid) from public, anon;
revoke all on function public.set_ready(uuid, boolean) from public, anon;
revoke all on function public.get_room_snapshot(text) from public, anon;
revoke all on function public.list_my_rooms() from public, anon;
revoke all on function public.set_room_locked(uuid, boolean) from public, anon;
revoke all on function public.remove_room_member(uuid, uuid, boolean) from public, anon;
revoke all on function public.leave_room(uuid) from public, anon;
revoke all on function public.cancel_room(uuid) from public, anon;
grant execute on function public.create_room(text, text, jsonb) to authenticated;
grant execute on function public.join_room(text) to authenticated;
grant execute on function public.claim_franchise(uuid, uuid) to authenticated;
grant execute on function public.release_franchise(uuid) to authenticated;
grant execute on function public.set_ready(uuid, boolean) to authenticated;
grant execute on function public.get_room_snapshot(text) to authenticated;
grant execute on function public.list_my_rooms() to authenticated;
grant execute on function public.set_room_locked(uuid, boolean) to authenticated;
grant execute on function public.remove_room_member(uuid, uuid, boolean) to authenticated;
grant execute on function public.leave_room(uuid) to authenticated;
grant execute on function public.cancel_room(uuid) to authenticated;

insert into public.franchises (name, short_name) values
  ('Chennai Super Kings', 'CSK'), ('Delhi Capitals', 'DC'),
  ('Gujarat Titans', 'GT'), ('Kolkata Knight Riders', 'KKR'),
  ('Lucknow Super Giants', 'LSG'), ('Mumbai Indians', 'MI'),
  ('Punjab Kings', 'PBKS'), ('Rajasthan Royals', 'RR'),
  ('Royal Challengers Bengaluru', 'RCB'), ('Sunrisers Hyderabad', 'SRH')
on conflict (short_name) do nothing;
