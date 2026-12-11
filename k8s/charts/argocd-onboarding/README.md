# argocd-onboarding (Helm chart)

Onboards an app onto the cluster for Argo CD. Today it creates the app's
**namespace(s)**; it's the place to add more per-app setup later (resource
quotas, limit ranges, network policies, ...).

Every `<app>-namespace` Application in `argocd/clusters/<cluster>/<layer>/<app>.yaml`
deploys this chart **from this repo** (`k8s/charts/argocd-onboarding`), with
its own values:

```yaml
source:
  repoURL: https://github.com/kishoredurai/cinfra-hub.git
  targetRevision: main
  path: k8s/charts/argocd-onboarding
  helm:
    releaseName: opentodo-namespace
    valuesObject:
      namespaces:
        - name: opentodo
          layer: apps
```

## Values

| Key | Default | Meaning |
| --- | --- | --- |
| `namespaces[].name` | (required) | Namespace name (DNS-1123 label) |
| `namespaces[].layer` | none | `core`, `tools` or `apps`; set as label `cinfra-hub/layer` |
| `namespaces[].labels` | `{}` | Extra labels |
| `namespaces[].annotations` | `{}` | Extra annotations |
| `commonLabels` | `cinfra-hub/managed-by: argocd-onboarding` | Labels on every namespace |
| `protect` | `true` | Adds `argocd.argoproj.io/sync-options: Prune=false,Delete=false`, so Argo CD never deletes the namespace |

`values.schema.json` validates the values: names must be DNS-1123 labels,
`layer` must be one of the three, and unknown keys are rejected. The chart
fails if `namespaces` is empty.

Bump `version` in `Chart.yaml` when you change the chart.

```bash
helm lint k8s/charts/argocd-onboarding --set namespaces[0].name=test
helm template demo k8s/charts/argocd-onboarding -f my-values.yaml
```
