-- Privacy tests. Each block runs as one user and must leave the expected trace.
-- Users: her (tracker), bf (her partner), friend (tracker, crew), stranger.
\set ON_ERROR_STOP on
\set her    '''11111111-1111-1111-1111-111111111111'''
\set bf     '''22222222-2222-2222-2222-222222222222'''
\set friend '''33333333-3333-3333-3333-333333333333'''
\set stranger '''44444444-4444-4444-4444-444444444444'''

insert into auth.users values (:her), (:bf), (:friend), (:stranger);

create or replace function pg_temp.act_as(uid text) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', uid, false);
  execute 'set role authenticated';
end $$;

create or replace function pg_temp.check(ok boolean, what text) returns void language plpgsql as $$
begin
  if not ok then raise exception 'FAILED: %', what; end if;
  raise notice 'ok: %', what;
end $$;

-- Everyone makes a profile.
select pg_temp.act_as(:her);      insert into profiles (id, role, display_name) values (:her, 'tracker', 'Lina');
reset role; select pg_temp.act_as(:bf);       insert into profiles (id, role, display_name) values (:bf, 'partner', 'Sam');
reset role; select pg_temp.act_as(:friend);   insert into profiles (id, role, display_name) values (:friend, 'tracker', 'Maya');
reset role; select pg_temp.act_as(:stranger); insert into profiles (id, role, display_name) values (:stranger, 'tracker', 'X');
reset role;

-- She shares her mascot and makes a partner invite.
select pg_temp.act_as(:her);
insert into mascot_states (owner, mascot, phase, mood) values (:her, 'momo', 'luteal', 'sensitive');
insert into push_tokens (user_id, token) values (:her, 'ExponentPushToken[her]');
create temp table code_box as select code from create_invite('partner');
select pg_temp.check((select count(*) from invites) = 1, 'she sees her own invite');
reset role;
grant select on code_box to authenticated;

-- Strangers cannot list invites, see her mascot, or guess codes forever.
select pg_temp.act_as(:stranger);
select pg_temp.check((select count(*) from invites) = 0, 'stranger cannot list invites');
select pg_temp.check((select count(*) from mascot_states) = 0, 'stranger cannot see her mascot');
select pg_temp.check((select count(*) from profiles) = 1, 'stranger sees only own profile');
do $$
declare i int;
begin
  for i in 1..10 loop
    if (select (redeem_invite('000000')).id) is not null then raise exception 'FAILED: wrong code accepted'; end if;
  end loop;
  raise notice 'ok: a wrong code links nothing';
  begin
    perform redeem_invite('000001');
    raise exception 'FAILED: 11th attempt should be blocked';
  exception when sqlstate 'P0002' then raise notice 'ok: guessing codes is rate limited';
  end;
end $$;
do $$
begin
  insert into gifts (sender, recipient, kind) values ('44444444-4444-4444-4444-444444444444', '11111111-1111-1111-1111-111111111111', 'hug');
  raise exception 'FAILED: stranger sent a gift';
exception when insufficient_privilege or check_violation then raise notice 'ok: stranger cannot send her gifts';
end $$;
reset role;

-- Her partner redeems the code.
select pg_temp.act_as(:bf);
select redeem_invite((select code from code_box));
select pg_temp.check((select count(*) from links where owner = :her and member = :bf and kind = 'partner') = 1, 'partner link created');
select pg_temp.check((select phase from mascot_states where owner = :her) = 'luteal', 'partner sees her mascot');
select pg_temp.check((select display_name from profiles where id = :her) = 'Lina', 'partner sees her name');
select pg_temp.check((select count(*) from push_tokens) = 0, 'partner cannot read her push token');
select pg_temp.check((select count(*) from invites) = 0, 'code is used up');
insert into gifts (sender, recipient, kind) values (:bf, :her, 'tea');
select complete_mission(:her, current_date, 'warmDrink');
select submit_guess(:her, current_date, 'sensitive');
select pg_temp.check((select actual from my_mood_guesses() limit 1) is null, 'partner cannot see her answer before the reveal');
select set_room_items(:her, '["plant","lamp"]'::jsonb);
do $$
begin
  update mascot_states set mood = 'happy' where owner = '11111111-1111-1111-1111-111111111111';
  if found then raise exception 'FAILED: partner changed her mascot'; end if;
  raise notice 'ok: partner cannot change her mascot';
end $$;
do $$
begin
  perform confirm_mission((select id from missions limit 1));
  raise exception 'FAILED: partner confirmed his own mission';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok: only she can confirm a mission';
end $$;
reset role;

-- She sees his care and answers.
select pg_temp.act_as(:her);
select pg_temp.check((select count(*) from gifts where recipient = :her) = 1, 'she receives the gift');
select confirm_mission((select id from missions where owner = :her));
select reveal_mood((select id from mood_guesses where owner = :her), 'sensitive');
select pg_temp.check((select items from rooms where owner = :her) = '["plant","lamp"]'::jsonb, 'partner decorated her room');
insert into sos (sender, kind) values (:her, 'cramps');
reset role;

select pg_temp.act_as(:bf);
select pg_temp.check((select actual from my_mood_guesses() limit 1) = 'sensitive', 'partner sees the answer after the reveal');
select pg_temp.check((select confirmed_at is not null from missions limit 1), 'partner sees the mission confirmed');
select pg_temp.check((select count(*) from sos) = 1, 'partner receives her SOS');
reset role;

-- Crew: her friend joins with a crew code; both see each other.
select pg_temp.act_as(:her);
truncate code_box; insert into code_box select code from create_invite('crew');
reset role;
select pg_temp.act_as(:bf);
do $$
begin
  perform redeem_invite((select code from code_box));
  raise exception 'FAILED: partner joined a crew';
exception when sqlstate 'P0004' then raise notice 'ok: crew codes are for people who track';
end $$;
reset role;
select pg_temp.act_as(:friend);
insert into mascot_states (owner, mascot, phase) values (:friend, 'cat', 'menstrual');
select redeem_invite((select code from code_box));
select pg_temp.check((select count(*) from mascot_states) = 2, 'friend sees her mascot and her own');
select pg_temp.check((select count(*) from sos) = 1, 'crew sees her SOS too');
reset role;
select pg_temp.act_as(:her);
select pg_temp.check((select phase from mascot_states where owner = :friend) = 'menstrual', 'she sees her friend''s mascot');
reset role;
select pg_temp.act_as(:bf);
select pg_temp.check((select count(*) from mascot_states where owner = :friend) = 0, 'her partner does not see her friend');
reset role;

-- Pausing: she can stop sharing by writing a paused state.
select pg_temp.act_as(:her);
update mascot_states set paused = true, phase = null, mood = null where owner = :her;
-- One tap disconnect.
select disconnect(:bf);
reset role;
select pg_temp.act_as(:bf);
select pg_temp.check((select count(*) from mascot_states) = 0, 'after disconnect the partner sees nothing');
select pg_temp.check((select count(*) from rooms) = 0, 'after disconnect the partner cannot see her room');
do $$
begin
  perform set_room_items('11111111-1111-1111-1111-111111111111', '[]'::jsonb);
  raise exception 'FAILED: disconnected partner edited her room';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok: disconnected partner cannot edit her room';
end $$;
reset role;

-- Leaving deletes everything about her.
select pg_temp.act_as(:her);
select delete_me();
reset role;
select pg_temp.check((select count(*) from mascot_states where owner = :her) = 0, 'delete_me removes her mascot');
select pg_temp.check((select count(*) from links where owner = :her or member = :her) = 0, 'delete_me removes her links');
select pg_temp.check((select count(*) from gifts where recipient = :her) = 0, 'delete_me removes her gifts');
\echo ALL RLS TESTS PASSED
