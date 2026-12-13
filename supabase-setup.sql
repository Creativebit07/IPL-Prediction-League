-- IPL prediction league: database setup for Supabase.
-- Paste this whole file into Supabase → SQL Editor → New query, then press Run.
-- Running it again later is safe: it updates the functions and never wipes data.
--
-- How it is protected: the tables live in a private "league" schema that the
-- website cannot read directly. The website can only call the functions below,
-- which check the player's personal link or the admin key and enforce the
-- cutoff with the database's own clock.

create schema if not exists league;
revoke all on schema league from public;
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'anon') then execute 'revoke all on schema league from anon'; end if;
  if exists (select 1 from pg_roles where rolname = 'authenticated') then execute 'revoke all on schema league from authenticated'; end if;
end $$;

create table if not exists league.settings (
  id int primary key default 1 check (id = 1),
  admin_key text not null
);
create table if not exists league.players (
  id text primary key,
  name text not null,
  phone text not null default '',
  token text not null unique,
  ord int not null
);
create table if not exists league.matches (
  id text primary key,
  no int not null,
  date date not null,
  slot text not null check (slot in ('afternoon', 'evening')),
  t1 text not null,
  t2 text not null,
  venue text not null default '',
  stage text not null default 'league',
  result text
);
create table if not exists league.picks (
  player_id text not null references league.players(id) on delete cascade,
  match_id text not null references league.matches(id) on delete cascade on update cascade,
  team text not null,
  at timestamptz not null default now(),
  primary key (player_id, match_id)
);
alter table league.settings enable row level security;
alter table league.players enable row level security;
alter table league.matches enable row level security;
alter table league.picks enable row level security;

-- ---------- helpers (private) ----------
create or replace function league.ms(t timestamptz) returns bigint
language sql immutable as $$ select (extract(epoch from t) * 1000)::bigint $$;

-- 3:30 PM IST for afternoon matches, 7:30 PM IST for evening matches.
create or replace function league.cutoff(d date, slot text) returns timestamptz
language sql stable as $$
  select (d + case when slot = 'afternoon' then time '15:30' else time '19:30' end) at time zone 'Asia/Kolkata'
$$;

create or replace function league.new_token(n int default 16) returns text
language sql volatile as $$ select substr(replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', ''), 1, n) $$;

create or replace function league.is_admin(p_admin text) returns boolean
language sql stable security definer set search_path = league, pg_temp as $$
  select coalesce(length(p_admin) >= 8 and exists (select 1 from league.settings where admin_key = p_admin), false)
$$;

create or replace function league.require_admin(p_admin text) returns void
language plpgsql stable security definer set search_path = league, pg_temp as $$
begin
  if not league.is_admin(p_admin) then raise exception 'Admin only'; end if;
end $$;

create or replace function league.clean_phone(s text) returns text
language sql immutable as $$
  select case when length(d) = 10 then '91' || d else d end
  from (select regexp_replace(coalesce(s, ''), '\D', '', 'g') as d) x
$$;

create or replace function league.clip(s text, n int default 60) returns text
language sql immutable as $$ select left(btrim(coalesce(s, '')), n) $$;

create or replace function league.is_tbd(m league.matches) returns boolean
language sql immutable as $$ select m.t1 ~* '^TBD' or m.t2 ~* '^TBD' $$;

-- ---------- functions the website calls ----------

-- Everything a visitor sees. Other players' picks appear only after the cutoff.
create or replace function public.league_state(p_token text default null, p_admin text default null)
returns jsonb language plpgsql stable security definer set search_path = league, pg_temp as $$
declare
  me league.players;
  t timestamptz := now();
begin
  if coalesce(p_token, '') <> '' then
    select * into me from league.players where token = p_token;
  end if;
  return jsonb_build_object(
    'now', league.ms(t),
    'admin', league.is_admin(p_admin),
    'me', case when me.id is null then null else jsonb_build_object('id', me.id, 'name', me.name) end,
    'badLink', coalesce(p_token, '') <> '' and me.id is null,
    'players', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name) order by p.ord) from league.players p), '[]'::jsonb),
    'matches', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'no', m.no, 'date', to_char(m.date, 'YYYY-MM-DD'), 'slot', m.slot,
                 't1', m.t1, 't2', m.t2, 'venue', m.venue, 'stage', m.stage, 'result', m.result) order by m.no) from league.matches m), '[]'::jsonb),
    'picks', coalesce((select jsonb_object_agg(p.id, coalesce((
                 select jsonb_object_agg('m_' || k.match_id, jsonb_build_object('t', k.team, 'at', league.ms(k.at)))
                 from league.picks k join league.matches m on m.id = k.match_id
                 where k.player_id = p.id and (t >= league.cutoff(m.date, m.slot) or p.id = me.id)), '{}'::jsonb))
               from league.players p), '{}'::jsonb),
    'counts', coalesce((select jsonb_object_agg(match_id, c) from (select match_id, count(*) c from league.picks group by match_id) x), '{}'::jsonb)
  );
end $$;

-- Save or change a pick. The cutoff is checked here, by the database clock.
create or replace function public.make_pick(p_token text, p_match text, p_team text)
returns jsonb language plpgsql volatile security definer set search_path = league, pg_temp as $$
declare
  me league.players;
  m league.matches;
begin
  select * into me from league.players where token = coalesce(p_token, '');
  if me.id is null then raise exception 'Open your personal link first'; end if;
  select * into m from league.matches where id = p_match;
  if m.id is null then raise exception 'No such match'; end if;
  if now() >= league.cutoff(m.date, m.slot) or m.result is not null then raise exception 'Picks for this match are closed'; end if;
  if league.is_tbd(m) then raise exception 'Teams are not decided yet'; end if;
  if p_team is distinct from m.t1 and p_team is distinct from m.t2 then raise exception 'Pick one of the two teams'; end if;
  insert into league.picks (player_id, match_id, team, at) values (me.id, m.id, p_team, now())
  on conflict (player_id, match_id) do update set team = excluded.team, at = excluded.at;
  return jsonb_build_object('ok', true);
end $$;

-- Admin view: phone numbers, personal links, and who still has to pick.
create or replace function public.admin_data(p_admin text)
returns jsonb language plpgsql stable security definer set search_path = league, pg_temp as $$
begin
  perform league.require_admin(p_admin);
  return jsonb_build_object(
    'players', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'name', name, 'phone', phone, 'token', token, 'order', ord) order by ord) from league.players), '[]'::jsonb),
    'pending', coalesce((select jsonb_object_agg(m.id, coalesce((
                   select jsonb_agg(p.id order by p.ord) from league.players p
                   where not exists (select 1 from league.picks k where k.player_id = p.id and k.match_id = m.id)), '[]'::jsonb))
                 from league.matches m where m.result is null and now() < league.cutoff(m.date, m.slot)), '{}'::jsonb)
  );
end $$;

-- All admin changes go through this one function.
create or replace function public.admin_action(p_admin text, p_op text, p_body jsonb default '{}'::jsonb)
returns jsonb language plpgsql volatile security definer set search_path = league, pg_temp as $$
declare
  m league.matches;
  r jsonb;
  v_t1 text; v_t2 text; v_name text; v_res text;
begin
  perform league.require_admin(p_admin);
  p_body := coalesce(p_body, '{}'::jsonb);

  if p_op = 'result' then
    select * into m from league.matches where id = p_body->>'matchId';
    if m.id is null then raise exception 'No such match'; end if;
    v_res := nullif(p_body->>'result', '');
    if v_res is not null and v_res <> 'NR' and v_res <> m.t1 and v_res <> m.t2 then raise exception 'Result must be one of the two teams'; end if;
    update league.matches set result = v_res where id = m.id;

  elsif p_op = 'teams' then
    select * into m from league.matches where id = p_body->>'matchId';
    if m.id is null then raise exception 'No such match'; end if;
    v_t1 := upper(league.clip(p_body->>'t1', 12)); v_t2 := upper(league.clip(p_body->>'t2', 12));
    if v_t1 = '' or v_t2 = '' or v_t1 = v_t2 then raise exception 'Choose two different teams'; end if;
    if m.result is not null then raise exception 'This match already has a result'; end if;
    update league.matches set t1 = v_t1, t2 = v_t2 where id = m.id;
    delete from league.picks where match_id = m.id; -- old picks were for other teams

  elsif p_op = 'import' then
    if jsonb_typeof(p_body->'rows') <> 'array' or jsonb_array_length(p_body->'rows') = 0 then raise exception 'Nothing to import'; end if;
    for r in select * from jsonb_array_elements(p_body->'rows') loop
      if coalesce(r->>'id', '') !~ '^\d{3}$' or coalesce(r->>'date', '') !~ '^\d{4}-\d{2}-\d{2}$' or coalesce(r->>'slot', '') not in ('afternoon', 'evening') then
        raise exception 'Bad row %', coalesce(r->>'id', '?');
      end if;
      insert into league.matches (id, no, date, slot, t1, t2, venue, stage)
      values (r->>'id', (r->>'no')::int, (r->>'date')::date, r->>'slot', upper(league.clip(r->>'t1', 12)), upper(league.clip(r->>'t2', 12)),
              league.clip(r->>'venue'), coalesce(nullif(league.clip(r->>'stage', 20), ''), 'league'))
      on conflict (id) do update set no = excluded.no, date = excluded.date, slot = excluded.slot, t1 = excluded.t1, t2 = excluded.t2,
        venue = excluded.venue, stage = excluded.stage; -- the result is kept
    end loop;

  elsif p_op = 'deleteMatch' then
    delete from league.matches where id = p_body->>'matchId';

  elsif p_op = 'addPlayer' then
    v_name := league.clip(p_body->>'name');
    if v_name = '' then raise exception 'Type a name'; end if;
    if exists (select 1 from league.players where lower(name) = lower(v_name)) then raise exception 'That name is already on the roster'; end if;
    insert into league.players (id, name, phone, token, ord)
    values ('p' || league.new_token(8), v_name, league.clean_phone(p_body->>'phone'), league.new_token(), (select coalesce(max(ord), 0) + 1 from league.players));

  elsif p_op = 'updatePlayer' then
    if not exists (select 1 from league.players where id = p_body->>'id') then raise exception 'No such player'; end if;
    if p_body ? 'name' then
      v_name := league.clip(p_body->>'name');
      if v_name = '' then raise exception 'Name cannot be empty'; end if;
      update league.players set name = v_name where id = p_body->>'id';
    end if;
    if p_body ? 'phone' then update league.players set phone = league.clean_phone(p_body->>'phone') where id = p_body->>'id'; end if;

  elsif p_op = 'phones' then
    if jsonb_typeof(p_body->'rows') <> 'array' then raise exception 'Nothing to save'; end if;
    update league.players p set phone = league.clean_phone(x->>'phone')
    from jsonb_array_elements(p_body->'rows') x where p.id = x->>'id';

  elsif p_op = 'removePlayer' then
    delete from league.players where id = p_body->>'id';

  elsif p_op = 'newLink' then
    update league.players set token = league.new_token() where id = p_body->>'id';
    if not found then raise exception 'No such player'; end if;

  else
    raise exception 'Unknown action';
  end if;
  return jsonb_build_object('ok', true);
end $$;

-- Full copy of the league data, for the admin's backups.
create or replace function public.admin_backup(p_admin text)
returns jsonb language plpgsql stable security definer set search_path = league, pg_temp as $$
begin
  perform league.require_admin(p_admin);
  return jsonb_build_object(
    'savedAt', now(),
    'players', coalesce((select jsonb_agg(to_jsonb(p) order by p.ord) from league.players p), '[]'::jsonb),
    'matches', coalesce((select jsonb_agg(to_jsonb(m) order by m.no) from league.matches m), '[]'::jsonb),
    'picks', coalesce((select jsonb_agg(to_jsonb(k) order by k.match_id, k.player_id) from league.picks k), '[]'::jsonb)
  );
end $$;

-- Only these four functions can be called from the website.
revoke all on all functions in schema league from public;
revoke all on function public.league_state(text, text), public.make_pick(text, text, text), public.admin_data(text),
  public.admin_action(text, text, jsonb), public.admin_backup(text) from public;
do $$
declare r text;
begin
  foreach r in array array['anon', 'authenticated'] loop
    if exists (select 1 from pg_roles where rolname = r) then
      execute format('revoke all on all tables in schema league from %I', r);
      execute format('revoke all on all functions in schema league from %I', r);
      execute format('grant execute on function public.league_state(text, text), public.make_pick(text, text, text), public.admin_data(text), public.admin_action(text, text, jsonb), public.admin_backup(text) to %I', r);
    end if;
  end loop;
end $$;

-- ---------- first-time data (only if the league is empty) ----------
insert into league.settings (id, admin_key) values (1, league.new_token(24)) on conflict (id) do nothing;

do $$
begin
  if exists (select 1 from league.players) or exists (select 1 from league.matches) then return; end if;
  insert into league.players (id, name, token, ord)
  select 'p' || lpad(i::text, 2, '0'), n, league.new_token(), i
  from unnest(array['Gautam Jain', 'Akshay Nanda', 'Akshay Garg', 'Sanket Yadav', 'Gulshan Saini', 'Ayush Bansal', 'Pooja Karki', 'Bittoo Sharma', 'Abhishek Sharma', 'Anshul Raheja', 'Puneet Manchanda', 'Aman Verma']) with ordinality as x(n, i);
  insert into league.matches (id, no, date, slot, t1, t2, venue, stage) values
    ('001', 1, '2027-03-28', 'evening', 'RCB', 'SRH', 'Bengaluru', 'league'),
    ('002', 2, '2027-03-29', 'evening', 'MI', 'KKR', 'Mumbai', 'league'),
    ('003', 3, '2027-03-30', 'evening', 'RR', 'CSK', 'Jaipur', 'league'),
    ('004', 4, '2027-03-31', 'evening', 'PBKS', 'GT', 'Mohali', 'league'),
    ('005', 5, '2027-04-01', 'evening', 'LSG', 'DC', 'Lucknow', 'league'),
    ('006', 6, '2027-04-02', 'evening', 'KKR', 'SRH', 'Kolkata', 'league'),
    ('007', 7, '2027-04-03', 'evening', 'CSK', 'PBKS', 'Chennai', 'league'),
    ('008', 8, '2027-04-04', 'afternoon', 'DC', 'MI', 'Delhi', 'league'),
    ('009', 9, '2027-04-04', 'evening', 'GT', 'RR', 'Ahmedabad', 'league'),
    ('010', 10, '2027-04-05', 'afternoon', 'SRH', 'LSG', 'Hyderabad', 'league'),
    ('011', 11, '2027-04-05', 'evening', 'RCB', 'CSK', 'Bengaluru', 'league'),
    ('012', 12, '2027-04-06', 'evening', 'KKR', 'PBKS', 'Kolkata', 'league'),
    ('013', 13, '2027-04-07', 'evening', 'RR', 'MI', 'Jaipur', 'league'),
    ('014', 14, '2027-04-08', 'evening', 'DC', 'GT', 'Delhi', 'league'),
    ('015', 15, '2027-04-09', 'evening', 'KKR', 'LSG', 'Kolkata', 'league'),
    ('016', 16, '2027-04-10', 'evening', 'RR', 'RCB', 'Jaipur', 'league'),
    ('017', 17, '2027-04-11', 'afternoon', 'PBKS', 'SRH', 'Mohali', 'league'),
    ('018', 18, '2027-04-11', 'evening', 'CSK', 'DC', 'Chennai', 'league'),
    ('019', 19, '2027-04-12', 'afternoon', 'LSG', 'GT', 'Lucknow', 'league'),
    ('020', 20, '2027-04-12', 'evening', 'MI', 'RCB', 'Mumbai', 'league'),
    ('021', 21, '2027-04-13', 'evening', 'SRH', 'RR', 'Hyderabad', 'league'),
    ('022', 22, '2027-04-14', 'evening', 'CSK', 'KKR', 'Chennai', 'league'),
    ('023', 23, '2027-04-15', 'evening', 'RCB', 'LSG', 'Bengaluru', 'league'),
    ('024', 24, '2027-04-16', 'evening', 'MI', 'PBKS', 'Mumbai', 'league'),
    ('025', 25, '2027-04-17', 'evening', 'GT', 'KKR', 'Ahmedabad', 'league'),
    ('026', 26, '2027-04-18', 'afternoon', 'RCB', 'DC', 'Bengaluru', 'league'),
    ('027', 27, '2027-04-18', 'evening', 'SRH', 'CSK', 'Hyderabad', 'league'),
    ('028', 28, '2027-04-19', 'afternoon', 'KKR', 'RR', 'Kolkata', 'league'),
    ('029', 29, '2027-04-19', 'evening', 'PBKS', 'LSG', 'Mohali', 'league'),
    ('030', 30, '2027-04-20', 'evening', 'GT', 'MI', 'Ahmedabad', 'league'),
    ('031', 31, '2027-04-21', 'evening', 'SRH', 'DC', 'Hyderabad', 'league'),
    ('032', 32, '2027-04-22', 'evening', 'LSG', 'RR', 'Lucknow', 'league'),
    ('033', 33, '2027-04-23', 'evening', 'MI', 'CSK', 'Mumbai', 'league'),
    ('034', 34, '2027-04-24', 'evening', 'RCB', 'GT', 'Bengaluru', 'league'),
    ('035', 35, '2027-04-25', 'afternoon', 'DC', 'PBKS', 'Delhi', 'league'),
    ('036', 36, '2027-04-25', 'evening', 'RR', 'SRH', 'Jaipur', 'league'),
    ('037', 37, '2027-04-26', 'afternoon', 'GT', 'CSK', 'Ahmedabad', 'league'),
    ('038', 38, '2027-04-26', 'evening', 'LSG', 'KKR', 'Lucknow', 'league'),
    ('039', 39, '2027-04-27', 'evening', 'DC', 'RCB', 'Delhi', 'league'),
    ('040', 40, '2027-04-28', 'evening', 'PBKS', 'RR', 'Mohali', 'league'),
    ('041', 41, '2027-04-29', 'evening', 'MI', 'SRH', 'Mumbai', 'league'),
    ('042', 42, '2027-04-30', 'evening', 'GT', 'RCB', 'Ahmedabad', 'league'),
    ('043', 43, '2027-05-01', 'evening', 'RR', 'DC', 'Jaipur', 'league'),
    ('044', 44, '2027-05-02', 'evening', 'CSK', 'MI', 'Chennai', 'league'),
    ('045', 45, '2027-05-03', 'afternoon', 'SRH', 'KKR', 'Hyderabad', 'league'),
    ('046', 46, '2027-05-03', 'evening', 'GT', 'PBKS', 'Ahmedabad', 'league'),
    ('047', 47, '2027-05-04', 'evening', 'MI', 'LSG', 'Mumbai', 'league'),
    ('048', 48, '2027-05-05', 'evening', 'DC', 'CSK', 'Delhi', 'league'),
    ('049', 49, '2027-05-06', 'evening', 'SRH', 'PBKS', 'Hyderabad', 'league'),
    ('050', 50, '2027-05-07', 'evening', 'LSG', 'RCB', 'Lucknow', 'league'),
    ('051', 51, '2027-05-08', 'evening', 'DC', 'KKR', 'Delhi', 'league'),
    ('052', 52, '2027-05-09', 'evening', 'RR', 'GT', 'Jaipur', 'league'),
    ('053', 53, '2027-05-10', 'afternoon', 'CSK', 'LSG', 'Chennai', 'league'),
    ('054', 54, '2027-05-10', 'evening', 'RCB', 'MI', 'Bengaluru', 'league'),
    ('055', 55, '2027-05-11', 'evening', 'PBKS', 'DC', 'Mohali', 'league'),
    ('056', 56, '2027-05-12', 'evening', 'GT', 'SRH', 'Ahmedabad', 'league'),
    ('057', 57, '2027-05-13', 'evening', 'RCB', 'KKR', 'Bengaluru', 'league'),
    ('058', 58, '2027-05-14', 'evening', 'PBKS', 'MI', 'Mohali', 'league'),
    ('059', 59, '2027-05-15', 'evening', 'LSG', 'CSK', 'Lucknow', 'league'),
    ('060', 60, '2027-05-16', 'evening', 'KKR', 'GT', 'Kolkata', 'league'),
    ('061', 61, '2027-05-17', 'afternoon', 'PBKS', 'RCB', 'Mohali', 'league'),
    ('062', 62, '2027-05-17', 'evening', 'DC', 'RR', 'Delhi', 'league'),
    ('063', 63, '2027-05-18', 'evening', 'CSK', 'SRH', 'Chennai', 'league'),
    ('064', 64, '2027-05-19', 'evening', 'RR', 'LSG', 'Jaipur', 'league'),
    ('065', 65, '2027-05-20', 'evening', 'KKR', 'MI', 'Kolkata', 'league'),
    ('066', 66, '2027-05-21', 'evening', 'CSK', 'GT', 'Chennai', 'league'),
    ('067', 67, '2027-05-22', 'evening', 'SRH', 'RCB', 'Hyderabad', 'league'),
    ('068', 68, '2027-05-23', 'evening', 'LSG', 'PBKS', 'Lucknow', 'league'),
    ('069', 69, '2027-05-24', 'afternoon', 'MI', 'RR', 'Mumbai', 'league'),
    ('070', 70, '2027-05-24', 'evening', 'KKR', 'DC', 'Kolkata', 'league'),
    ('071', 71, '2027-05-26', 'evening', 'TBD-A', 'TBD-B', '', 'Qualifier 1'),
    ('072', 72, '2027-05-27', 'evening', 'TBD-A', 'TBD-B', '', 'Eliminator'),
    ('073', 73, '2027-05-29', 'evening', 'TBD-A', 'TBD-B', '', 'Qualifier 2'),
    ('074', 74, '2027-05-31', 'evening', 'TBD-A', 'TBD-B', '', 'Final');
end $$;

notify pgrst, 'reload schema';

-- Your admin key. Keep it secret. Your admin link is <your site>?admin=<this key>
select admin_key as "Your admin key (keep it secret)" from league.settings;
