# Argo CD: what gets deployed where

**Setting it up?** Follow [SETUP.md](SETUP.md). This page explains the structure.

```
argocd/
├── README.md  SETUP.md
└── clusters/
    ├── base/                      # shared by every cluster (not a cluster itself)
    │   ├── kustomization.yaml
    │   └── core.yaml  tools.yaml  apps.yaml # ApplicationSets → argocd/clusters/CLUSTER/<layer>
    ├── k3s/                       # gemini-vm (GCP)
    │   ├── root.yaml              # applied by hand → path argocd/clusters/k3s
    │   ├── kustomization.yaml     # resources: ../base  +  patches: CLUSTER → k3s
    │   ├── core/   kustomization.yaml  argocd.yaml  cert-manager.yaml  external-secrets.yaml
    │   ├── tools/  kustomization.yaml  beszel.yaml  monitoring.yaml  github-runner.yaml  authentik.yaml
    │   └── apps/   kustomization.yaml  opentodo.yaml  glance.yaml
    └── eks/                       # AWS EKS (tofu/live/aws)
        ├── root.yaml              # applied by hand → path argocd/clusters/eks
        ├── kustomization.yaml     # resources: ../base  +  patches: CLUSTER → eks
        ├── core/   kustomization.yaml  argocd.yaml (eks-argocd overlay)  cert-manager.yaml  external-secrets.yaml
        ├── tools/  kustomization.yaml  (empty)
        └── apps/   kustomization.yaml  (empty — EKS-only apps go here)
```

```
root (clusters/<cluster>/root.yaml)
 └─▶ clusters/<cluster>/kustomization.yaml  = argocd/clusters/base ApplicationSets, pointed at this cluster
      ├─▶ ApplicationSet core  (wave -1) ─▶ Application core  ─▶ clusters/<cluster>/core/kustomization.yaml
      ├─▶ ApplicationSet tools (wave  1) ─▶ Application tools ─▶ clusters/<cluster>/tools/kustomization.yaml
      └─▶ ApplicationSet apps  (wave  2) ─▶ Application apps  ─▶ clusters/<cluster>/apps/kustomization.yaml
   each app file ─▶ AppProject <name> + Application <name>-namespace + Application <name>
```

**Each cluster runs only its own app files.** The ApplicationSets are
shared (`clusters/base/`), and each cluster's `kustomization.yaml` includes
them (`resources: ../base`) and **patches** their paths to its own
folders. The manifests in `k8s/` are shared too. A cluster's app file picks
what it uses: for example, `k3s` deploys Argo CD with the `k3s-argocd`
overlay (Traefik + Let's Encrypt), and `eks` with `eks-argocd` (ALB + ACM).

**New cluster:** copy `clusters/eks/` to `clusters/<name>/`, change
`eks` → `<name>` in its `kustomization.yaml` patches and `root.yaml`, adjust its app
files, push, and apply its `root.yaml` on that cluster.

Source: `github.com/kishoredurai/cinfra-hub`, branch `main`. Argo CD only
sees what's pushed there.

## The kustomization decides what's deployed

Each ApplicationSet (Git **directories** generator) creates one Application
per layer: `core`, `tools` and `apps`. That Application points at the layer
folder, so Argo CD builds its **`kustomization.yaml`**. **Only files listed
there are deployed**, and the kustomization is the single list of a layer's
apps. Each app file holds, in sync-wave order (the waves apply across the
whole layer):

| Wave | Object | Example (`apps/opentodo.yaml`) |
| --- | --- | --- |
| -2 | **AppProject** `<name>`: only its own namespace and sources | `opentodo`: this repo, namespace `opentodo`, cluster-scoped: Namespace only |
| -1 | **Application** `<name>-namespace`: its namespace, from the **argocd-onboarding** Helm chart (`k8s/charts/argocd-onboarding`) | `opentodo-namespace` (values: `namespaces: [{name: opentodo, layer: apps}]`) |
| 0 (1, ...) | **Application(s)** `<name>`: the app itself | `opentodo` → `k8s/apps/opentodo` |

The waves order how the Application **objects** are created. Deploying is
manual (see below).

## Sync policy: what's automatic, what's manual

| Automatic sync (prune + self-heal) | Manual sync |
| --- | --- |
| `root`, plus the layer Applications `core`, `tools` and `apps` (from the ApplicationSets in `base/`) | Every Application **inside** a layer file: `argocd`, `cert-manager`, `cluster-issuer`, `external-secrets`, `external-secrets-config`, `beszel`, `opentodo`, and all `*-namespace` apps |

So a push **creates or updates the Application objects** automatically, but
**nothing is deployed** until you sync that Application (UI: **Sync**, or
`kubectl` below). Changes show as **OutOfSync** until then.

Sync in dependency order:

```bash
sync() { kubectl -n argocd patch application "$1" --type merge -p '{"operation":{"sync":{}}}'; }
# 1. namespaces
for a in argocd-namespace cert-manager-namespace external-secrets-namespace beszel-namespace github-runner-namespace authentik-namespace opentodo-namespace; do sync $a; done
# 2. core components (wait until each is Healthy: kubectl -n argocd get applications)
sync cert-manager; sync external-secrets
sync cluster-issuer; sync external-secrets-config      # after cert-manager / ESO are Healthy
sync argocd
# 3. tools, then apps
sync beszel; sync opentodo
sync github-runner-config; sync arc-controller; sync arc-runners; sync arc-runners-dailo   # in this order
sync authentik-config; sync authentik   # after authentik-postgres is Ready
```

Each `<app>-namespace` must be synced before its app, and the issuer and
ESO config after cert-manager and ESO. Apps that depend on something retry
on failure (`retry` in their file).

| File | AppProject may deploy | Cluster-scoped |
| --- | --- | --- |
| `core/argocd.yaml` | `argocd` (this repo) | all (CRDs, ClusterRoles) |
| `core/cert-manager.yaml` | `cert-manager`, `kube-system` (jetstack + this repo) | all (CRDs, webhooks, ClusterIssuer) |
| `core/external-secrets.yaml` | `external-secrets` (external-secrets charts + this repo) | all (CRDs, webhooks, ClusterSecretStore) |
| `tools/beszel.yaml` | `beszel` (this repo) | Namespace only |
| `tools/github-runner.yaml` | `arc-systems`, `arc-runners` (ARC OCI charts + this repo) | all (CRDs, ClusterRoles) |
| `tools/authentik.yaml` | `authentik` (authentik charts + this repo) | Namespace, ClusterRole(Binding) |
| `apps/opentodo.yaml` | `opentodo` (this repo) | Namespace only |

The layer Applications (`core`, `tools`, `apps`) use project `default`,
because all they create is Argo CD objects in `argocd`; the workloads run
under each app file's restricted project.

**Safety:**
- Namespaces are never deleted: the namespace Applications have
  `prune: false`, and the chart (`protect: true`) sets
  `Prune=false,Delete=false` on every Namespace.
- `argocd` manages itself with `prune: false`.
- `preserveResourcesOnDeletion` is set on every ApplicationSet. Removing a
  file from a kustomization deletes that app's Argo CD objects (AppProject,
  Applications), but the workloads stay running, because the Applications
  have no finalizers.

## Adding an app or tool

One commit:
1. `k8s/<apps|tools>/<name>/` with a `kustomization.yaml` (no Namespace, no
   plain secrets);
2. `argocd/clusters/<cluster>/<apps|tools>/<name>.yaml` (copy `apps/opentodo.yaml`,
   then replace the name, path and the onboarding values `name`/`layer`),
   and list it in that folder's `kustomization.yaml`.

The namespace comes from the argocd-onboarding chart, so there's no separate
namespace file to add.

Push. The layer's Application picks it up from the kustomization and
creates the project, the namespace and the app.

**Helm-chart tools** (Grafana, Vault, Karpenter, ...): same file layout,
but the app's `source` is the chart (copy `core/cert-manager.yaml`). Add the
chart repo to that file's AppProject `sourceRepos`, and allow
cluster-scoped kinds if the chart needs them. A k8s/ folder isn't needed.

## Secrets (External Secrets + Bitwarden)

No secret values are in Git. They live in **Bitwarden Secrets Manager**
(bitwarden.com, project `cinfra-hub`). **External Secrets Operator** copies
them into normal Kubernetes Secrets:

```
Bitwarden project cinfra-hub ──(read-only machine-account token)──▶ ESO ──▶ Secret <app>-secrets ──▶ app
```

| Piece | Where |
| --- | --- |
| ESO + Bitwarden SDK server (Helm) | `clusters/<cluster>/core/external-secrets.yaml` |
| SDK-server TLS + `ClusterSecretStore` "bitwarden" | `k8s/core/external-secrets/` (fill in `organizationID` / `projectID`) |
| The access token: **the only secret not in Bitwarden or Git** | Secret `external-secrets/bitwarden-access-token` (key `token`), created by `config/k3s/install.sh` |
| One `ExternalSecret` per app | e.g. `k8s/apps/opentodo/external-secret.yaml` |

Only `tools` and `apps` namespaces may use the store (selected by the
`cinfra-hub/layer` label from the onboarding chart).

**Adding a secret for an app:**
1. Create it in Bitwarden:
   `bws secret create <app>-<what> "<value>" <project-id> >/dev/null`
   (with an access token that can write).
2. Reference it from the app's `external-secret.yaml`:
   `- secretKey: MY_ENV_VAR` / `remoteRef: { key: <app>-<what> }`.
3. Commit and push. ESO refreshes every hour. To refresh right away:
   `kubectl -n <app> annotate externalsecret <name> force-sync=$(date +%s) --overwrite`.

**Rebuilding a cluster:** only the access token is needed, and you can make
a new one in Bitwarden at any time. Every app secret comes back from
Bitwarden automatically.

## Day to day

```bash
sudo k3s kubectl -n argocd get applicationsets,applications
# UI: https://argocd.kshlab.xyz (admin)
```

**Private repo later:** add a read-only deploy key as an Argo CD repository
secret, and switch every `repoURL` to SSH.
