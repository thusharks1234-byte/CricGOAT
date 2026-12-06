-- CricGOAT Phase 1: private identity and read-only game catalogue.
-- User identity details are kept in Supabase Auth; profiles contains display data only.

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to supabase_auth_admin;

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text not null check (
    char_length(display_name) between 2 and 30
    and display_name = btrim(display_name)
    and display_name !~ '[[:cntrl:]]'
  ),
  avatar_url text check (avatar_url is null or char_length(avatar_url) <= 2048),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create function private.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

revoke all on function private.set_updated_at() from public, anon, authenticated;
grant execute on function private.set_updated_at() to supabase_auth_admin;

create trigger profiles_set_updated_at
before update on public.profiles
for each row execute function private.set_updated_at();

create function private.create_profile_for_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  candidate_name text;
  candidate_avatar text;
begin
  candidate_name := nullif(btrim(regexp_replace(
    coalesce(new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name', ''),
    '[[:cntrl:]]', '', 'g'
  )), '');
  if candidate_name is null then
    candidate_name := nullif(btrim(split_part(coalesce(new.email, ''), '@', 1)), '');
  end if;
  if candidate_name is null then
    candidate_name := 'Manager-' || right(new.id::text, 5);
  end if;
  candidate_name := left(candidate_name, 30);
  if char_length(candidate_name) < 2 then
    candidate_name := 'Manager-' || right(new.id::text, 5);
  end if;

  candidate_avatar := nullif(new.raw_user_meta_data ->> 'avatar_url', '');
  if char_length(candidate_avatar) > 2048 then
    candidate_avatar := null;
  end if;

  insert into public.profiles (id, display_name, avatar_url)
  values (new.id, candidate_name, candidate_avatar)
  on conflict (id) do nothing;
  return new;
end;
$$;

revoke all on function private.create_profile_for_new_user() from public, anon, authenticated;
grant execute on function private.create_profile_for_new_user() to supabase_auth_admin;

create trigger on_auth_user_created_create_profile
after insert on auth.users
for each row execute function private.create_profile_for_new_user();

alter table public.profiles enable row level security;
revoke all on public.profiles from anon, authenticated;
grant select, update on public.profiles to authenticated;

create policy "profiles_select_self"
on public.profiles for select to authenticated
using ((select auth.uid()) = id);

create policy "profiles_update_self"
on public.profiles for update to authenticated
using ((select auth.uid()) = id)
with check ((select auth.uid()) = id);

create table public.franchises (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (char_length(btrim(name)) between 2 and 80),
  short_name text not null unique check (short_name ~ '^[A-Z0-9]{2,6}$'),
  asset_path text check (asset_path is null or char_length(asset_path) <= 512),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create trigger franchises_set_updated_at
before update on public.franchises
for each row execute function private.set_updated_at();

create table public.players (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 2 and 100),
  country text not null check (char_length(btrim(country)) between 2 and 80),
  role text not null check (char_length(btrim(role)) between 2 and 40),
  base_price_lakh integer not null check (base_price_lakh >= 0),
  is_active boolean not null default true,
  image_url text check (image_url is null or char_length(image_url) <= 2048),
  source_url text check (source_url is null or char_length(source_url) <= 2048),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index players_active_name_idx on public.players (name) where is_active;
create trigger players_set_updated_at
before update on public.players
for each row execute function private.set_updated_at();

create table public.player_pools (
  id uuid primary key default gen_random_uuid(),
  format text not null check (format in ('mega', 'mini', 'legends')),
  name text not null check (char_length(btrim(name)) between 2 and 100),
  season_label text check (season_label is null or char_length(season_label) <= 40),
  source text check (source is null or char_length(source) <= 2048),
  reviewed_at timestamptz,
  status text not null default 'draft' check (status in ('draft', 'published', 'archived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (format, name)
);

create trigger player_pools_set_updated_at
before update on public.player_pools
for each row execute function private.set_updated_at();

create table public.player_pool_players (
  pool_id uuid not null references public.player_pools (id) on delete cascade,
  player_id uuid not null references public.players (id) on delete restrict,
  category text check (category is null or char_length(category) <= 60),
  order_hint integer check (order_hint is null or order_hint >= 0),
  created_at timestamptz not null default now(),
  primary key (pool_id, player_id)
);

create index player_pool_players_player_idx on public.player_pool_players (player_id);

alter table public.franchises enable row level security;
alter table public.players enable row level security;
alter table public.player_pools enable row level security;
alter table public.player_pool_players enable row level security;

revoke all on public.franchises, public.players, public.player_pools, public.player_pool_players from anon, authenticated;
grant select on public.franchises, public.players, public.player_pools, public.player_pool_players to authenticated;

create policy "franchises_read_active"
on public.franchises for select to authenticated
using (is_active);

create policy "players_read_active"
on public.players for select to authenticated
using (is_active);

create policy "player_pools_read_published"
on public.player_pools for select to authenticated
using (status = 'published');

create policy "player_pool_players_read_published"
on public.player_pool_players for select to authenticated
using (exists (
  select 1
  from public.player_pools pool
  join public.players player on player.id = player_pool_players.player_id
  where pool.id = player_pool_players.pool_id
    and pool.status = 'published'
    and player.is_active
));
