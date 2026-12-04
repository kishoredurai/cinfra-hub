# Bootstrap: k3s + Argo CD

`install.sh` turns a fresh Linux VM into a GitOps-managed cluster. It's the
only manual Kubernetes step:

1. installs a single-node [k3s](https://k3s.io), which includes Traefik on
   80/443, CoreDNS, local-path storage and metrics-server;
2. optionally restores the **Sealed Secrets key** (on a rebuild);
3. installs **Argo CD** from [`../../k8s/core/argocd/overlays/k3s-argocd`](../../k8s/core/argocd/README.md);
4. applies the **app of apps**, [`../../argocd/root.yaml`](../../argocd/README.md).

After that, Argo CD deploys everything else from Git (`main`).

## Run

```bash
# copy the repo (it needs k8s/ and argocd/), then on the VM:
scp -i ~/.ssh/personal -r config k8s argocd kishore@<vm-ip>:~/cinfra-hub/
ssh -i ~/.ssh/personal kishore@<vm-ip> 'cd ~/cinfra-hub/config/k3s && sudo ./install.sh'

# rebuilding a cluster whose sealed secrets are already in Git:
sudo SEALED_SECRETS_KEY=/path/sealed-secrets-key.yaml ./install.sh
```

- **Firewall:** 80/443 must be open for Let's Encrypt and users. The k3s API
  (6443) stays closed, so use `sudo k3s kubectl` on the VM.
- **kubectl without sudo:** copy `/etc/rancher/k3s/k3s.yaml` to
  `~/.kube/config` with mode 600.
- **Release channel:** `K3S_CHANNEL=v1.37 sudo -E ./install.sh` pins it.
- Safe to re-run: an existing k3s is kept, and Argo CD and the root app are
  re-applied.

## Taking over an existing k3s install

If cert-manager was installed earlier by k3s's own Helm controller (a
`HelmChart` in `kube-system`, as on `gemini-vm`), hand it to Argo CD
**without uninstalling it**. Removing the finalizer stops k3s from running
a `helm uninstall`:

```bash
sudo k3s kubectl -n kube-system patch helmchart cert-manager --type merge -p '{"metadata":{"finalizers":null}}'
sudo k3s kubectl -n kube-system delete helmchart cert-manager
```

Then run `install.sh`, which re-applies Argo CD in place and applies the
root. Existing app secrets are kept.

For the generic steps on any cluster, see [`../../argocd/SETUP.md`](../../argocd/SETUP.md).
