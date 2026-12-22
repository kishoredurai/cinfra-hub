# k8s

Cluster bootstrap (`install.sh`: k3s + Argo CD + root) lives in [`../config/k3s/`](../config/k3s/README.md).

Manifests Argo CD deploys, in three layers that match [`../argocd/`](../argocd/README.md).

| Folder | Layer / AppProject | What | Deployed by |
| --- | --- | --- | --- |
| [`charts/argocd-onboarding/`](charts/argocd-onboarding/README.md) | (each app's project) | Helm chart that creates each app's namespace (labels + never-delete annotation) | every `<app>-namespace` Application |
| [`core/argocd/`](core/argocd/README.md) | core | Argo CD: base + overlays (`k3s-argocd`, `eks-argocd`) | bootstrap, then Argo CD itself |
| [`core/cluster-issuer/`](core/cluster-issuer/) | core | Let's Encrypt ClusterIssuer | Argo CD |
| [`tools/beszel/`](tools/beszel/README.md) | tools | Beszel monitoring hub at monitor.kshlab.xyz | Argo CD (ApplicationSet `tools`) |
| [`tools/authentik/`](tools/authentik/README.md) | tools | authentik SSO at auth.kshlab.xyz (Helm chart + Postgres) | Argo CD (ApplicationSet `tools`) |
| [`apps/opentodo/`](apps/opentodo/README.md) | apps | OpenTodo at todo.kshlab.xyz | Argo CD (ApplicationSet `apps`) |

- **core** (trusted): what the cluster needs to work. cert-manager and the
  External Secrets Operator are Helm charts listed directly in the "core"
  ApplicationSet (`../argocd/clusters/base/core.yaml`), so they have no folder
  here.
- **tools**: shared services, such as monitoring, Grafana, Vault,
  Karpenter (EKS) or an OpenTofu controller. These may create cluster-scoped
  resources, but not in `argocd` / `cert-manager`.
- **apps** (restricted): the real applications. Not in `kube-system`,
  `argocd` or `cert-manager`, and nothing cluster-scoped.

Each app is deployed by its own file in `../argocd/clusters/<cluster>/<layer>/<name>.yaml`
(AppProject + namespace Application + Application), in namespace `<name>`. **Namespaces
aren't created by the apps:** the app's file in `argocd/clusters/<cluster>/<layer>/`
has a `<name>-namespace` Application that deploys the argocd-onboarding chart
with `namespaces: [{name: <name>, layer: <layer>}]`. App and tool
manifests contain no `Namespace` objects.
