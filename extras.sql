-- What `supabase db dump` leaves out because it lives in Supabase's own
-- schemas: our access rules on uploaded files (storage) and our triggers on
-- accounts (auth), such as the one that makes a profile when someone signs up.
-- Prints SQL that puts them back. Run with: psql -XAt -v ON_ERROR_STOP=1 -f extras.sql
select format('drop policy if exists %I on %I.%I;', policyname, schemaname, tablename) || E'\n' ||
       format('create policy %I on %I.%I as %s for %s to %s', policyname, schemaname, tablename, permissive, cmd,
              (select string_agg(case when r = 'public' then 'public' else quote_ident(r) end, ', ') from unnest(roles) r)) ||
       coalesce(' using (' || qual || ')', '') || coalesce(' with check (' || with_check || ')', '') || ';'
from pg_policies where schemaname in ('storage', 'auth')
order by schemaname, tablename, policyname;

select format('drop trigger if exists %I on %I.%I;', t.tgname, n.nspname, c.relname) || E'\n' || pg_get_triggerdef(t.oid) || ';'
from pg_trigger t
join pg_class c on c.oid = t.tgrelid join pg_namespace n on n.oid = c.relnamespace
join pg_proc p on p.oid = t.tgfoid join pg_namespace pn on pn.oid = p.pronamespace
where not t.tgisinternal and n.nspname in ('auth', 'storage') and pn.nspname = 'public'
order by 1;
