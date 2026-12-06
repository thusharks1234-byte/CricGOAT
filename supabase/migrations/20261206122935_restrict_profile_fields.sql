revoke update on public.profiles from authenticated;
grant update (display_name, avatar_url) on public.profiles to authenticated;
