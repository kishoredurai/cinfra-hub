# OpenTodo on k3s (gemini-vm)

OpenTodo on a single-node k3s cluster on `gemini-vm` (GCP,
`tofu/live/gcp/main`), served only at **https://todo.kshlab.xyz**,
with daily encrypted backups to GCS.

| File | What |
| --- | --- |
| `kustomization.yaml` | The manifests below. Deployed by Argo CD as app `opentodo` (defined in [`argocd/clusters/k3s/apps/opentodo.yaml`](../../../argocd/README.md)) |
| `opentodo.yaml` | Namespace, config, Deployment, Service, Ingress for `todo.kshlab.xyz` |
| `backup-cronjob.yaml` | Daily copy of backup archives to GCS |
| `external-secret.yaml` | `opentodo-secrets` from Bitwarden (ESO): `opentodo-setup-token`, `opentodo-backup-passphrase` |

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
   ```
   The secret comes from Bitwarden: ESO creates `opentodo-secrets` from
   `opentodo-setup-token` and `opentodo-backup-passphrase` (project
   `cinfra-hub`). Argo CD deploys the rest and retries until the data dir
   exists.
4. Open https://todo.kshlab.xyz. The certificate appears within minutes of
   DNS resolving: `sudo k3s kubectl -n opentodo get certificate` shows
   `READY True`. Create the owner account with the setup token, the
   `opentodo-setup-token` value in Bitwarden.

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

`opentodo-secrets` is created and refreshed hourly by External Secrets from
Bitwarden Secrets Manager (`external-secret.yaml`). Change values in
**Bitwarden**, not in the cluster; ESO overwrites manual edits.
`deletionPolicy: Retain` keeps the Secret if a value is removed from
Bitwarden.

**Never change `opentodo-backup-passphrase`**: existing backup archives
can't be decrypted without it.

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
