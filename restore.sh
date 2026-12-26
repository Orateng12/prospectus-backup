#!/usr/bin/env bash
# Load an unpacked backup (folder $1) into a NEW, EMPTY Supabase project ($2,
# its Session pooler connection string), then compare it with the original.
# All or nothing: if any part fails, the new project is left as it was.
# Refuses a database that already has tables, so it can never overwrite the
# live one.
set -euo pipefail
dir="$1"; url="$2"; here="$(cd "$(dirname "$0")" && pwd)"
tables="$(psql "$url" -XAtc "select count(*) from pg_tables where schemaname = 'public'")"
if [ "$tables" != 0 ]; then
  echo "This database already has $tables tables. Restore into a new, empty project." >&2; exit 2
fi
psql -Xq --single-transaction -v ON_ERROR_STOP=1 \
  --file "$dir/roles.sql" --file "$here/before-schema.sql" --file "$dir/schema.sql" \
  --command 'SET session_replication_role = replica' \
  --file "$dir/data.sql" \
  --file "$dir/history_schema.sql" --file "$dir/history_data.sql" \
  --command 'SET session_replication_role = origin' \
  --file "$dir/extras.sql" \
  --dbname "$url" > /dev/null
psql "$url" -XAt -v ON_ERROR_STOP=1 -f "$here/counts.sql" > "$dir/counts-restored.txt"
# Rules, permissions and names must match exactly. A row count may sit anywhere
# between the counts taken before and after the dump.
if awk '
  { name = $0; n = "" }
  $1 == "rows" { n = $NF; name = $1 " " $2 }
  FILENAME == ARGV[1] { if (n != "") before[name] = n; next }
  FILENAME == ARGV[2] { want[name] = 1; after[name] = n; next }
  { got[name] = 1
    if (!(name in want)) { print "> only in the restored copy: " name; bad = 1; next }
    if (n != "") {
      lo = (name in before) ? before[name] + 0 : after[name] + 0; hi = after[name] + 0
      if (lo > hi) { t = lo; lo = hi; hi = t }
      if (n + 0 < lo || n + 0 > hi) { print "< row count differs: " name; bad = 1 }
    } }
  END { for (k in want) if (!(k in got)) { print "< missing from the restored copy: " k; bad = 1 } exit bad }
' "$dir/counts-before.txt" "$dir/counts.txt" "$dir/counts-restored.txt"; then
  echo "Restored: $(wc -l < "$dir/counts.txt") checks match the original."
else
  echo "Restored, but it differs from the original in the ways listed above." >&2; exit 1
fi
