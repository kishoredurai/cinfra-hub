# Beszel (server monitoring hub)

[Beszel](https://beszel.dev) hub on k3s at **https://monitor.kshlab.xyz**:
the dashboard and alerts for every server running a Beszel agent. Agents
connect **out** to the hub over WebSocket; install them with
[`../../../config/servers/beszel-agent/`](../../../config/servers/beszel-agent/README.md).

| File | What |
| --- | --- |
| `kustomization.yaml` | `beszel.yaml`. Deployed by Argo CD as app `beszel` (defined in [`argocd/app-of-apps/tools/beszel.yaml`](../../../argocd/README.md)) |
| `beszel.yaml` | Namespace, Deployment (`henrygd/beszel:0.21.2`), Service, Ingress with TLS |
| `secrets.env` | **Not in git** (`.gitignore`). First admin login: `USER_EMAIL`, `USER_PASSWORD` |

Needs the cluster from [`../../../config/k3s/`](../../../config/k3s/README.md)
(k3s + Argo CD, which deploys Traefik, cert-manager and the issuer).

## One-time prep (on the VM)

```bash
cd ~/cinfra-hub/k8s/tools/beszel
sudo mkdir -p /srv/beszel/data

# secrets.env: FIRST INSTALL ONLY. The admin is created from it on the
# hub's first start, so nobody can claim an empty hub.
sudo sh -c 'umask 077; {
  echo "USER_EMAIL=you@example.com"
  echo "USER_PASSWORD=$(openssl rand -base64 24 | tr -d "\n/+=" | cut -c1-24)"
} > secrets.env'

# the secret (not in Git, so Argo CD never sees or changes it)
sudo k3s kubectl create namespace beszel --dry-run=client -o yaml | sudo k3s kubectl apply -f -
sudo k3s kubectl -n beszel create secret generic beszel-secrets \
  --from-env-file=secrets.env --dry-run=client -o yaml | sudo k3s kubectl apply -f -

sudo cat secrets.env        # your login; change the password after first login
```

Argo CD deploys the rest (app `beszel`); it retries until the data dir and
secret exist.

DNS at Porkbun: `A monitor → <vm-ip>`, or a wildcard `A * → <vm-ip>`.

The secret only matters on the hub's first start; after that, users live
in the hub's database. To recover `secrets.env` from the cluster:

```bash
sudo sh -c 'umask 077; for k in USER_EMAIL USER_PASSWORD; do
  echo "$k=$(k3s kubectl -n beszel get secret beszel-secrets -o jsonpath="{.data.$k}" | base64 -d)"
done > secrets.env'
```

## Add a server

In the hub: **Add System**, copy the KEY and TOKEN (or create a permanent
universal token under **Settings → Tokens**), then on that server:

```bash
sudo ~/beszel-agent/install.sh --hub https://monitor.kshlab.xyz --key '<KEY>' --token '<TOKEN>'
```

## Notes

- Data (metrics history, users, settings, hub key): `/srv/beszel/data`.
  It's not in the GCS backup yet.
- To upgrade, change the image tag in `beszel.yaml`, then commit and push.
  Argo CD rolls it out.
- No per-pod stats: Beszel reads container stats through Docker or Podman,
  and k3s uses containerd, so you get host-level metrics.
