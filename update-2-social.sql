-- Step Tracker update 2: emoji and colour per person, reactions, team goal.
-- Run once in Supabase after schema.sql: SQL Editor > New query > paste > Run.
-- Safe to run again. It keeps all people, steps, competitions and both codes.

alter table players add column if not exists emoji text;
alter table players add column if not exists color text;
alter table competitions add column if not exists team_goal bigint;

create table if not exists reactions (
  from_player uuid not null references players (id) on delete cascade,
  to_player uuid not null references players (id) on delete cascade,
  day date not null,
  emoji text not null,
  created_at timestamptz not null default now(),
  primary key (from_player, to_player, day)
);
alter table reactions enable row level security;

create or replace function get_board(p_code text) returns json
language plpgsql security definer set search_path = public as $$
begin
  perform check_join(p_code);
  return json_build_object(
    'v', 2,
    'players', coalesce((select json_agg(json_build_object('id', id, 'name', name, 'emoji', emoji, 'color', color) order by created_at) from players), '[]'::json),
    'competitions', coalesce((select json_agg(json_build_object('id', id, 'name', name, 'start', start_date, 'end', end_date, 'goal', team_goal) order by start_date) from competitions), '[]'::json),
    'steps', coalesce((select json_agg(json_build_object('p', player_id, 'd', day, 's', steps, 'u', updated_at)) from steps), '[]'::json),
    'reactions', coalesce((select json_agg(json_build_object('from', from_player, 'to', to_player, 'd', day, 'e', emoji)) from reactions where day >= current_date - 2), '[]'::json)
  );
end $$;

-- A person's emoji and bar colour. Empty emoji or colour clears it.
create or replace function set_look(p_code text, p_name text, p_emoji text, p_color text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform check_join(p_code);
  if char_length(coalesce(p_emoji, '')) > 8 then
    raise exception 'bad_look';
  end if;
  if coalesce(p_color, '') <> '' and p_color !~ '^#[0-9a-fA-F]{6}$' then
    raise exception 'bad_look';
  end if;
  update players set emoji = nullif(p_emoji, ''), color = nullif(p_color, '')
  where lower(name) = lower(btrim(p_name));
  if not found then
    raise exception 'unknown_player';
  end if;
end $$;

-- One reaction per person, per receiver, per day. Empty emoji takes it back.
create or replace function react(p_code text, p_name text, p_to uuid, p_day date, p_emoji text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_from uuid;
begin
  perform check_join(p_code);
  select id into v_from from players where lower(name) = lower(btrim(p_name));
  if v_from is null then
    raise exception 'unknown_player';
  end if;
  if v_from = p_to or not exists (select 1 from players where id = p_to) then
    raise exception 'bad_reaction';
  end if;
  if p_day < current_date - 2 or p_day > current_date + 1 then
    raise exception 'bad_day';
  end if;
  if coalesce(p_emoji, '') = '' then
    delete from reactions where from_player = v_from and to_player = p_to and day = p_day;
    return;
  end if;
  if not (p_emoji = any (array['👏', '🔥', '💪', '👀', '😴', '🐢'])) then
    raise exception 'bad_reaction';
  end if;
  insert into reactions (from_player, to_player, day, emoji) values (v_from, p_to, p_day, p_emoji)
  on conflict (from_player, to_player, day) do update set emoji = excluded.emoji, created_at = now();
end $$;

-- Team goal in steps for one competition. 0 removes it.
create or replace function set_team_goal(p_admin text, p_id uuid, p_goal bigint) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform check_admin(p_admin);
  if p_goal < 0 or p_goal > 1000000000 then
    raise exception 'bad_goal';
  end if;
  update competitions set team_goal = nullif(p_goal, 0) where id = p_id;
end $$;

grant execute on function
  set_look(text, text, text, text),
  react(text, text, uuid, date, text),
  set_team_goal(text, uuid, bigint)
to anon;
