-- Momo & Friends: partner and crew sync.
--
-- Privacy rule for this whole schema: her health log never comes here. Only the
-- mascot state she chooses to share, plus care actions (gifts, missions,
-- guesses, SOS) between people she has linked with.
--
-- Users sign in anonymously (Supabase Auth, anonymous sign-ins enabled), so no
-- email or phone number is ever collected.

create extension if not exists pgcrypto;

------------------------------------------------------------------------------
-- Tables
------------------------------------------------------------------------------

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  role text not null check (role in ('tracker', 'partner')),
  display_name text not null default '' check (char_length(display_name) <= 40),
  created_at timestamptz not null default now()
);

-- Kept apart from profiles so linked people can never read each other's token.
create table public.push_tokens (
  user_id uuid primary key references auth.users (id) on delete cascade,
  token text not null check (char_length(token) <= 200),
  updated_at timestamptz not null default now()
);

create table public.invites (
  code text primary key check (code ~ '^[0-9]{6}$'),
  owner uuid not null references auth.users (id) on delete cascade,
  kind text not null check (kind in ('partner', 'crew')),
  expires_at timestamptz not null default now() + interval '24 hours'
);

-- A link lets `member` see `owner`'s shared mascot. Partner links go one way
-- (the partner sees her); crew links are created in both directions.
create table public.links (
  id bigint generated always as identity primary key,
  owner uuid not null references auth.users (id) on delete cascade,
  member uuid not null references auth.users (id) on delete cascade,
  kind text not null check (kind in ('partner', 'crew')),
  created_at timestamptz not null default now(),
  unique (owner, member),
  check (owner <> member)
);
create index links_member_idx on public.links (member);

-- What she chose to share. The app writes null into anything she did not allow.
create table public.mascot_states (
  owner uuid primary key references auth.users (id) on delete cascade,
  mascot text not null check (char_length(mascot) <= 20),
  paused boolean not null default false,
  phase text check (phase in ('menstrual', 'follicular', 'ovulation', 'luteal')),
  mood text check (char_length(mood) <= 20),
  fine_today boolean not null default false,
  cycle_day int check (cycle_day between 1 and 120),
  next_period date,
  fertile_start date,
  fertile_end date,
  comfort jsonb not null default '[]'::jsonb check (jsonb_typeof(comfort) = 'array' and pg_column_size(comfort) < 4000),
  updated_at timestamptz not null default now()
);

create table public.gifts (
  id bigint generated always as identity primary key,
  sender uuid not null references auth.users (id) on delete cascade,
  recipient uuid not null references auth.users (id) on delete cascade,
  kind text not null check (kind in ('hug', 'tea', 'flowers', 'chocolate')),
  created_at timestamptz not null default now()
);
create index gifts_recipient_idx on public.gifts (recipient, created_at desc);
create index gifts_sender_idx on public.gifts (sender, created_at desc);

create table public.missions (
  id bigint generated always as identity primary key,
  owner uuid not null references auth.users (id) on delete cascade,
  partner uuid not null references auth.users (id) on delete cascade,
  day date not null,
  mission_key text not null check (char_length(mission_key) <= 40),
  done_at timestamptz,
  confirmed_at timestamptz,
  unique (owner, partner, day)
);

create table public.mood_guesses (
  id bigint generated always as identity primary key,
  owner uuid not null references auth.users (id) on delete cascade,
  guesser uuid not null references auth.users (id) on delete cascade,
  day date not null,
  guess text not null check (char_length(guess) <= 20),
  actual text check (char_length(actual) <= 20),
  revealed_at timestamptz,
  unique (owner, guesser, day)
);

create table public.sos (
  id bigint generated always as identity primary key,
  sender uuid not null references auth.users (id) on delete cascade,
  kind text not null check (kind in ('cramps', 'hug')),
  created_at timestamptz not null default now()
);
create index sos_sender_idx on public.sos (sender, created_at desc);

-- Momo's Room: decorated by her and her partner together.
create table public.rooms (
  owner uuid primary key references auth.users (id) on delete cascade,
  items jsonb not null default '[]'::jsonb check (jsonb_typeof(items) = 'array' and jsonb_array_length(items) <= 30),
  updated_at timestamptz not null default now()
);

-- Failed invite attempts, to stop anyone guessing codes.
create table public.invite_attempts (
  user_id uuid not null references auth.users (id) on delete cascade,
  at timestamptz not null default now()
);
create index invite_attempts_idx on public.invite_attempts (user_id, at);

------------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------------

-- True when `viewer` may see `owner`'s shared mascot.
create function public.can_see(owner uuid, viewer uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select owner = viewer or exists (select 1 from links l where l.owner = can_see.owner and l.member = can_see.viewer);
$$;

-- True when the two users are linked in either direction.
create function public.are_linked(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from links l where (l.owner = a and l.member = b) or (l.owner = b and l.member = a));
$$;

------------------------------------------------------------------------------
-- Row level security
------------------------------------------------------------------------------

alter table public.profiles enable row level security;
alter table public.push_tokens enable row level security;
alter table public.invites enable row level security;
alter table public.links enable row level security;
alter table public.mascot_states enable row level security;
alter table public.gifts enable row level security;
alter table public.missions enable row level security;
alter table public.mood_guesses enable row level security;
alter table public.sos enable row level security;
alter table public.rooms enable row level security;
alter table public.invite_attempts enable row level security;

create policy "read own or linked profile" on public.profiles for select to authenticated
  using (id = auth.uid() or public.are_linked(id, auth.uid()));
create policy "create own profile" on public.profiles for insert to authenticated with check (id = auth.uid());
create policy "update own profile" on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

create policy "own push token" on public.push_tokens for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy "read own invites" on public.invites for select to authenticated using (owner = auth.uid());
create policy "delete own invites" on public.invites for delete to authenticated using (owner = auth.uid());

create policy "read my links" on public.links for select to authenticated
  using (owner = auth.uid() or member = auth.uid());
-- One tap to disconnect, from either side.
create policy "remove my links" on public.links for delete to authenticated
  using (owner = auth.uid() or member = auth.uid());

create policy "read visible mascots" on public.mascot_states for select to authenticated
  using (public.can_see(owner, auth.uid()));
create policy "write own mascot" on public.mascot_states for insert to authenticated with check (owner = auth.uid());
create policy "update own mascot" on public.mascot_states for update to authenticated
  using (owner = auth.uid()) with check (owner = auth.uid());
create policy "delete own mascot" on public.mascot_states for delete to authenticated using (owner = auth.uid());

create policy "read my gifts" on public.gifts for select to authenticated
  using (sender = auth.uid() or recipient = auth.uid());
create policy "send gifts to linked people" on public.gifts for insert to authenticated
  with check (sender = auth.uid() and public.are_linked(sender, recipient));

-- Missions and guesses change only through the functions below.
create policy "read my missions" on public.missions for select to authenticated
  using (owner = auth.uid() or partner = auth.uid());

-- The guesser never sees her answer before she reveals it: see my_mood_guesses().
create policy "owner reads guesses" on public.mood_guesses for select to authenticated using (owner = auth.uid());

create policy "read sos from people I see" on public.sos for select to authenticated
  using (public.can_see(sender, auth.uid()));
create policy "send own sos" on public.sos for insert to authenticated with check (sender = auth.uid());

create policy "read visible rooms" on public.rooms for select to authenticated using (public.can_see(owner, auth.uid()));
create policy "create own room" on public.rooms for insert to authenticated with check (owner = auth.uid());

------------------------------------------------------------------------------
-- Functions (the only way to make invites, links, missions and guesses)
------------------------------------------------------------------------------

create function public.create_invite(invite_kind text) returns public.invites
language plpgsql volatile security definer set search_path = public as $$
declare
  result invites;
  attempt int := 0;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if invite_kind not in ('partner', 'crew') then raise exception 'bad kind'; end if;
  -- One live code per person and kind.
  delete from invites where owner = auth.uid() and (kind = invite_kind or expires_at < now());
  loop
    attempt := attempt + 1;
    begin
      insert into invites (code, owner, kind)
      values (lpad((floor(random() * 1000000))::int::text, 6, '0'), auth.uid(), invite_kind)
      returning * into result;
      return result;
    exception when unique_violation then
      if attempt > 20 then raise; end if;
    end;
  end loop;
end;
$$;

-- Returns the new link, or null when the code is wrong or expired.
create function public.redeem_invite(invite_code text) returns public.links
language plpgsql volatile security definer set search_path = public as $$
declare
  inv invites;
  me uuid := auth.uid();
  my_role text;
  result links;
begin
  if me is null then raise exception 'not signed in'; end if;
  if (select count(*) from invite_attempts where user_id = me and at > now() - interval '1 hour') >= 10 then
    raise exception 'too many attempts' using errcode = 'P0002';
  end if;

  select * into inv from invites where code = invite_code and expires_at > now();
  if inv.code is null then
    -- Return nothing rather than raising, so the failed attempt is kept and
    -- counts towards the limit above.
    insert into invite_attempts (user_id) values (me);
    return null;
  end if;
  if inv.owner = me then raise exception 'own code' using errcode = 'P0003'; end if;

  select role into my_role from profiles where id = me;
  if my_role is null then raise exception 'no profile'; end if;
  -- A partner joins her world; crew members are people who track their own cycle.
  if inv.kind = 'crew' and my_role <> 'tracker' then raise exception 'crew is for trackers' using errcode = 'P0004'; end if;

  insert into links (owner, member, kind) values (inv.owner, me, inv.kind)
  on conflict (owner, member) do update set kind = excluded.kind
  returning * into result;
  if inv.kind = 'crew' then
    insert into links (owner, member, kind) values (me, inv.owner, 'crew') on conflict (owner, member) do nothing;
  end if;

  delete from invites where code = inv.code;
  return result;
end;
$$;

-- Removes every link between me and `other`, in both directions.
create function public.disconnect(other uuid) returns void
language sql volatile security definer set search_path = public as $$
  delete from links where (owner = auth.uid() and member = other) or (owner = other and member = auth.uid());
$$;

create function public.complete_mission(her uuid, mission_day date, key text) returns public.missions
language plpgsql volatile security definer set search_path = public as $$
declare
  result missions;
begin
  if not exists (select 1 from links where owner = her and member = auth.uid() and kind = 'partner') then
    raise exception 'not her partner';
  end if;
  if mission_day not between current_date - 1 and current_date + 1 then raise exception 'bad day'; end if;
  insert into missions (owner, partner, day, mission_key, done_at)
  values (her, auth.uid(), mission_day, key, now())
  on conflict (owner, partner, day) do update set done_at = coalesce(missions.done_at, now())
  returning * into result;
  return result;
end;
$$;

create function public.confirm_mission(mission_id bigint) returns public.missions
language plpgsql volatile security definer set search_path = public as $$
declare
  result missions;
begin
  update missions set confirmed_at = coalesce(confirmed_at, now())
  where id = mission_id and owner = auth.uid() and done_at is not null
  returning * into result;
  if result.id is null then raise exception 'not found'; end if;
  return result;
end;
$$;

create function public.submit_guess(her uuid, guess_day date, my_guess text) returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  if not exists (select 1 from links where owner = her and member = auth.uid()) then raise exception 'not linked'; end if;
  if guess_day not between current_date - 1 and current_date + 1 then raise exception 'bad day'; end if;
  insert into mood_guesses (owner, guesser, day, guess) values (her, auth.uid(), guess_day, my_guess)
  on conflict (owner, guesser, day) do update set guess = excluded.guess where mood_guesses.revealed_at is null;
end;
$$;

create function public.reveal_mood(guess_id bigint, my_mood text) returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  update mood_guesses set actual = my_mood, revealed_at = now()
  where id = guess_id and owner = auth.uid() and revealed_at is null;
  if not found then raise exception 'not found'; end if;
end;
$$;

-- The guesser's view: her answer appears only once she has revealed it.
create function public.my_mood_guesses() returns table (id bigint, owner uuid, guesser uuid, day date, guess text, actual text, revealed_at timestamptz)
language sql stable security definer set search_path = public as $$
  select g.id, g.owner, g.guesser, g.day, g.guess, case when g.revealed_at is null then null else g.actual end, g.revealed_at
  from mood_guesses g
  where g.guesser = auth.uid() or g.owner = auth.uid()
  order by g.day desc
  limit 120;
$$;

-- She or her partner can decorate her room.
create function public.set_room_items(her uuid, new_items jsonb) returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  if not (her = auth.uid() or exists (select 1 from links where owner = her and member = auth.uid() and kind = 'partner')) then
    raise exception 'not allowed';
  end if;
  if jsonb_typeof(new_items) <> 'array' or jsonb_array_length(new_items) > 30 then raise exception 'bad items'; end if;
  insert into rooms (owner, items, updated_at) values (her, new_items, now())
  on conflict (owner) do update set items = excluded.items, updated_at = now();
end;
$$;

-- Lets someone leave completely: everything about them is deleted.
create function public.delete_me() returns void
language sql volatile security definer set search_path = public as $$
  delete from links where owner = auth.uid() or member = auth.uid();
  delete from mascot_states where owner = auth.uid();
  delete from rooms where owner = auth.uid();
  delete from gifts where sender = auth.uid() or recipient = auth.uid();
  delete from missions where owner = auth.uid() or partner = auth.uid();
  delete from mood_guesses where owner = auth.uid() or guesser = auth.uid();
  delete from sos where sender = auth.uid();
  delete from invites where owner = auth.uid();
  delete from push_tokens where user_id = auth.uid();
  delete from profiles where id = auth.uid();
$$;

revoke all on function public.can_see(uuid, uuid), public.are_linked(uuid, uuid) from public, anon;
revoke all on function public.create_invite(text), public.redeem_invite(text), public.disconnect(uuid),
  public.complete_mission(uuid, date, text), public.confirm_mission(bigint), public.submit_guess(uuid, date, text),
  public.reveal_mood(bigint, text), public.my_mood_guesses(), public.set_room_items(uuid, jsonb), public.delete_me()
  from public, anon;
grant execute on function public.can_see(uuid, uuid), public.are_linked(uuid, uuid),
  public.create_invite(text), public.redeem_invite(text), public.disconnect(uuid),
  public.complete_mission(uuid, date, text), public.confirm_mission(bigint), public.submit_guess(uuid, date, text),
  public.reveal_mood(bigint, text), public.my_mood_guesses(), public.set_room_items(uuid, jsonb), public.delete_me()
  to authenticated;

-- Live updates in the app.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.links, public.mascot_states, public.gifts,
      public.missions, public.mood_guesses, public.sos, public.rooms;
  end if;
end;
$$;
