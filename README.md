# cinfra-hub

Infrastructure for a small multi-cloud lab: cloud resources with
**OpenTofu**, a **k3s** cluster, and apps deployed by **Argo CD** from this
repo (GitOps).

```
cinfra-hub/
├── tofu/                  # OpenTofu: cloud resources (AWS, GCP, OCI; Azure placeholder)
│   ├── live/<cloud>/      #   root modules: main/ + tfvars/ + backend/ + scripts/
│   └── modules/<cloud>/   #   reusable modules
├── k8s/
│   ├── charts/            # in-repo Helm charts (argocd-onboarding: per-app namespaces)
│   ├── core/              # what the cluster needs (Argo CD itself, Let's Encrypt issuer)
│   ├── tools/             # shared tools, one folder each (Beszel; later Grafana, Vault, ...)
│   └── apps/              # the real applications, one folder each (OpenTodo)
├── config/              # host-level setup
│   ├── k3s/               # install.sh: k3s + Argo CD + root (the only manual cluster step)
│   └── servers/           # per-server installs (Beszel agent)
├── argocd/                # GitOps: clusters/base (shared ApplicationSets) + clusters/<k3s|eks>/ (root + patches + app files)
```

## Order on a new setup

Step by step for the cluster: [argocd/SETUP.md](argocd/SETUP.md).

1. **Cloud resources**: [`tofu/`](tofu/README.md). For example, the GCP VM:
   `cd tofu/live/gcp/main && tofu apply -var-file=../tfvars/gemini.tfvars`.
2. **DNS** at Porkbun: point `*.kshlab.xyz` (or each host) at the VM's IP.
3. **Cluster + GitOps**: [`config/k3s/`](config/k3s/README.md).
   `sudo ./install.sh` on the VM installs k3s and Argo CD, then hands over to
   [`argocd/clusters/k3s/root.yaml`](argocd/README.md).
4. Argo CD deploys the rest from `main`, in three layers: **core**
   (cert-manager, External Secrets, the Let's Encrypt issuer, Argo CD itself),
   then **tools** (every folder in `k8s/tools/`), then **apps** (every
   folder in `k8s/apps/`).
5. **Per app**: one-time host prep (data dirs) and its secret; see each
   app's README.

## Conventions

- **This repo is public.** Never commit secrets. They live in **Bitwarden
  Secrets Manager** (project `cinfra-hub`), and External Secrets Operator
  copies them into the cluster. Git holds only *which* secret to fetch.
  `.gitignore` also blocks `secrets.env`, state files and keys.
- **Changes go through Git:** edit, commit, push to `main`, and Argo CD
  syncs. `kubectl apply` by hand is only for bootstrap and emergencies.
- **New app or tool:** in one commit, add
  - `k8s/<apps|tools>/<name>/` with a `kustomization.yaml` (no Namespace, no plain secrets);
  - `argocd/clusters/<cluster>/<apps|tools>/<name>.yaml` (copy an existing one: AppProject + namespace Application using the argocd-onboarding chart + Application), listed in that folder's `kustomization.yaml`.

  Then push. That layer's ApplicationSet picks up the new file.
