-- Guests receive a lightweight Supabase anonymous session, not a login prompt.
-- Membership remains private and every guest must prove the room code before joining.

alter table public.room_members add column display_name text;
update public.room_members member
set display_name = coalesce(
  (select left(nullif(btrim(profile.display_name), ''), 30)
   from public.profiles profile where profile.id = member.user_id),
  'Manager-' || right(member.user_id::text, 5)
);
alter table public.room_members alter column display_name set not null;
alter table public.room_members add constraint room_members_display_name_check
  check (char_length(display_name) between 2 and 30 and display_name !~ '[[:cntrl:]]');

create or replace function private.create_profile_for_new_user()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  candidate_name text;
  candidate_avatar text;
begin
  candidate_name := nullif(btrim(regexp_replace(
    coalesce(new.raw_user_meta_data ->> 'display_name', new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name', ''),
    '[[:cntrl:]]', '', 'g'
  )), '');
  if candidate_name is null then
    candidate_name := nullif(btrim(split_part(coalesce(new.email, ''), '@', 1)), '');
  end if;
  if candidate_name is null then candidate_name := 'Manager-' || right(new.id::text, 5); end if;
  candidate_name := left(candidate_name, 30);
  if char_length(candidate_name) < 2 then candidate_name := 'Manager-' || right(new.id::text, 5); end if;
  candidate_avatar := nullif(new.raw_user_meta_data ->> 'avatar_url', '');
  if char_length(candidate_avatar) > 2048 then candidate_avatar := null; end if;
  insert into public.profiles (id, display_name, avatar_url)
  values (new.id, candidate_name, candidate_avatar)
  on conflict (id) do nothing;
  return new;
end;
$$;

-- Room owners must be permanent users; only invited participants may be guests.
-- Replace the old one-argument join RPC with a name-aware version.
revoke all on function public.join_room(text) from public, anon, authenticated;
drop function public.join_room(text);

create function public.join_room(p_room_code text, p_display_name text)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  actor_id uuid := (select auth.uid());
  normalized text := upper(regexp_replace(coalesce(p_room_code, ''), '[^A-Za-z0-9]', '', 'g'));
  safe_display_name text := btrim(regexp_replace(
    regexp_replace(coalesce(p_display_name, ''), '[[:cntrl:]]', '', 'g'), '[[:space:]]+', ' ', 'g'
  ));
  clean_code text;
  target public.rooms%rowtype;
  recent_failures integer;
  room_team_count integer;
begin
  if actor_id is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  if char_length(safe_display_name) not between 2 and 30 then
    raise exception 'INVALID_DISPLAY_NAME' using errcode = '22023';
  end if;
  if left(normalized, 2) = 'CG' then normalized := substr(normalized, 3); end if;
  clean_code := 'CG-' || normalized;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('room-join:' || actor_id::text, 0));
  select count(*) into recent_failures from public.room_join_attempts attempt
  where attempt.user_id = actor_id and not attempt.succeeded
    and attempt.attempted_at > now() - interval '10 minutes';
  if recent_failures >= 8 then return jsonb_build_object('error', 'ROOM_NOT_AVAILABLE'); end if;

  select room.* into target from public.rooms room where room.room_code = clean_code for update;
  if not found or target.status <> 'waiting' or target.is_locked
    or exists (select 1 from public.room_bans ban where ban.room_id = target.id and ban.user_id = actor_id) then
    insert into public.room_join_attempts (user_id, code_fingerprint, succeeded)
    values (actor_id, md5(clean_code), false);
    return jsonb_build_object('error', 'ROOM_NOT_AVAILABLE');
  end if;
  if exists (select 1 from public.room_members member where member.room_id = target.id and member.user_id = actor_id) then
    update public.room_members member set display_name = safe_display_name
    where member.room_id = target.id and member.user_id = actor_id;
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
  insert into public.room_members (room_id, user_id, member_role, display_name)
  values (target.id, actor_id, 'manager', safe_display_name);
  insert into public.room_join_attempts (user_id, code_fingerprint, succeeded)
  values (actor_id, md5(clean_code), true);
  return jsonb_build_object('id', target.id, 'room_code', target.room_code);
end;
$$;
revoke all on function public.join_room(text, text) from public, anon, authenticated;
grant execute on function public.join_room(text, text) to authenticated;

-- Keep the host profile name in the room and reject anonymous room owners.
create or replace function public.create_room(p_name text, p_format text, p_settings jsonb default '{}'::jsonb)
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
  created_room_id uuid;
  generated_code text;
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  random_bytes bytea;
  attempt integer := 0;
  franchise_row record;
begin
  if actor_id is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  if coalesce(((select auth.jwt()) ->> 'is_anonymous')::boolean, false) then
    raise exception 'PERMANENT_ACCOUNT_REQUIRED' using errcode = '42501';
  end if;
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
      generated_code := generated_code || substr(alphabet, mod(get_byte(random_bytes, i), char_length(alphabet)) + 1, 1);
    end loop;
    exit when not exists (select 1 from public.rooms room where room.room_code = generated_code);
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
  ) returning id into created_room_id;

  insert into public.room_members (room_id, user_id, member_role, display_name)
  values (created_room_id, actor_id, 'host', (select profile.display_name from public.profiles profile where profile.id = actor_id));
  for franchise_row in
    select franchise.id from public.franchises franchise
    where franchise.is_active order by franchise.short_name limit team_count
  loop
    insert into public.room_teams (room_id, franchise_id, purse_initial_lakh, purse_remaining_lakh)
    values (created_room_id, franchise_row.id, purse_lakh, purse_lakh);
  end loop;
  if (select count(*) from public.room_teams team where team.room_id = created_room_id) <> team_count then
    raise exception 'FRANCHISE_CATALOG_UNAVAILABLE' using errcode = '55000';
  end if;
  return jsonb_build_object('id', created_room_id, 'room_code', generated_code);
end;
$$;

-- Lobby names belong to each room membership, not the user's global profile.
create or replace function public.get_room_snapshot(p_room_code text)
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
        'is_ready', member.is_ready, 'display_name', member.display_name,
        'avatar_url', profile.avatar_url, 'joined_at', member.joined_at
      ) order by member.joined_at)
      from public.room_members member
      left join public.profiles profile on profile.id = member.user_id
      where member.room_id = target.id
    ), '[]'::jsonb),
    'current_user_id', actor_id
  );
end;
$$;
