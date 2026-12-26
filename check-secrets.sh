#!/usr/bin/env bash
# Check the secrets look right before anything runs, and say which one to fix
# by the name it has in GitHub. Never prints a value: these logs are public.
set -uo pipefail
bad=0
say() { echo "::error::$1: $2 (README.md)"; bad=1; }
need() { [ -n "$2" ] || { say "$1" "not set"; return 1; }; case "$2" in *[[:space:]]*) say "$1" "has a space or line break in it: paste it again"; return 1 ;; esac; }

if need SUPABASE_DB_URL "${SUPABASE_DB_URL:-}"; then
  case "$SUPABASE_DB_URL" in
    *'[YOUR-PASSWORD]'*) say SUPABASE_DB_URL "still says [YOUR-PASSWORD]: put the database password there" ;;
    postgresql://*:*@*|postgres://*:*@*)
      rest="${SUPABASE_DB_URL#*://}"; userinfo="${rest%@*}"; hostport="${rest##*@}"
      case "${userinfo#*:}" in *[@/?#:]*) say SUPABASE_DB_URL "the password has a symbol (@ / ? # :) that must be percent-encoded: easiest is a new password of letters and numbers only" ;; esac
      case "$hostport" in
        db.*.supabase.co*) say SUPABASE_DB_URL "is the direct address, which GitHub cannot reach: use the Session pooler one" ;;
        *:6543*) say SUPABASE_DB_URL "is the Transaction pooler (port 6543): use the Session pooler (port 5432)" ;;
      esac ;;
    *) say SUPABASE_DB_URL "is not a connection string: it starts postgresql://" ;;
  esac
fi
if need BACKUP_AGE_RECIPIENT "${BACKUP_AGE_RECIPIENT:-}"; then
  case "$BACKUP_AGE_RECIPIENT" in
    AGE-SECRET-KEY-*) say BACKUP_AGE_RECIPIENT "is the PRIVATE key. Delete this secret, make a new key pair, and use the new public key (age1...)" ;;
    age1*) ;;
    *) say BACKUP_AGE_RECIPIENT "is not an age public key: it starts age1" ;;
  esac
fi
if need S3_ENDPOINT "${S3_ENDPOINT:-}"; then
  case "$S3_ENDPOINT" in https://*) ;; *) say S3_ENDPOINT "must start with https://" ;; esac
fi
need S3_REGION "${AWS_DEFAULT_REGION:-}"
need S3_BUCKET "${S3_BUCKET:-}"
need S3_ACCESS_KEY_ID "${AWS_ACCESS_KEY_ID:-}"
need S3_SECRET_ACCESS_KEY "${AWS_SECRET_ACCESS_KEY:-}"
# The database is still saved without these four; the run then ends red to say
# the uploaded files are missing. So a gap here is a warning, not a stop.
for v in SUPABASE_S3_ENDPOINT SUPABASE_S3_REGION SUPABASE_S3_ACCESS_KEY_ID SUPABASE_S3_SECRET_ACCESS_KEY; do
  [ -n "${!v:-}" ] || echo "::warning::$v: not set, so uploaded files will not be backed up (README.md)"
done
exit "$bad"
