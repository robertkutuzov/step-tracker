-- Step Tracker update 4: a photo per person as their avatar.
-- Run once in Supabase after update-3-stakes-rename.sql: SQL Editor > New query > paste > Run.
-- Safe to run again. It keeps all people, steps, competitions, reactions and both codes.
-- The page shrinks every photo to 96 x 96 pixels before sending it, so each one is a few kilobytes.

alter table players add column if not exists avatar text;

create or replace function get_board(p_code text) returns json
language plpgsql security definer set search_path = public as $$
begin
  perform check_join(p_code);
  return json_build_object(
    'v', 4,
    'players', coalesce((select json_agg(json_build_object('id', id, 'name', name, 'emoji', emoji, 'color', color, 'avatar', avatar) order by created_at) from players), '[]'::json),
    'competitions', coalesce((select json_agg(json_build_object('id', id, 'name', name, 'start', start_date, 'end', end_date, 'goal', team_goal, 'stakes', stakes) order by start_date) from competitions), '[]'::json),
    'steps', coalesce((select json_agg(json_build_object('p', player_id, 'd', day, 's', steps, 'u', updated_at)) from steps), '[]'::json),
    'reactions', coalesce((select json_agg(json_build_object('from', from_player, 'to', to_player, 'd', day, 'e', emoji)) from reactions where day >= current_date - 2), '[]'::json)
  );
end $$;

-- A person's photo, as a small JPEG or PNG. Empty removes it.
create or replace function set_avatar(p_code text, p_name text, p_image text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform check_join(p_code);
  if coalesce(p_image, '') <> '' and (length(p_image) > 30000 or p_image !~ '^data:image/(jpeg|png);base64,[A-Za-z0-9+/=]+$') then
    raise exception 'bad_look';
  end if;
  update players set avatar = nullif(p_image, '') where lower(name) = lower(btrim(p_name));
  if not found then
    raise exception 'unknown_player';
  end if;
end $$;

grant execute on function set_avatar(text, text, text) to anon;
