# Core

What the cluster needs to work. Each component has its own file in
[`../../argocd/app-of-apps/core/`](../../argocd/README.md) (its AppProject, namespace and Application),
turned into an Application by the "core" ApplicationSet.

| Component | Source | Notes |
| --- | --- | --- |
| Argo CD | [`argocd/`](argocd/README.md) (kustomize base + overlays) | `core/argocd.yaml`. Bootstrap installs it, then it manages itself (prune off) |
| Let's Encrypt issuer | [`cluster-issuer/`](cluster-issuer/) | `core/cert-manager.yaml` (wave 1, after cert-manager); `letsencrypt`, HTTP-01 via Traefik |
| cert-manager | Helm `jetstack/cert-manager` v1.21.3 | `core/cert-manager.yaml` |
| Sealed Secrets | Helm `bitnami/sealed-secrets` 2.22.0 | `core/sealed-secrets.yaml`; controller `sealed-secrets/sealed-secrets-controller` |

Using the issuer from an app's Ingress:

```yaml
metadata:
  annotations:
    cert-manager.io/cluster-issuer: letsencrypt
spec:
  ingressClassName: traefik
  tls:
    - hosts: [app.kshlab.xyz]
      secretName: app-tls
```
