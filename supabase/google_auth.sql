-- =====================================================================
-- Google sign-in support — run ONCE in Supabase → SQL Editor.
-- Safe to re-run. Does NOT drop or empty any table (unlike schema.sql).
-- schema.sql already contains the same definitions, so a fresh install
-- from schema.sql does not need this file.
--
-- Profiles are created by the DB trigger `on_auth_user_created`
-- (insert ... on conflict (id) do nothing), not by the app. The app has no
-- insert/update rights on profiles, so these two changes live here:
--
--  1. handle_new_user(): a Google sign-up has no `name` from our sign-up
--     form, so fall back to Google's `full_name` / `name`, then the email
--     prefix. Still `on conflict do nothing` → never overwrites a profile.
--
--  2. sync_my_profile(): called by the app after a Google sign-in
--     (lib/account_session.dart). For the CALLER only (auth.uid()):
--       * creates the profile if it is somehow missing (idempotent);
--       * fills `name` only when it is empty;
--       * sets is_provider = true only when the caller's metadata role is
--         'provider' (what email sign-up already does on insert);
--     It never changes is_admin and never clears anything.
-- =====================================================================

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, name, phone, business_name, service_type, is_provider)
  values (
    new.id,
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

create or replace function public.sync_my_profile()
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
    -- is_admin deliberately untouched
end;
$$;

revoke all on function public.sync_my_profile() from public, anon;
grant execute on function public.sync_my_profile() to authenticated;

notify pgrst, 'reload schema';
