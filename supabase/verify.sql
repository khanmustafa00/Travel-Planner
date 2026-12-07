-- =====================================================================
-- Run AFTER schema.sql. Read-only checks — changes nothing.
-- =====================================================================

-- 1. Every column the app reads/writes. Compare with supabase/AUDIT.md.
select table_name, column_name, data_type, is_nullable, column_default
from information_schema.columns
where table_schema = 'public'
  and table_name in ('profiles', 'listings', 'closures', 'itineraries', 'destination_requests')
order by table_name, ordinal_position;

-- 2. RLS must be ON for all five tables (rowsecurity = true).
select tablename, rowsecurity
from pg_tables
where schemaname = 'public'
  and tablename in ('profiles', 'listings', 'closures', 'itineraries', 'destination_requests');

-- 3. All policies (public tables + storage bucket).
select schemaname, tablename, policyname, cmd, roles
from pg_policies
where schemaname = 'public'
   or (schemaname = 'storage' and policyname like 'listing_photos_%')
order by schemaname, tablename, cmd;

-- 4. Triggers on auth.users. Expect ONLY on_auth_user_created.
--    Any other trigger here that inserts into an old table will make
--    sign-up fail with "Database error saving new user".
select tgname, pg_get_triggerdef(oid)
from pg_trigger
where tgrelid = 'auth.users'::regclass and not tgisinternal;

-- 5. Profiles vs auth users. Check the is_admin column carefully.
select u.email, p.is_admin, p.is_provider,
       u.raw_user_meta_data ->> 'role' as app_role
from auth.users u
left join public.profiles p on p.id = u.id
order by u.created_at;

-- 6. Storage bucket must exist and be public.
select id, public from storage.buckets where id = 'listing-photos';
