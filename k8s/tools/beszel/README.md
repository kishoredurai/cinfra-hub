# Beszel (server monitoring hub)

[Beszel](https://beszel.dev) hub on k3s at **https://monitor.kshlab.xyz**:
the dashboard and alerts for every server running a Beszel agent. Agents
connect **out** to the hub over WebSocket; install them with
[`../../../config/servers/beszel-agent/`](../../../config/servers/beszel-agent/README.md).

| File | What |
| --- | --- |
| `kustomization.yaml` | `beszel.yaml`. Deployed by Argo CD as app `beszel` (defined in [`argocd/clusters/k3s/tools/beszel.yaml`](../../../argocd/README.md)) |
| `beszel.yaml` | Namespace, Deployment (`henrygd/beszel:0.21.2`), Service, Ingress with TLS |
| `external-secret.yaml` | `beszel-secrets` from Bitwarden (ESO): `beszel-user-email`, `beszel-user-password` (first admin login) |

Needs the cluster from [`../../../config/k3s/`](../../../config/k3s/README.md)
(k3s + Argo CD, which deploys Traefik, cert-manager and the issuer).

## One-time prep (on the VM)

```bash
sudo mkdir -p /srv/beszel/data
```

The admin login comes from Bitwarden: ESO creates `beszel-secrets` from
`beszel-user-email` and `beszel-user-password` (project `cinfra-hub`), and
the hub creates that admin on its **first start**, so nobody can claim an
empty hub. After that, users live in the hub's own database. Change the
password in the hub, and update Bitwarden too if you want them to match.
Argo CD deploys the rest (app `beszel`).

DNS at Porkbun: `A monitor → <vm-ip>`, or a wildcard `A * → <vm-ip>`.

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
