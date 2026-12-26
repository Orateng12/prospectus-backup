# Prospectus database backup

One job, `.github/workflows/db-backup.yml`: every night at 02:30 SAST (and
every 6 hours through January) it dumps the Prospectus production database
(roles, schema, data) and copies the files uploaded to Supabase Storage,
checks the dump is real, encrypts it with `age` and uploads it to a private
bucket outside Supabase
(Backblaze B2 or Cloudflare R2). Then it restores that backup into an empty
database and checks it matches.

This repo is public only so that GitHub Actions runs for free. It holds no
app code, no data and no keys. The backups themselves live in the private bucket, encrypted.

This is the main copy. `Orateng12/prospectus-platform` makes a second copy an
hour later (03:30 SAST) as a private GitHub artifact, with the same steps and
the same age key, so one private key opens both and they never run at the same
time. See `docs/ops/backup.md` there.

## One-time setup

1. **Key pair (on your own computer).** Install age
   (https://github.com/FiloSottile/age), then run
   `age-keygen -o prospectus-backup-key.txt`. It prints the public key
   (`age1…`). Use this same public key in both repos. Keep the key file offline (password manager and a USB stick).
   Nobody else needs it, and without it no backup can be opened.
2. **Storage (pick one; both are free up to 10 GB and speak the same S3 API).**
   - **Backblaze B2** (no card needed): sign up, create a **private** bucket
     (for example `prospectus-db-backups`), set its lifecycle to keep files
     30 days, then Application Keys → add a key with **Read and Write**
     access to that bucket only. Note the bucket's S3 endpoint
     (`s3.<region>.backblazeb2.com`), the keyID and the applicationKey.
   - **Cloudflare R2** (checkout may ask for a card): Dashboard → R2 → switch
     it on, create the bucket, add a lifecycle rule that deletes objects after
     30 days, then Manage API tokens → **Object Read & Write** on that bucket
     only. Note your Account ID and the token's two keys.
3. **Secrets in this repo** (Settings → Secrets and variables → Actions):

   | Secret | Value |
   |---|---|
   | `SUPABASE_DB_URL` | Supabase → Connect → **Session pooler** string (port 5432), password filled in. The direct `db.<ref>.supabase.co` address doesn't work from GitHub. |
   | `BACKUP_AGE_RECIPIENT` | the `age1…` public key |
   | `S3_ENDPOINT` | B2: `https://s3.<region>.backblazeb2.com` · R2: `https://<account-id>.r2.cloudflarestorage.com` |
   | `S3_REGION` | B2: the `<region>` part, e.g. `eu-central-003` · R2: `auto` |
   | `S3_BUCKET` | the bucket name |
   | `S3_ACCESS_KEY_ID` | B2 keyID · R2 Access Key ID |
   | `S3_SECRET_ACCESS_KEY` | B2 applicationKey · R2 Secret Access Key |
   | `SUPABASE_S3_ENDPOINT` | Supabase → Storage → S3 settings: the endpoint (`https://<ref>.storage.supabase.co/storage/v1/s3`) |
   | `SUPABASE_S3_REGION` | the region shown on the same page |
   | `SUPABASE_S3_ACCESS_KEY_ID` | Storage → S3 settings → New access key |
   | `SUPABASE_S3_SECRET_ACCESS_KEY` | from the same key (shown once). These keys can read and change every Storage file, so they live only here. |

4. **Run it once:** Actions → Nightly database backup → Run workflow. A green
   run prints the size of the file it uploaded to `daily/` in the bucket, then
   `Restored: … checks match the original.`

A failed night shows as a failed run and GitHub emails you.

If a secret is missing or looks wrong, the run stops in its first step and
`check-secrets.sh` names the secret and says what to change. It never prints a
value.

## Restore

1. Download `daily/prospectus-db-<date>.tar.gz.age` and its `.sha256` from the
   bucket, then check it: `sha256sum -c prospectus-db-<date>.tar.gz.age.sha256`.
2. Decrypt and unpack:

   ```bash
   mkdir restore
   age -d -i prospectus-backup-key.txt prospectus-db-<date>.tar.gz.age | tar -xzf - -C restore
   ```

3. Create a **new** Supabase project, copy its **Session pooler** string
   (Connect), and from this folder run:

   ```bash
   ./restore.sh restore "$NEW_PROJECT_SESSION_POOLER_URL"
   ```

   It needs `psql`. It is all or nothing, refuses a project that already has
   tables (so it can never overwrite the live one), and ends by comparing the
   result with the original: tables, row counts, access rules and permissions.
4. Uploaded files are in `restore/storage/<bucket>/`. Copy each folder into the
   bucket of the same name with the new project's Storage S3 keys:
   `aws s3 sync restore/storage/<bucket> s3://<bucket> --endpoint-url <endpoint>`.
5. Set the sign-in and email settings again (Authentication in the new
   project; they are not in the backup), then point Vercel's Supabase
   variables at the new project and redeploy. Everyone signs in again.

Use `restore.sh`, not `psql` on the files by hand. A new Supabase project opens
new tables to logged-out visitors by default, and a plain restore leaves them
open; it also loses the rules on uploaded documents, the step that makes a
profile at sign-up, and the record of which migrations have run.

Last rehearsed 2026-12-26 on a copy of the schema (82 migrations) with made-up
accounts and one uploaded PDF: dump, encrypt, upload, download, decrypt and
restore all worked, 835 checks matched and the PDF came back identical. The live database's first test is the first green nightly run.
