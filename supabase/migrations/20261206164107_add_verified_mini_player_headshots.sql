-- Fill newly verified portraits for players that did not match the initial
-- Mini-auction headshot imports. Exact-name matching prevents wrong portraits.
update public.players player
set image_url = portrait.image_url,
    source_url = portrait.source_url,
    updated_at = now()
from (values
  ('Abhinav Manohar', 'https://www.gujarattitansipl.com/static-assets/images/players/63715.png?v=6.36', 'https://www.gujarattitansipl.com/players/abhinav-manohar-63715-profile'),
  ('Mohit Rathee', 'https://images.mykhel.com/webp/images/cricket/players/5/16885.jpg', 'https://www.mykhel.com/cricket/players/mohit-rathee-ipl-p16885/'),
  ('Robin Minz', 'https://img.ipl.com/upload/20251202/a29318c8b8b661ca0ee23b7e59d3ec36.jpg', 'https://www.ipl.com/cricket-player-matches/completed-indian-premier-league-129908-robin-minz-3517'),
  ('Shamar Joseph', 'https://images.icc-cricket.com/image/upload/t_player-headshot-portrait-lg-webp/prd/assets/players/13203/101907.png', 'https://www.icc-cricket.com/tournaments/mens-t20-world-cup-2026/teams/9/west-indies-men'),
  ('Simarjeet Singh', 'https://images.mykhel.com/webp/images/cricket/players/5/13785.jpg?v=5', 'https://hindi.mykhel.com/cricket/players/simarjeet-singh-ipl-p13785/')
) as portrait(player_name, image_url, source_url)
where player.name = portrait.player_name
  and player.image_url is null;
