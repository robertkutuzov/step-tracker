-- Step Tracker update 3: a stakes line per competition, and renaming a person.
-- Run once in Supabase after update-2-social.sql: SQL Editor > New query > paste > Run.
-- Safe to run again. It keeps all people, steps, competitions, reactions and both codes.

alter table competitions add column if not exists stakes text;

create or replace function get_board(p_code text) returns json
language plpgsql security definer set search_path = public as $$
begin
  perform check_join(p_code);
  return json_build_object(
    'v', 3,
    'players', coalesce((select json_agg(json_build_object('id', id, 'name', name, 'emoji', emoji, 'color', color) order by created_at) from players), '[]'::json),
    'competitions', coalesce((select json_agg(json_build_object('id', id, 'name', name, 'start', start_date, 'end', end_date, 'goal', team_goal, 'stakes', stakes) order by start_date) from competitions), '[]'::json),
    'steps', coalesce((select json_agg(json_build_object('p', player_id, 'd', day, 's', steps, 'u', updated_at)) from steps), '[]'::json),
    'reactions', coalesce((select json_agg(json_build_object('from', from_player, 'to', to_player, 'd', day, 'e', emoji)) from reactions where day >= current_date - 2), '[]'::json)
  );
end $$;

-- What is at stake in one competition, shown under its title. Empty text removes it.
create or replace function set_stakes(p_admin text, p_id uuid, p_text text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform check_admin(p_admin);
  if char_length(coalesce(p_text, '')) > 80 then
    raise exception 'bad_stakes';
  end if;
  update competitions set stakes = nullif(btrim(coalesce(p_text, '')), '') where id = p_id;
end $$;

-- Rename a person. Their steps, emoji and reactions stay with them.
create or replace function rename_player(p_admin text, p_id uuid, p_name text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_name text := btrim(p_name);
begin
  perform check_admin(p_admin);
  if length(v_name) < 1 or length(v_name) > 20 then
    raise exception 'bad_name';
  end if;
  if exists (select 1 from players where lower(name) = lower(v_name) and id <> p_id) then
    raise exception 'name_taken';
  end if;
  update players set name = v_name where id = p_id;
end $$;

grant execute on function
  set_stakes(text, uuid, text),
  rename_player(text, uuid, text)
to anon;
