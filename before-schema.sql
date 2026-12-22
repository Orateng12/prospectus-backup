-- Run in the new project just before schema.sql.
--
-- A new Supabase project hands every table and function created in `public` to
-- logged-out visitors (anon) and signed-in learners (authenticated) by
-- default. A dump lists what is granted, never what was taken away, so without
-- this a restore quietly reopens tables that production keeps closed
-- (user_consents, waitlist_contacts...). Found by the first restore test,
-- 2026-12-22. With the defaults off, each grant comes from the dump alone;
-- schema.sql ends by putting production's own defaults back.
do $$
declare s text; k text;
begin
  foreach s in array array['public', 'archive'] loop
    execute format('create schema if not exists %I', s);
    foreach k in array array['tables', 'functions', 'sequences'] loop
      execute format('alter default privileges for role postgres in schema %I revoke all on %s from anon, authenticated, service_role', s, k);
    end loop;
  end loop;
end $$;
