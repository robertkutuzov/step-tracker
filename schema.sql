-- Step Tracker database. Run this once in Supabase: SQL Editor > New query > paste > Run.
-- BEFORE running, change the two codes on the "insert into settings" line below.
--   join code:  everyone in the group types this once to get in
--   admin code: only you; needed to create or delete competitions and remove people

create table if not exists settings (
  id int primary key default 1 check (id = 1),
  join_code text not null,
  admin_code text not null
);

insert into settings (id, join_code, admin_code)
values (1, 'CHANGE-THIS-JOIN-CODE', 'CHANGE-THIS-ADMIN-CODE')
on conflict (id) do nothing;

create table if not exists players (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_at timestamptz not null default now()
);
create unique index if not exists players_name_key on players (lower(name));

create table if not exists steps (
  player_id uuid not null references players (id) on delete cascade,
  day date not null,
  steps int not null check (steps between 0 and 200000),
  updated_at timestamptz not null default now(),
  primary key (player_id, day)
);

create table if not exists competitions (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  start_date date not null,
  end_date date not null,
  created_at timestamptz not null default now(),
  check (end_date >= start_date)
);

-- Nobody reads or writes the tables directly; everything goes through the functions below.
alter table settings enable row level security;
alter table players enable row level security;
alter table steps enable row level security;
alter table competitions enable row level security;

create or replace function check_join(p_code text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from settings where join_code = p_code) then
    raise exception 'bad_code';
  end if;
end $$;

create or replace function check_admin(p_admin text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from settings where admin_code = p_admin) then
    raise exception 'bad_admin_code';
  end if;
end $$;

-- Everything the page shows: people, competitions and every day's steps.
create or replace function get_board(p_code text) returns json
language plpgsql security definer set search_path = public as $$
begin
  perform check_join(p_code);
  return json_build_object(
    'players', coalesce((select json_agg(json_build_object('id', id, 'name', name) order by created_at) from players), '[]'::json),
    'competitions', coalesce((select json_agg(json_build_object('id', id, 'name', name, 'start', start_date, 'end', end_date) order by start_date) from competitions), '[]'::json),
    'steps', coalesce((select json_agg(json_build_object('p', player_id, 'd', day, 's', steps, 'u', updated_at)) from steps), '[]'::json)
  );
end $$;

create or replace function join_player(p_code text, p_name text) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_name text := btrim(p_name);
  v_id uuid;
begin
  perform check_join(p_code);
  if length(v_name) < 1 or length(v_name) > 20 then
    raise exception 'bad_name';
  end if;
  select id into v_id from players where lower(name) = lower(v_name);
  if v_id is not null then
    return v_id;
  end if;
  if (select count(*) from players) >= 20 then
    raise exception 'group_full';
  end if;
  insert into players (name) values (v_name) returning id into v_id;
  return v_id;
end $$;

-- One number per person per day.
-- p_replace = false (the Shortcut): keeps the larger number, so a partial reading never lowers a day.
-- p_replace = true (typed on the page): overwrites, so a mistake can be corrected.
create or replace function log_steps(p_code text, p_name text, p_day date, p_steps numeric, p_replace boolean default false) returns json
language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
  v_steps int := round(p_steps);
  v_saved int;
begin
  perform check_join(p_code);
  select id into v_id from players where lower(name) = lower(btrim(p_name));
  if v_id is null then
    raise exception 'unknown_player';
  end if;
  if v_steps < 0 or v_steps > 200000 then
    raise exception 'bad_steps';
  end if;
  if p_day < current_date - 45 or p_day > current_date + 1 then
    raise exception 'bad_day';
  end if;
  insert into steps (player_id, day, steps) values (v_id, p_day, v_steps)
  on conflict (player_id, day) do update
    set steps = case when p_replace then excluded.steps else greatest(steps.steps, excluded.steps) end,
        updated_at = now()
  returning steps into v_saved;
  return json_build_object('day', p_day, 'steps', v_saved);
end $$;

create or replace function save_competition(p_admin text, p_id uuid, p_name text, p_start date, p_end date) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
begin
  perform check_admin(p_admin);
  if length(btrim(p_name)) < 1 or p_end < p_start then
    raise exception 'bad_competition';
  end if;
  if p_id is null then
    insert into competitions (name, start_date, end_date) values (btrim(p_name), p_start, p_end) returning id into v_id;
  else
    update competitions set name = btrim(p_name), start_date = p_start, end_date = p_end where id = p_id returning id into v_id;
  end if;
  return v_id;
end $$;

create or replace function delete_competition(p_admin text, p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform check_admin(p_admin);
  delete from competitions where id = p_id;
end $$;

create or replace function remove_player(p_admin text, p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform check_admin(p_admin);
  delete from players where id = p_id;
end $$;

revoke execute on function check_join(text), check_admin(text) from public, anon, authenticated;
grant execute on function
  get_board(text),
  join_player(text, text),
  log_steps(text, text, date, numeric, boolean),
  save_competition(text, uuid, text, date, date),
  delete_competition(text, uuid),
  remove_player(text, uuid)
to anon;
