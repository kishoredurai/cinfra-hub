# Argo CD setup

Install Argo CD on **any Kubernetes cluster** (k3s, EKS, GKE, AKS, kind, …)
and hand the cluster over to this repo's app of apps. How it's structured:
[README.md](README.md).

All commands use plain `kubectl` against your current context. On k3s, use
`sudo k3s kubectl` (or `export KUBECONFIG=/etc/rancher/k3s/k3s.yaml`).
On k3s, [`config/k3s/install.sh`](../config/k3s/README.md) automates steps 3–5, including asking for the Bitwarden token (k3s already ships Traefik, so step 1 is done).

## 0. Prerequisites

- A cluster, with `kubectl` access as cluster-admin.
- A **DNS name** for the Argo CD UI that you can point at the load balancer (step 1).
- This repo **pushed** to the branch Argo CD reads (`main`). Argo CD only
  reads GitHub, not your local copy.
- **Bitwarden Secrets Manager:** project `cinfra-hub` with the app secrets,
  plus a **read-only machine account** and its **access token**. Its
  `organizationID` and `projectID` must be set in
  `k8s/core/external-secrets/clustersecretstore.yaml` (and pushed).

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
  itself, so a manual patch shows as drift and the next sync of the `argocd`
  app reverts it. It serves plain HTTP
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

Set the same overlay in `argocd/clusters/k3s/core/argocd.yaml` (`path:`), so
Argo CD manages itself with it. Commit and push.

## 3. Install Argo CD

```bash
OVERLAY=k8s/core/argocd/overlays/k3s-argocd        # from step 2

kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
kubectl apply --server-side --force-conflicts -k "$OVERLAY"   # server-side: CRDs are large
kubectl -n argocd rollout status deploy/argocd-server
```

## 4. Bitwarden access token

External Secrets needs one secret that can't come from Git: the read-only
machine-account token. Create it before the root, so ESO can fetch app
secrets as soon as it starts:

```bash
kubectl create namespace external-secrets --dry-run=client -o yaml | kubectl apply -f -
read -rs BWS_TOKEN                     # paste the token (not shown, not in history)
printf '%s' "$BWS_TOKEN" | kubectl -n external-secrets create secret generic bitwarden-access-token \
  --from-file=token=/dev/stdin --dry-run=client -o yaml | kubectl apply -f -
unset BWS_TOKEN
```

## 5. Apply the root

```bash
kubectl apply -f argocd/clusters/<cluster>/root.yaml     # k3s | eks
```

From here Argo CD deploys everything else from Git:
`root → argocd/clusters/<cluster> → ApplicationSets core, tools, apps → that cluster's apps`.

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

Argo CD creates each app's namespace, and ESO creates its Secret from
Bitwarden. What's left is anything the app needs **on the node** or from
the cluster:

- **Storage:** apps that use `hostPath` (today: OpenTodo, Beszel) need their
  data directory on the node, for example:
  ```bash
  sudo mkdir -p /srv/opentodo/data/backups && sudo chown -R 65532:65532 /srv/opentodo/data
  sudo mkdir -p /srv/beszel/data
  ```
  On a multi-node or managed cluster, switch those volumes to a
  PersistentVolumeClaim.
- **Ingress:** the current app manifests use Traefik (`ingressClassName:
  traefik`, plus a Traefik `Middleware`). On another controller, change
  those two parts.

## 8. Check

```bash
kubectl -n argocd get applicationsets,applications
```

The layer Applications `core`, `tools` and `apps` sync on their own and
create every app's Application. **Those apps are manual**, so sync them in
order: namespaces, then cert-manager and ESO, then the issuer and ESO
config, then argocd, then tools and apps. The commands are in
[README.md](README.md) "Sync policy". Once synced, each should be **Synced /
Healthy**. Then check the secrets:

```bash
kubectl get clustersecretstore bitwarden        # READY True = Bitwarden reachable, token OK
kubectl get externalsecret -A                   # STATUS SecretSynced
```

## Adding an app

1. Add `k8s/apps/<name>/`: manifests + `kustomization.yaml`, with no
   Namespace and no plain secrets. Secrets go in Bitwarden (`<name>-<what>`)
   plus an `external-secret.yaml` (copy OpenTodo's).
2. Add `argocd/clusters/k3s/apps/<name>.yaml`: copy `opentodo.yaml` and
   change the name, path and onboarding `name`.
3. List it in `argocd/clusters/k3s/apps/kustomization.yaml`, then commit and
   push.

Tools work the same way, under `tools/`.

## If something is stuck

| Symptom | Check |
| --- | --- |
| App `Unknown` / repo error | Pushed to `main`? `kubectl -n argocd logs deploy/argocd-repo-server` |
| App `Progressing` forever | A missing data dir (step 7) or Secret: `kubectl -n <app> get pods,events,externalsecret` |
| `ClusterSecretStore` not Ready | Token (step 4), or the org/project IDs: `kubectl describe clustersecretstore bitwarden`, `kubectl -n external-secrets logs deploy/bitwarden-sdk-server` |
| No TLS certificate | DNS points at the ingress? `kubectl -n <app> get certificate,challenge` |
| "CRD not found" on first sync | Sync order: sync cert-manager / external-secrets first and wait until Healthy |
| App stays **OutOfSync** after a push | Expected: inner apps are manual. Review the diff, then Sync |
