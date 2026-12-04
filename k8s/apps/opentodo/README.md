# OpenTodo on k3s (gemini-vm)

OpenTodo on a single-node k3s cluster on `gemini-vm` (GCP,
`tofu/live/gcp/main`), served only at **https://todo.kshlab.xyz**,
with daily encrypted backups to GCS.

| File | What |
| --- | --- |
| `kustomization.yaml` | The manifests below. Deployed by Argo CD as app `opentodo` (defined in [`argocd/app-of-apps/apps/opentodo.yaml`](../../../argocd/README.md)) |
| `opentodo.yaml` | Namespace, config, Deployment, Service, Ingress for `todo.kshlab.xyz` |
| `backup-cronjob.yaml` | Daily copy of backup archives to GCS |
| `secrets.env` | **Not in git** (`.gitignore`). Setup token + backup passphrase; turned into the `opentodo-secrets` secret by hand (step 3) |

Needs the cluster from [`../../../config/k3s/`](../../../config/k3s/README.md)
(k3s + Argo CD), which deploys core: Traefik, cert-manager and the
`letsencrypt` ClusterIssuer.

## Setup from scratch

1. **VM + backup bucket** (OpenTofu, from the repo root):
   ```bash
   cd tofu/live/gcp/main
   tofu init
   tofu apply -var-file=../tfvars/gemini.tfvars   # create_backup_bucket = true
   tofu output external_ip
   ```
   The firewall must allow 80/443 from anywhere (Let's Encrypt + users).
   It does in `gemini.tfvars`.
2. **DNS** at Porkbun, by hand: `A  todo  <external_ip>`, and remove any
   `todo` / `*` record pointing at `pixie.porkbun.com`.
3. **Cluster** (k3s + Argo CD): [`../../../config/k3s/`](../../../config/k3s/README.md).
   Then the one-time prep, **on the VM**:
   ```bash
   cd ~/cinfra-hub/k8s/apps/opentodo

   # data directory (owned by the image's nonroot user, 65532)
   sudo mkdir -p /srv/opentodo/data/backups
   sudo chown -R 65532:65532 /srv/opentodo/data

   # secrets.env: FIRST INSTALL ONLY. Never regenerate it later: a new
   # passphrase makes existing backups unreadable (see "Secrets" below).
   sudo sh -c 'umask 077; {
     echo "OPENTODO_SETUP_TOKEN=$(openssl rand -hex 16)"
     echo "OPENTODO_BACKUP_PASSPHRASE=$(openssl rand -base64 30 | tr -d "\n")"
   } > secrets.env'

   # the secret (not in Git, so Argo CD never sees or changes it)
   sudo k3s kubectl create namespace opentodo --dry-run=client -o yaml | sudo k3s kubectl apply -f -
   sudo k3s kubectl -n opentodo create secret generic opentodo-secrets \
     --from-env-file=secrets.env --dry-run=client -o yaml | sudo k3s kubectl apply -f -
   ```
   Argo CD deploys the rest (app `opentodo`); it retries until the data
   dir and secret exist. **Save the passphrase** (see below).
4. Open https://todo.kshlab.xyz. The certificate appears within minutes of
   DNS resolving: `sudo k3s kubectl -n opentodo get certificate` shows
   `READY True`. Create the owner account with the setup token:
   `sudo grep SETUP_TOKEN ~/cinfra-hub/k8s/apps/opentodo/secrets.env`.

To change the hostname, edit `OPENTODO_BASE_URL` in `opentodo.yaml` and
the Ingress `host`/`tls` entries in the same file, then re-apply.
To change the bucket, edit `BUCKET` in `backup-cronjob.yaml`.

## Update / re-apply

```bash
# Argo CD syncs this folder from Git (main): edit, commit, push. That's it.
# Emergency without Argo CD: sudo k3s kubectl apply -k ~/cinfra-hub/k8s/apps/opentodo
ssh kishore@<vm> 'sudo k3s kubectl -n opentodo rollout restart deploy/opentodo'   # pull a newer :stable image
```

### Secrets

The secret `opentodo-secrets` lives only in the cluster (and in
`secrets.env` on the VM). It's not in Git, and Argo CD doesn't manage it;
the namespace has `Prune=false,Delete=false`, so Argo CD can't delete it
either. To rotate the setup token, edit `secrets.env` and re-run the
`create secret ... | apply` command from step 3. **Never change the backup
passphrase**, or existing archives become unreadable. To recover
`secrets.env` from the cluster:

```bash
cd ~/cinfra-hub/k8s/apps/opentodo
sudo sh -c 'umask 077; for k in OPENTODO_SETUP_TOKEN OPENTODO_BACKUP_PASSPHRASE; do
  echo "$k=$(k3s kubectl -n opentodo get secret opentodo-secrets -o jsonpath="{.data.$k}" | base64 -d)"
done > secrets.env'
```

## Notes

- Any hostname other than `todo.kshlab.xyz`, including the bare IP, gets
  Traefik's 404.
- Data: `/srv/opentodo/data` on the VM's boot disk, a hostPath. The disk
  survives VM deletion (`boot_disk_auto_delete = false`).
- Kubernetes service env vars are disabled (`enableServiceLinks: false`).
  Otherwise the Service named `opentodo` injects `OPENTODO_PORT=tcp://...`,
  which OpenTodo reads as its own setting and crashes on.

## Backups

1. OpenTodo's built-in backups write a consistent, **encrypted** archive to
   `/data/backups` daily at 02:00 UTC, keeping 7 locally.
2. CronJob `opentodo-backup-to-gcs` copies new archives to
   `gs://gemini-poc-468205-gemini-backup/opentodo/` at 02:30 UTC. It runs
   as the VM's service account through the metadata server, with no keys.
3. The bucket (`modules/gcp/storage-bucket`) deletes objects after 30 days.
   The VM may add and read objects but **not delete** them.

**Save the passphrase somewhere safe. Without it the archives can't be
restored:**

```bash
sudo k3s kubectl -n opentodo get secret opentodo-secrets \
  -o jsonpath='{.data.OPENTODO_BACKUP_PASSPHRASE}' | base64 -d; echo
```

Restore outline (server stopped). **Not tested yet; do a trial restore
once the first archive exists:**

```bash
K="sudo k3s kubectl"
gcloud storage cp gs://gemini-poc-468205-gemini-backup/opentodo/<archive> /tmp/
$K -n opentodo scale deploy/opentodo --replicas=0
# run the restore with the image's own binary against the data dir
sudo k3s ctr run --rm --mount type=bind,src=/srv/opentodo/data,dst=/data,options=rbind:rw \
  --mount type=bind,src=/tmp,dst=/restore,options=rbind:ro \
  ghcr.io/opentodoapp/opentodo:stable restore /opentodo restore --data-dir /data \
  --passphrase-file /restore/passphrase /restore/<archive>
$K -n opentodo scale deploy/opentodo --replicas=1
```
