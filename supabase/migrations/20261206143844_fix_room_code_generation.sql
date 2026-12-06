-- The byte values are 0-255; map them onto the 32-character alphabet.
-- Since 256 is evenly divisible by 32, modulo mapping remains uniform.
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
