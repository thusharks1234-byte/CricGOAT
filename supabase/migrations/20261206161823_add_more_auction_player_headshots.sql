-- Additional exact-name ESPNCricinfo player portraits for the published IPL 2027 auction pool.
with image_map (name, image_url) as (values
  ('Daryl Mitchell', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/303500/303598.jpg'),
  ('Deepak Hooda', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/343200/343251.4.jpg'),
  ('Shamar Springer', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/203900/203937.1.jpg'),
  ('Kusal Mendis', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/303800/303835.png'),
  ('Maheesh Theekshana', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/336200/336296.4.jpg'),
  ('Mahipal Lomror', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/315000/315015.jpg'),
  ('Yash Dhull', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/336800/336898.4.jpg'),
  ('Keemo Paul', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/352300/352355.4.jpg'),
  ('Michael Bracewell', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/356800/356810.1.png'),
  ('Tom Curran', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/304900/304934.jpg'),
  ('Riley Meredith', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/313600/313637.1.jpg'),
  ('Atharva Taide', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/357000/357037.1.png'),
  ('Aryan Juyal', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/271900/271903.jpg'),
  ('Harvik Desai', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/271800/271897.jpg'),
  ('Chetan Sakariya', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/317200/317213.jpg'),
  ('Dilshan Madushanka', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/348100/348129.4.jpg'),
  ('Dinesh Bana', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/338100/338197.4.jpg'),
  ('Dunith Wellalage', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/342000/342013.gif'),
  ('Jason Smith', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/297500/297544.1.jpg'),
  ('Lizaad Williams', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/329300/329354.4.jpg'),
  ('Matthew Fisher', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/271700/271788.jpg'),
  ('Rakshan Readdi', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/314700/314797.jpg'),
  ('Jayden Seales', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/312200/312278.1.jpg'),
  ('Atit Sheth', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/179400/179451.1.jpg'),
  ('Hrithik Shokeen', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/357600/357636.4.jpg'),
  ('Amshi de Silva', 'https://img1.hscicdn.com/image/upload/lsci/db/PICTURES/CMS/355400/355432.gif')
)
update public.players player
set image_url = image_map.image_url
from image_map
where lower(player.name) = lower(image_map.name)
  and exists (
    select 1 from public.player_pool_players membership
    join public.player_pools pool on pool.id = membership.pool_id
    where membership.player_id = player.id
      and pool.status = 'published'
      and pool.season_label = 'IPL 2027'
  );
