-- Recheck the authoritative deadline after serialized room/lot locks are acquired.
create or replace function public.place_bid(p_room_code text, p_amount_lakh integer, p_client_request_id uuid)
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
  overseas_max integer;
  next_version bigint;
  bid_time timestamptz;
  overseas boolean;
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
  select active.* into lot from public.auction_lots active where active.room_id = target.id and active.status = 'live' for update;
  if not found then raise exception 'NO_LIVE_LOT' using errcode = 'P0001'; end if;
  bid_time := clock_timestamp();
  if lot.ends_at <= bid_time then raise exception 'BID_TOO_LATE' using errcode = 'P0001'; end if;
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
  select lower(btrim(player.country)) <> 'india' into overseas from public.players player where player.id = lot.player_id;
  if overseas and bidder_team.overseas_count >= overseas_max then
    raise exception 'OVERSEAS_LIMIT_REACHED' using errcode = 'P0001';
  end if;
  insert into public.auction_bids (room_id, lot_id, user_id, team_id, amount_lakh, client_request_id)
  values (target.id, lot.id, actor_id, bidder_team.id, p_amount_lakh, p_client_request_id);
  update public.auction_lots current_lot set current_price_lakh = p_amount_lakh, leading_team_id = bidder_team.id,
    ends_at = case
      when current_lot.ends_at - bid_time <= make_interval(secs => coalesce((target.settings ->> 'late_bid_threshold_seconds')::integer, 3))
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
