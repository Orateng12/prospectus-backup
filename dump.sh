#!/usr/bin/env bash
# Write a complete copy of the database at $1 (a connection string) to folder $2.
# Used by the nightly job; needs Docker, psql and Node.
set -euo pipefail
url="$1"; out="$2"; here="$(cd "$(dirname "$0")" && pwd)"
cli="${SUPABASE_CLI:-npx --yes supabase@${SUPABASE_CLI_VERSION:-2.122.1}}"
mkdir -p "$out"
# Counted before and after: someone may sign up while the dump runs.
psql "$url" -XAt -v ON_ERROR_STOP=1 -f "$here/counts.sql" > "$out/counts-before.txt"
$cli db dump --db-url "$url" -f "$out/roles.sql" --role-only
# Supabase's own settings for its internal roles: a new project has them, and
# only Supabase may grant them, so restoring the line would fail.
sed -i '/^GRANT SET ON PARAMETER /d' "$out/roles.sql"
$cli db dump --db-url "$url" -f "$out/schema.sql"
# The two storage tables are Supabase-internal and refuse to be restored.
$cli db dump --db-url "$url" -f "$out/data.sql" --use-copy --data-only -x storage.buckets_vectors -x storage.vector_indexes
# Which migrations have run. Without it the next deploy would run them all again.
$cli db dump --db-url "$url" -f "$out/history_schema.sql" --schema supabase_migrations
$cli db dump --db-url "$url" -f "$out/history_data.sql" --use-copy --data-only --schema supabase_migrations
psql "$url" -XAt -v ON_ERROR_STOP=1 -f "$here/extras.sql" > "$out/extras.sql"
psql "$url" -XAt -v ON_ERROR_STOP=1 -f "$here/counts.sql" > "$out/counts.txt"
