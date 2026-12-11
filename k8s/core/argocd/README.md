# Argo CD

[Argo CD](https://argo-cd.readthedocs.io) (GitOps), as a kustomize **base**
plus one **overlay** per cluster type.

```
argocd/
├── base/                              # same on every cluster
│   ├── kustomization.yaml             # official install manifest v3.6.4 + the patches below
│   ├── argocd-cm.yaml                 # general settings (admin user, ...)
│   ├── argocd-cmd-params-cm.yaml      # server.insecure: TLS ends at the ingress
│   ├── argocd-rbac-cm.yaml            # default role: readonly
│   ├── disable-dex-notifications.yaml # SSO + notifications scaled to 0
│   └── resources.yaml                 # requests/limits for a small cluster
├── overlays/
│   ├── k3s-argocd/                    # → ../../base + Traefik ingress + Let's Encrypt
│   │   ├── kustomization.yaml
│   │   └── k3s-argocd.yaml            # Ingress argocd.kshlab.xyz, HTTPS redirect
│   └── eks-argocd/                    # → ../../base + ALB ingress + ACM certificate
│       ├── kustomization.yaml
│       └── eks-argocd.yaml            # Ingress (alb), CHANGE-ME values
└── README.md
```

The base uses Argo CD's upstream install manifest, not a k3s `HelmChart`,
so the same base works on k3s, EKS or any other Kubernetes. Each overlay
adds only how the UI is exposed and its public `url`.

## Deploy

Always apply **server-side**: Argo CD's CRDs are too large for plain
`kubectl apply -k`, which fails on them.

**k3s** (`gemini-vm`). [`../../../config/k3s/install.sh`](../../../config/k3s/README.md) does this for you; after
that Argo CD manages itself (`argocd/clusters/k3s/core/argocd.yaml`). The base has no Namespace: create `argocd` first
(`kubectl create namespace argocd`); afterwards the argocd-namespace Application manages it. By hand, on the VM:
```bash
cd ~/cinfra-hub/k8s/core/argocd
sudo k3s kubectl apply --server-side --force-conflicts -k overlays/k3s-argocd
sudo k3s kubectl -n argocd rollout status deploy/argocd-server
sudo k3s kubectl -n argocd get pods,ingress
```
DNS at Porkbun: `A argocd → <vm-ip>`, or a wildcard `A * → <vm-ip>`.

**EKS**. Needs the AWS Load Balancer Controller (`enable_aws_load_balancer_controller`
in `tofu/live/aws`). Fill in the `CHANGE-ME` values in
`overlays/eks-argocd/` (host, ACM certificate ARN, allowed CIDRs, `url`).
Check that none are left, then apply with kubectl pointed at the cluster:
```bash
grep -rn CHANGE-ME overlays/eks-argocd/ && echo "fill these in first"
kubectl get ingressclass alb        # AWS Load Balancer Controller present?
kubectl apply --server-side --force-conflicts -k overlays/eks-argocd
kubectl -n argocd rollout status deploy/argocd-server
```
Then CNAME the host to the ALB address (`kubectl -n argocd get ingress argocd`).
**This overlay hasn't been applied to a real EKS cluster yet.**

## First login

```bash
kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' | base64 -d; echo      # "sudo k3s kubectl" on the VM
```

Log in as `admin`, change the password (**User Info → Update password**),
then delete `argocd-initial-admin-secret`.

## Changing settings

- **All clusters:** edit or add a file in `base/` and list it under
  `patches:` in `base/kustomization.yaml`.
- **One cluster type:** edit that overlay.
- **Upgrade:** change the version in the `install.yaml` URL in
  `base/kustomization.yaml`, then re-apply (server-side) as above.

## Apps from Git

[`../../../argocd/`](../../../argocd/README.md): the app of apps. It deploys core, tools
and apps (`k8s/core`, `k8s/tools/*`, `k8s/apps/*`) from this repo.
