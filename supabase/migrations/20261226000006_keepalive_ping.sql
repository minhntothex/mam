-- ============================================================================
-- Mâm — Lightweight read-only RPC for scheduled keep-alive pings
-- Executes a minimal PostgreSQL query without exposing any user table data.
-- ============================================================================

create or replace function public.keepalive_ping()
returns timestamptz
language sql
volatile
set search_path = ''
as $$
  select now();
$$;

revoke all on function public.keepalive_ping() from public;
grant execute on function public.keepalive_ping() to anon, authenticated;
