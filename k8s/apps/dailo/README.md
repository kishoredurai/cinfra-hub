# Dailo

[Dailo](https://github.com/kishoredurai/Dailo) at https://dailo.kshlab.xyz:
the app (`ghcr.io/kishoredurai/dailo`), Postgres 17, and two CronJobs. Argo CD
Application `dailo` (`argocd/clusters/k3s/apps/dailo.yaml`, manual sync).

| File | What |
| --- | --- |
| `external-secret.yaml` | Secret `dailo-secrets` from Bitwarden, plus `DATABASE_URL` built from the Postgres password |
| `postgres.yaml` | StatefulSet `dailo-postgres`, 5Gi `local-path` volume (kept if the StatefulSet is deleted) |
| `dailo.yaml` | the app: migrations in an init container, probes, Service `dailo:3000`, Ingress + TLS |
| `cronjobs.yaml` | `/api/cron/reminders` every 15 minutes, `/api/cron/backup` at 02:00 UTC |

**Backups:** the 02:00 CronJob triggers them; "This server's bucket" writes
to `gs://gemini-poc-468205-gemini-backup/dailo/` with the VM's own identity
(no keys). Each person opts in under Settings → Backups.

## One-time setup

**1. DNS:** in Porkbun, an `A` record `dailo` → `136.116.251.95` (before the
first sync, or Let's Encrypt fails and backs off).

**2. Secrets in Bitwarden.** On your machine, with the read-write
`cinfra-admin` token. The values are generated locally and go straight to
Bitwarden; nothing is printed:

```bash
export BWS_ACCESS_TOKEN=...   # cinfra-admin
P=2eae3f07-813e-455e-8d7a-b51600b3ba7f
put() { bws secret create "$1" "$2" "$P" >/dev/null && echo "created $1"; }

put dailo-postgres-password  "$(openssl rand -hex 24)"     # letters and digits only
put dailo-auth-secret        "$(openssl rand -base64 32)"
put dailo-encryption-secret  "$(openssl rand -hex 32)"
put dailo-cron-secret        "$(openssl rand -hex 24)"
put dailo-vapid-subject      "mailto:you@example.com"      # an address you own

# VAPID keys for push notifications (same format as web-push)
KEYS=$(npx --yes web-push generate-vapid-keys --json)
put dailo-vapid-public-key   "$(echo "$KEYS" | node -pe 'JSON.parse(require("fs").readFileSync(0)).publicKey')"
put dailo-vapid-private-key  "$(echo "$KEYS" | node -pe 'JSON.parse(require("fs").readFileSync(0)).privateKey')"
unset KEYS

# The admin: email, and a hash of the password. In a Dailo checkout (after
# npm ci), run `node scripts/admin-password.mjs --print`, then paste its hash:
put dailo-admin-email        "you@example.com"
read -rs HASH && put dailo-admin-password-hash "$HASH"; unset HASH
unset BWS_ACCESS_TOKEN
```

**3. Sync** in order: `dailo-namespace`, then `dailo`.

## Day to day

- **Update:** change both `image:` tags in `dailo.yaml` to a newer
  `sha-<commit>` (Dailo's CI publishes one per push to `main`), push, sync.
  Migrations run before the new pod starts.
- **Optional sign-in providers** (Google, GitHub, Telegram, a GCS backup
  bucket): create the secret in Bitwarden (e.g. `dailo-google-client-id`),
  add it to `external-secret.yaml` under its variable name
  (`GOOGLE_CLIENT_ID`), push and sync. See Dailo's README "Configuration".
- **Database shell:** `kubectl -n dailo exec -it dailo-postgres-0 -- psql -U dailo`
- **Never change `dailo-postgres-password`** in Bitwarden alone: Postgres only
  reads it when the volume is first created. Change it in Postgres first
  (`ALTER USER dailo PASSWORD '...'`), then in Bitwarden.
- **`dailo-encryption-secret`** encrypts saved backup credentials; changing it
  makes them unreadable.
