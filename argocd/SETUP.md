# Argo CD setup

Install Argo CD on **any Kubernetes cluster** (k3s, EKS, GKE, AKS, kind, …)
and hand the cluster over to this repo's app of apps. How it's structured:
[README.md](README.md).

All commands use plain `kubectl` against your current context. On k3s, use
`sudo k3s kubectl` (or `export KUBECONFIG=/etc/rancher/k3s/k3s.yaml`).
On k3s, [`config/k3s/install.sh`](../config/k3s/README.md) automates steps 3–5 (k3s already ships Traefik, so step 1 is done).

## 0. Prerequisites

- A cluster, with `kubectl` access as cluster-admin.
- A **DNS name** for the Argo CD UI that you can point at the load balancer (step 1).
- This repo **pushed** to the branch Argo CD reads (`main`). Argo CD only
  reads GitHub, not your local copy.

## 1. Ingress controller + load balancer

Argo CD's UI is published through an Ingress. That needs an **ingress
controller** whose Service is a **`LoadBalancer`**, which gives the cluster a
public IP or hostname. Skip this step if your cluster already has one (k3s
ships Traefik; on EKS use the AWS Load Balancer Controller with the
`eks-argocd` overlay).

Otherwise install **Traefik**, which works on any cluster and is what the
`k3s-argocd` overlay (and the apps) expect:

```bash
helm repo add traefik https://traefik.github.io/charts && helm repo update
helm upgrade --install traefik traefik/traefik --version 43.0.0 \
  --namespace traefik --create-namespace \
  --set service.type=LoadBalancer \
  --set ingressClass.isDefaultClass=true

# wait for the load balancer address (an IP, or a hostname on AWS)
kubectl -n traefik get svc traefik -w
```

Point your Argo CD DNS name at that address: an `A` record for an IP, or a
`CNAME` for a hostname. Let's Encrypt (cert-manager) needs port 80 reachable
on it for the certificate.

- **No cloud load balancer** (bare metal, VMs): install
  [MetalLB](https://metallb.io) first, or use k3s, whose built-in servicelb
  binds 80/443 on the nodes.
- **Don't use ingress-nginx:** the project is retired (its GitHub repo is
  archived).
- **No ingress at all?** You can make `argocd-server` itself a `LoadBalancer`,
  but **do it in your overlay, not with `kubectl patch`**: Argo CD manages
  itself, and self-heal would revert a manual patch. It serves plain HTTP
  (TLS ends at the ingress in this setup), so terminate TLS on the load
  balancer or use it only for testing:
  ```yaml
  # in your overlay's kustomization.yaml
  patches:
    - target: { kind: Service, name: argocd-server }
      patch: |-
        - op: replace
          path: /spec/type
          value: LoadBalancer
  ```

## 2. Pick the Argo CD overlay for your cluster

| Overlay | Ingress | Use on |
| --- | --- | --- |
| `k8s/core/argocd/overlays/k3s-argocd` | Traefik + cert-manager (Let's Encrypt) | k3s, or any cluster with Traefik |
| `k8s/core/argocd/overlays/eks-argocd` | AWS ALB + ACM certificate | EKS (fill in its `CHANGE-ME` values first) |
| your own | anything | copy an overlay, change the Ingress and `url` |

**Set your hostname** in the overlay: `k3s-argocd` uses `argocd.kshlab.xyz`
in two places. Change the Ingress `host` / `tls.hosts` in `k3s-argocd.yaml`
and the `url` in its `kustomization.yaml`.

Set the same overlay in `argocd/app-of-apps/core/argocd.yaml` (`path:`), so
Argo CD manages itself with it. Commit and push.

## 3. Install Argo CD

```bash
OVERLAY=k8s/core/argocd/overlays/k3s-argocd        # from step 2

kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
kubectl apply --server-side --force-conflicts -k "$OVERLAY"   # server-side: CRDs are large
kubectl -n argocd rollout status deploy/argocd-server
```

## 4. (Rebuild only) Restore the Sealed Secrets key

Skip this on a new cluster. When rebuilding one whose sealed secrets are
already in Git, restore the key before the controller starts:

```bash
kubectl create namespace sealed-secrets --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f sealed-secrets-key.yaml
```

## 5. Apply the root

```bash
kubectl apply -f argocd/root.yaml
```

From here Argo CD deploys everything else from Git:
`root → app-of-apps/base → ApplicationSets core, tools, apps → the apps`.

## 6. Log in

```bash
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
```

Open the UI at your Argo CD hostname, log in as `admin`, and change the
password (**User Info → Update password**). Then delete the initial secret:
`kubectl -n argocd delete secret argocd-initial-admin-secret`.

No ingress yet? Use `kubectl -n argocd port-forward svc/argocd-server 8080:80`
and open http://localhost:8080.

## 7. App prerequisites

Argo CD creates each app's namespace, then retries the app until whatever
it needs exists. Check each app's README for its prerequisites. Typically:

- **Secrets that aren't in Git yet:**
  ```bash
  kubectl -n <app> create secret generic <name> --from-env-file=secrets.env \
    --dry-run=client -o yaml | kubectl apply -f -
  ```
  Or commit them as SealedSecrets (see [README.md](README.md) "Secrets").
- **Storage:** apps that use `hostPath` (today: OpenTodo, Beszel) need their
  data directory on the node. On a multi-node or managed cluster, switch
  those volumes to a PersistentVolumeClaim.
- **Ingress:** the current app manifests use Traefik (`ingressClassName:
  traefik`, plus a Traefik `Middleware`). On another controller, change
  those two parts.

## 8. Check

```bash
kubectl -n argocd get applicationsets,applications
```

Every Application should end up **Synced / Healthy**: the three layer
Applications `core`, `tools` and `apps`, and inside them each app plus its
`<app>-namespace`.

## 9. Back up the Sealed Secrets key

Do this once `sealed-secrets` is Healthy, and keep the file **off the
cluster** and out of Git:

```bash
kubectl -n sealed-secrets get secret -l sealedsecrets.bitnami.com/sealed-secrets-key -o yaml > sealed-secrets-key.yaml
```

## Adding an app

1. Add `k8s/apps/<name>/`: manifests + `kustomization.yaml`, with no
   Namespace and no plain secrets.
2. Add `argocd/app-of-apps/apps/<name>.yaml`: copy `opentodo.yaml` and
   change the name, path and onboarding `name`.
3. List it in `argocd/app-of-apps/apps/kustomization.yaml`, then commit and
   push.

Tools work the same way, under `tools/`.

## If something is stuck

| Symptom | Check |
| --- | --- |
| App `Unknown` / repo error | Pushed to `main`? `kubectl -n argocd logs deploy/argocd-repo-server` |
| App `Progressing` forever | A missing secret or data dir (step 7): `kubectl -n <app> get pods,events` |
| No TLS certificate | DNS points at the ingress? `kubectl -n <app> get certificate,challenge` |
| "CRD not found" on first sync | Usually fixes itself through retries once cert-manager is Healthy |
