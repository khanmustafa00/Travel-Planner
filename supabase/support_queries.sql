-- =====================================================================
-- Customer Support queries
-- Run once in: Supabase dashboard → SQL Editor → New query
-- Safe to re-run (does not drop data).
--
-- The app never writes this table directly: the `support_query` Edge
-- Function inserts with the service role (bypassing RLS), then emails the
-- admin. The row is saved first so nothing is lost if the email fails.
-- =====================================================================

create table if not exists public.support_queries (
  id            uuid        primary key default gen_random_uuid(),
  user_id       uuid        references auth.users(id) on delete set null,
  name          text        not null check (char_length(name) between 1 and 200),
  email         text        not null check (char_length(email) between 3 and 320),
  message       text        not null check (char_length(message) between 1 and 5000),
  status        text        not null default 'open'
                            check (status in ('open', 'answered', 'closed')),
  email_sent    boolean     not null default false,
  email_error   text,
  created_at    timestamptz not null default now()
);

create index if not exists support_queries_created_at_idx
  on public.support_queries (created_at desc);

alter table public.support_queries enable row level security;

-- This project grants table privileges explicitly (see schema.sql §7), so
-- without these even the Edge Function's service role cannot insert.
grant usage on schema public to service_role, authenticated;
grant select, insert, update on public.support_queries to service_role;
-- Signed-in users get table access, but RLS below limits it to admins.
grant select, update on public.support_queries to authenticated;

-- Admins can read and update queries (e.g. mark answered). Nobody else can
-- read them; inserts come only from the Edge Function (service role).
drop policy if exists "support_queries admin read"   on public.support_queries;
drop policy if exists "support_queries admin update" on public.support_queries;

create policy "support_queries admin read"
  on public.support_queries for select
  to authenticated
  using (public.is_admin());

create policy "support_queries admin update"
  on public.support_queries for update
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());
