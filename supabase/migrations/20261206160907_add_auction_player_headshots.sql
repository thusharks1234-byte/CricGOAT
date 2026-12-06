-- Add verified, publicly hosted headshots for exactly matched players in the published IPL 2027 auction pool.
-- Image URLs come from ESPNcricinfo squad headshots and Wikipedia pages whose descriptions identify the subject as a cricketer.
with image_map (name, image_url) as (values
  ('Bevon Jacobs', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/0/04/Bevon_Jacobs.jpg/500px-Bevon_Jacobs.jpg'),
  ('Jake Fraser-McGurk', 'https://upload.wikimedia.org/wikipedia/commons/c/c1/260328_D3_Jake_Fraser-McGurk_01.jpg'),
  ('Karun Nair', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/399200/399231.5.png'),
  ('Pathum Nissanka', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/323000/323070.1.png'),
  ('Shimron Hetmyer', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/320100/320116.1.png'),
  ('Ben Stokes', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/d/db/3_14_Captain_Ben_%28cropped%29_%28cropped%29.jpg/500px-3_14_Captain_Ben_%28cropped%29_%28cropped%29.jpg'),
  ('Rachin Ravindra', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/383100/383182.1.png'),
  ('Wanindu Hasaranga', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/322900/322946.1.png'),
  ('Rahul Tripathi', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/356800/356821.5.png'),
  ('Shai Hope', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/c/c3/Shai_Hope.jpg/500px-Shai_Hope.jpg'),
  ('Akash Deep', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/403300/403361.2.png'),
  ('Anrich Nortje', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/322000/322080.1.png'),
  ('Avesh Khan', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/322200/322244.1.png'),
  ('Deepak Chahar', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/322700/322704.1.png'),
  ('Jaydev Unadkat', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/399700/399715.2.png'),
  ('Matheesha Pathirana', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/355400/355402.1.png'),
  ('Trent Boult', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/383100/383185.1.png'),
  ('Tushar Deshpande', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/398600/398605.png'),
  ('Mujeeb Ur Rahman', 'https://upload.wikimedia.org/wikipedia/commons/e/e1/Mujeeb_Ur_Rahman_celebrating.jpg'),
  ('Himmat Singh', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/414700/414722.5.png'),
  ('Nitish Rana', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/323000/323054.1.png'),
  ('Sahil Parakh', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/414800/414879.4.png'),
  ('Nehal Wadhera', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/381300/381388.1.png'),
  ('Prashant Veer', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/410600/410613.4.png'),
  ('Abishek Porel', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/393400/393462.2.png'),
  ('Ravi Singh', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/411200/411284.1.png'),
  ('Tejasvi Dahiya', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/414300/414336.2.png'),
  ('Naman Tiwari', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/410600/410627.3.png'),
  ('Mayank Markande', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/355400/355403.1.png'),
  ('Satvik Deswal', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/414900/414943.4.png'),
  ('Dan Lawrence', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/8/8b/Dan_Lawrence_May_2026.jpg/500px-Dan_Lawrence_May_2026.jpg'),
  ('James Coles', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/c/c4/2_45_James_Coles_mugshot.jpg/500px-2_45_James_Coles_mugshot.jpg'),
  ('Wiaan Mulder', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/4/43/RSA_vs_AUS_Day_2-38.jpg/500px-RSA_vs_AUS_Day_2-38.jpg'),
  ('Will Sutherland', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/b/b6/Will_Sutherland_2023_BBL_%28cropped%29.png/500px-Will_Sutherland_2023_BBL_%28cropped%29.png'),
  ('Kuldeep Sen', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/398600/398620.4.png'),
  ('Shivam Mavi', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/341000/341042.1.png'),
  ('Sonny Baker', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/1/16/3_34_Sonny_Baker_mugshot.jpg/500px-3_34_Sonny_Baker_mugshot.jpg'),
  ('Spencer Johnson', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/390900/390920.2.png'),
  ('Umran Malik', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/343200/343263.1.png'),
  ('Vihaan Malhotra', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/412600/412644.5.png'),
  ('Mangesh Yadav', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/414900/414944.4.png'),
  ('Sanvir Singh', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/f/fd/Sanvir_Singh.jpg/500px-Sanvir_Singh.jpg'),
  ('Yudhvir Singh', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/314700/314789.jpg'),
  ('Ishant Sharma', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/316600/316602.3.png'),
  ('Vishal Nishad', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/414800/414878.5.png'),
  ('Daniel Sams', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/1/1c/Daniel_Sams_Batting.jpg/500px-Daniel_Sams_Batting.jpg'),
  ('David Wiese', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/e/e0/DAVID_WIESE_%2815702924581%29.jpg/500px-DAVID_WIESE_%2815702924581%29.jpg'),
  ('Mohammad Nabi', 'https://upload.wikimedia.org/wikipedia/commons/4/49/Mohammad_Nabi-Australia.jpg'),
  ('Roston Chase', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/1/12/Roston_Chase_batting_at_Perth_Stadium%2C_First_Test_Australia_versus_West_Indies%2C_2_December_2022_09.jpg/500px-Roston_Chase_batting_at_Perth_Stadium%2C_First_Test_Australia_versus_West_Indies%2C_2_December_2022_09.jpg'),
  ('Adam Milne', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/316600/316689.1.png'),
  ('Blessing Muzarabani', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/321400/321471.1.png'),
  ('Fazalhaq Farooqi', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/2/2a/Fazalhaq_Farooqi.jpg/500px-Fazalhaq_Farooqi.jpg'),
  ('Gerald Coetzee', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/5/51/RSA_vs_AUS_Day_2_-_Gerald_Coetzee.jpg/500px-RSA_vs_AUS_Day_2_-_Gerald_Coetzee.jpg'),
  ('Umesh Yadav', 'https://upload.wikimedia.org/wikipedia/commons/9/9e/Umesh_Yadav.jpg'),
  ('Ajay Mandal', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/397400/397422.4.png'),
  ('Anmolpreet Singh', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/d/d4/Anmolpreet_Singh_2.jpg/500px-Anmolpreet_Singh_2.jpg'),
  ('Manan Vohra', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/f/f1/MananVohra_Magic_book_of_record.jpg/500px-MananVohra_Magic_book_of_record.jpg'),
  ('Zak Foulkes', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/393500/393574.2.png'),
  ('Billy Stanlake', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/5/5d/2018.02.03.19.47.57-Billy_Stanlake_%2840429028151%29.jpg/500px-2018.02.03.19.47.57-Billy_Stanlake_%2840429028151%29.jpg'),
  ('Dushmantha Chameera', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/319800/319862.2.png'),
  ('Kwena Maphaka', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/339500/339569.6.png'),
  ('Danish Malewar', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/414700/414794.5.png'),
  ('Blair Tickner', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/f/f9/1_03_Blair_Tickner.jpg/500px-1_03_Blair_Tickner.jpg'),
  ('Matthew Potts', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/a/a8/2_14_Matthew_Potts_mugshot.jpg/500px-2_14_Matthew_Potts_mugshot.jpg'),
  ('Reece Topley', 'https://upload.wikimedia.org/wikipedia/commons/3/34/Reece_Topley_%28cropped%29.png'),
  ('Richard Gleeson', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/3/30/Richard_Gleeson.jpg/500px-Richard_Gleeson.jpg'),
  ('Daksh Kamra', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/414300/414335.2.png'),
  ('Swapnil Singh', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/384200/384254.1.png'),
  ('Aman Khan', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/414300/414333.2.png'),
  ('Mayank Rawat', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/414700/414795.5.png'),
  ('Praveen Dubey', 'https://img1.hscicdn.com/image/upload/f_auto,t_h_100/lsci/db/PICTURES/CMS/398600/398622.4.png')
)
update public.players player
set image_url = image_map.image_url
from image_map
where lower(player.name) = lower(image_map.name)
  and exists (
    select 1
    from public.player_pool_players membership
    join public.player_pools pool on pool.id = membership.pool_id
    where membership.player_id = player.id
      and pool.status = 'published'
      and pool.season_label = 'IPL 2027'
  );
