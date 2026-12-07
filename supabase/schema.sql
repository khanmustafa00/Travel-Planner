-- =====================================================================
-- Travel Planner — complete Supabase schema
-- Run the WHOLE file once in: Supabase dashboard → SQL Editor → New query
--
-- !! WARNING !!  This DROPS and recreates the app tables:
--    profiles, listings, closures, itineraries, destination_requests
--    Any rows in them are deleted. Auth users (auth.users) are NOT touched.
--    Safe to re-run: every object is dropped / replaced first.
--
-- Date columns the app fills (start_date, end_date, saved_at, requested_at)
-- are `timestamp` (no time zone) on purpose: the app sends local times via
-- DateTime.toIso8601String() with no offset, and `timestamp` returns them
-- unchanged. `timestamptz` would read them as UTC and shift them by +5h.
-- =====================================================================

begin;

-- ---------------------------------------------------------------------
-- 0. Clean slate
-- ---------------------------------------------------------------------
drop trigger  if exists on_auth_user_created on auth.users;
drop table    if exists public.destination_requests cascade;
drop table    if exists public.itineraries          cascade;
drop table    if exists public.closures             cascade;
drop table    if exists public.listings             cascade;
drop table    if exists public.profiles             cascade;
drop function if exists public.is_admin()           cascade;
drop function if exists public.handle_new_user()    cascade;
drop function if exists public.sync_my_profile()    cascade;
drop function if exists public.set_updated_at()     cascade;


-- ---------------------------------------------------------------------
-- 1. PROFILES  — one row per auth user; holds the roles the DB trusts.
--    The app routes on auth user_metadata.role, but user_metadata can be
--    edited by the user themself, so RLS checks profiles.is_admin instead.
--    One account can be traveler AND provider (is_provider) AND admin.
-- ---------------------------------------------------------------------
create table public.profiles (
  id            uuid        primary key references auth.users(id) on delete cascade,
  name          text,
  phone         text,
  business_name text,
  service_type  text,
  is_provider   boolean     not null default false,
  is_admin      boolean     not null default false,
  created_at    timestamptz not null default now()
);

-- Runs as table owner, so it bypasses RLS on profiles (no recursion).
create function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select p.is_admin from public.profiles p where p.id = auth.uid()),
    false
  );
$$;

-- Creates the profile from the signUp() `data` map (signup_screen.dart).
-- A user can never make themself admin through sign-up.
create function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, name, phone, business_name, service_type, is_provider)
  values (
    new.id,
    -- Google sign-up has no form `name`: use Google's full_name, then email.
    coalesce(
      nullif(trim(new.raw_user_meta_data ->> 'name'), ''),
      nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''),
      nullif(split_part(coalesce(new.email, ''), '@', 1), '')
    ),
    new.raw_user_meta_data ->> 'phone',
    new.raw_user_meta_data ->> 'business_name',
    new.raw_user_meta_data ->> 'service_type',
    coalesce(new.raw_user_meta_data ->> 'role', '') = 'provider'
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Called by the app after Google sign-in (lib/account_session.dart), for the
-- caller only: creates a missing profile, fills an empty name, applies a
-- metadata role of 'provider'. Never touches is_admin. Idempotent.
create function public.sync_my_profile()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  u auth.users%rowtype;
  meta_name text;
begin
  select * into u from auth.users where id = auth.uid();
  if not found then
    return;
  end if;

  meta_name := coalesce(
    nullif(trim(u.raw_user_meta_data ->> 'name'), ''),
    nullif(trim(u.raw_user_meta_data ->> 'full_name'), ''),
    nullif(split_part(coalesce(u.email, ''), '@', 1), '')
  );

  insert into public.profiles (id, name, is_provider)
  values (
    u.id,
    meta_name,
    coalesce(u.raw_user_meta_data ->> 'role', '') = 'provider'
  )
  on conflict (id) do update set
    name        = coalesce(nullif(trim(public.profiles.name), ''), excluded.name),
    is_provider = public.profiles.is_provider or excluded.is_provider;
end;
$$;

-- Backfill profiles for accounts that already exist. Existing admins
-- (user_metadata.role = 'admin') keep admin rights — check them in verify.sql.
insert into public.profiles (id, name, phone, business_name, service_type, is_provider, is_admin)
select
  u.id,
  u.raw_user_meta_data ->> 'name',
  u.raw_user_meta_data ->> 'phone',
  u.raw_user_meta_data ->> 'business_name',
  u.raw_user_meta_data ->> 'service_type',
  coalesce(u.raw_user_meta_data ->> 'role', '') = 'provider',
  coalesce(u.raw_user_meta_data ->> 'role', '') = 'admin'
from auth.users u
on conflict (id) do nothing;

alter table public.profiles enable row level security;

create policy profiles_select on public.profiles
  for select to authenticated
  using (id = auth.uid() or public.is_admin());
-- No insert/update/delete policies: only the trigger and the SQL editor
-- write profiles, so nobody can grant themself is_admin from the app.


-- ---------------------------------------------------------------------
-- 2. updated_at helper
-- ---------------------------------------------------------------------
create function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;


-- ---------------------------------------------------------------------
-- 3. LISTINGS  — MockListing.toSupabase() / fromSupabase()  (mock_data.dart)
-- ---------------------------------------------------------------------
create table public.listings (
  id               text        primary key,                 -- 'list_<uuid>' or seed ids
  provider_id      uuid        not null references auth.users(id) on delete cascade,
  type             text        not null check (type in ('guesthouse', 'transport', 'restaurant')),
  business_name    text        not null,
  destination      text        not null,
  status           text        not null default 'pending'
                               check (status in ('pending', 'approved', 'rejected')),
  rejection_reason text,
  details          jsonb       not null default '{}'::jsonb, -- rooms / routes / vehicles / menu / photos …
  created_at       timestamptz not null default now(),       -- fetchListings() orders by this
  updated_at       timestamptz not null default now()
);

create index listings_status_idx      on public.listings (status);
create index listings_provider_id_idx on public.listings (provider_id);
create index listings_destination_idx on public.listings (destination);

create trigger listings_set_updated_at
  before update on public.listings
  for each row execute function public.set_updated_at();

alter table public.listings enable row level security;

-- Travelers (even logged out) see approved; providers also see their own;
-- admins see everything.
create policy listings_select on public.listings
  for select to anon, authenticated
  using (status = 'approved' or provider_id = auth.uid() or public.is_admin());

-- upsert() = INSERT … ON CONFLICT DO UPDATE, so the INSERT check runs even
-- when the row already exists. That is why admins need an insert policy too.
create policy listings_insert on public.listings
  for insert to authenticated
  with check (
    public.is_admin()
    or (provider_id = auth.uid() and status = 'pending' and rejection_reason is null)
  );

-- Providers may edit their own rows, but every edit goes back to 'pending'
-- (they can never approve themselves). Admins may change anything.
create policy listings_update on public.listings
  for update to authenticated
  using      (public.is_admin() or provider_id = auth.uid())
  with check (public.is_admin() or (provider_id = auth.uid() and status = 'pending'));

create policy listings_delete on public.listings
  for delete to authenticated
  using (public.is_admin() or (provider_id = auth.uid() and status <> 'approved'));


-- ---------------------------------------------------------------------
-- 4. CLOSURES  — RouteClosure.toSupabase() / fromSupabase()  (mock_data.dart)
-- ---------------------------------------------------------------------
create table public.closures (
  id          text        primary key,                       -- 'cls_<ms>' from admin sheet
  route       text        not null,
  destination text        not null,
  reason      text        not null,
  start_date  timestamp   not null,                          -- fetchClosures() orders by this
  end_date    timestamp   not null,
  map_url     text,
  created_at  timestamptz not null default now(),
  constraint closures_dates_chk check (end_date >= start_date)
);

alter table public.closures enable row level security;

create policy closures_select on public.closures
  for select to anon, authenticated
  using (true);

create policy closures_insert on public.closures
  for insert to authenticated
  with check (public.is_admin());

create policy closures_update on public.closures
  for update to authenticated
  using (public.is_admin())
  with check (public.is_admin());

create policy closures_delete on public.closures
  for delete to authenticated
  using (public.is_admin());


-- ---------------------------------------------------------------------
-- 5. ITINERARIES  — SavedItinerary.toSupabase() / fromSupabase()
--    user_id is added by SupabaseDB.upsertItinerary() (supabase_service.dart)
-- ---------------------------------------------------------------------
create table public.itineraries (
  id           text        primary key,                      -- 'itin_<uuid>'
  user_id      uuid        not null default auth.uid()
                           references auth.users(id) on delete cascade,
  title        text        not null,
  destinations text[]      not null default '{}',
  start_date   timestamp   not null,
  end_date     timestamp   not null,
  group_size   integer     not null default 1 check (group_size >= 0),
  budget_pkr   integer     not null default 0 check (budget_pkr >= 0),
  items        jsonb       not null default '[]'::jsonb,     -- ItineraryItem.toJson() list
  saved_at     timestamp   not null default now(),           -- fetchItineraries() orders by this
  created_at   timestamptz not null default now()
);

create index itineraries_user_id_idx on public.itineraries (user_id, saved_at desc);

alter table public.itineraries enable row level security;

create policy itineraries_select on public.itineraries
  for select to authenticated
  using (user_id = auth.uid());

create policy itineraries_insert on public.itineraries
  for insert to authenticated
  with check (user_id = auth.uid());

create policy itineraries_update on public.itineraries
  for update to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

create policy itineraries_delete on public.itineraries
  for delete to authenticated
  using (user_id = auth.uid());


-- ---------------------------------------------------------------------
-- 6. DESTINATION REQUESTS — DestinationRequest.toSupabase() / fromSupabase()
-- ---------------------------------------------------------------------
create table public.destination_requests (
  id           text        primary key,                      -- 'dreq_<uuid>'
  name         text        not null,
  requested_by uuid        not null references auth.users(id) on delete cascade,
  status       text        not null default 'pending'
                           check (status in ('pending', 'approved', 'rejected')),
  requested_at timestamp   not null default now()            -- fetch orders by this
);

create index destination_requests_status_idx on public.destination_requests (status);

alter table public.destination_requests enable row level security;

-- Approved names are public (they feed MockStore.allDestinations).
create policy destination_requests_select on public.destination_requests
  for select to anon, authenticated
  using (status = 'approved' or requested_by = auth.uid() or public.is_admin());

create policy destination_requests_insert on public.destination_requests
  for insert to authenticated
  with check (public.is_admin() or (requested_by = auth.uid() and status = 'pending'));

create policy destination_requests_update on public.destination_requests
  for update to authenticated
  using (public.is_admin())
  with check (public.is_admin());

create policy destination_requests_delete on public.destination_requests
  for delete to authenticated
  using (public.is_admin());


-- ---------------------------------------------------------------------
-- 7. Table privileges (RLS above decides which rows)
-- ---------------------------------------------------------------------
grant usage on schema public to anon, authenticated;

revoke all on public.profiles, public.listings, public.closures,
              public.itineraries, public.destination_requests from anon;
grant select on public.listings, public.closures, public.destination_requests to anon;

grant select on public.profiles to authenticated;
grant select, insert, update, delete
  on public.listings, public.closures, public.itineraries, public.destination_requests
  to authenticated;

grant execute on function public.is_admin() to anon, authenticated;
revoke all on function public.sync_my_profile() from public, anon;
grant execute on function public.sync_my_profile() to authenticated;


-- ---------------------------------------------------------------------
-- 8. STORAGE — bucket 'listing-photos' (supabase_service.dart, photo_upload.dart)
--    Public bucket: getPublicUrl() links work for everyone.
-- ---------------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('listing-photos', 'listing-photos', true)
on conflict (id) do update set public = true;

drop policy if exists listing_photos_select on storage.objects;
drop policy if exists listing_photos_insert on storage.objects;
drop policy if exists listing_photos_update on storage.objects;
drop policy if exists listing_photos_delete on storage.objects;

create policy listing_photos_select on storage.objects
  for select to anon, authenticated
  using (bucket_id = 'listing-photos');

create policy listing_photos_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'listing-photos');

-- uploadBinary(..., upsert: true) needs UPDATE on files the user owns.
create policy listing_photos_update on storage.objects
  for update to authenticated
  using (bucket_id = 'listing-photos' and (owner = auth.uid() or public.is_admin()));

create policy listing_photos_delete on storage.objects
  for delete to authenticated
  using (bucket_id = 'listing-photos' and (owner = auth.uid() or public.is_admin()));


-- ---------------------------------------------------------------------
-- 9. Make PostgREST see the new columns immediately (fixes PGRST204)
-- ---------------------------------------------------------------------
notify pgrst, 'reload schema';

commit;


-- =====================================================================
-- AFTER RUNNING — make your admin account an admin (replace the email):
--
-- update public.profiles set is_admin = true
--   where id = (select id from auth.users where email = 'YOUR_ADMIN_EMAIL');
-- update auth.users
--   set raw_user_meta_data = coalesce(raw_user_meta_data, '{}'::jsonb) || '{"role":"admin"}'
--   where email = 'YOUR_ADMIN_EMAIL';
--
-- (profiles.is_admin = what the database trusts;
--  user_metadata.role = what the app uses to open the admin dashboard.
--  Set both. The admin must log out and back in afterwards.)
-- =====================================================================
