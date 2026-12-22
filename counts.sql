-- One line per table and per rule, to compare a restored database with the
-- original. Counts and names only, never a row's contents.
-- Run with: psql -XAt -v ON_ERROR_STOP=1 -f counts.sql
select 'rows ' || schemaname || '.' || tablename || ' ' ||
       (xpath('/row/c/text()', query_to_xml(format('select count(*) c from %I.%I', schemaname, tablename), false, true, '')))[1]::text
from pg_tables
where schemaname in ('public', 'archive', 'supabase_migrations') or (schemaname, tablename) in (('auth', 'users'), ('auth', 'identities'), ('storage', 'buckets'), ('storage', 'objects'))
union all select 'policy ' || schemaname || '.' || tablename || '.' || policyname from pg_policies where schemaname in ('public', 'archive', 'storage', 'auth')
union all select 'rls ' || schemaname || '.' || tablename || ' ' || rowsecurity from pg_tables where schemaname in ('public', 'archive')
union all select 'trigger ' || n.nspname || '.' || c.relname || '.' || t.tgname
  from pg_trigger t join pg_class c on c.oid = t.tgrelid join pg_namespace n on n.oid = c.relnamespace
  join pg_proc p on p.oid = t.tgfoid join pg_namespace pn on pn.oid = p.pronamespace
  where not t.tgisinternal and pn.nspname = 'public'
union all select 'function ' || p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
union all select 'grants ' || table_schema || '.' || table_name || ' ' || grantee || ' ' || string_agg(privilege_type, ',' order by privilege_type)
  from information_schema.role_table_grants where table_schema in ('public', 'archive') and grantee in ('anon', 'authenticated', 'service_role')
  group by table_schema, table_name, grantee
union all select 'execute ' || p.oid::regprocedure || ' ' || r from pg_proc p join pg_namespace n on n.oid = p.pronamespace,
  unnest(array['anon', 'authenticated', 'service_role']) r
  where n.nspname = 'public' and has_function_privilege(r, p.oid, 'execute')
    and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
union all select 'column grants ' || a.attrelid::regclass || '.' || a.attname || ' ' || a.attacl::text
  from pg_attribute a join pg_class c on c.oid = a.attrelid join pg_namespace n on n.oid = c.relnamespace
  where a.attacl is not null and n.nspname in ('public', 'archive')
union all select 'defaults ' || defaclnamespace::regnamespace || ' ' || defaclrole::regrole || ' ' || defaclobjtype::text || ' ' ||
  (select string_agg(x::text, ' ' order by x::text) from unnest(defaclacl) x)
  from pg_default_acl where defaclrole = 'postgres'::regrole and defaclnamespace in (select oid from pg_namespace where nspname in ('public', 'archive'))
order by 1;
