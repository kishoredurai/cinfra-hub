# Bootstrap: k3s + Argo CD

`install.sh` turns a fresh Linux VM into a GitOps-managed cluster. It's the
only manual Kubernetes step:

1. installs a single-node [k3s](https://k3s.io), which includes Traefik on
   80/443, CoreDNS, local-path storage and metrics-server;
2. asks for the **Bitwarden access token** (read-only machine account) and
   stores it, so External Secrets can fetch every app secret;
3. installs **Argo CD** from [`../../k8s/core/argocd/overlays/k3s-argocd`](../../k8s/core/argocd/README.md);
4. applies the **app of apps**, [`../../argocd/clusters/k3s/root.yaml`](../../argocd/README.md).

After that, Argo CD deploys everything else from Git (`main`).

## Run

```bash
# copy the repo (it needs k8s/ and argocd/), then on the VM:
scp -i ~/.ssh/personal -r config k8s argocd kishore@<vm-ip>:~/cinfra-hub/
ssh -i ~/.ssh/personal kishore@<vm-ip> 'cd ~/cinfra-hub/config/k3s && sudo ./install.sh'

# non-interactive (token from the environment):
read -rs BWS_ACCESS_TOKEN && export BWS_ACCESS_TOKEN && sudo -E ./install.sh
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
`HelmChart` in `kube-system`, as on `gemini-vm`), remove that HelmChart and
let Argo CD reinstall cert-manager:

```bash
sudo k3s kubectl -n kube-system delete helmchart cert-manager
```

This **uninstalls cert-manager**; k3s's Helm controller does that even if
you strip the finalizer first. What survives: cert-manager's CRDs (the
chart keeps them), the `letsencrypt` ClusterIssuer, every Certificate, and
the TLS Secrets. So sites keep serving HTTPS. Only issuing and renewing
pause until Argo CD reinstalls cert-manager in the next step (same chart,
v1.21.3), which takes a few minutes. Run `install.sh` right after.

Then run `install.sh`: it asks for the Bitwarden token, re-applies Argo CD
in place, and applies the root.

**Hand-made app Secrets** (`opentodo-secrets`, `beszel-secrets`) are taken
over by External Secrets. If an ExternalSecret shows a "not owned" or
conflict error, delete the old Secret, and ESO recreates it within seconds
from Bitwarden. Running pods keep their environment until they restart.
Only do this once `kubectl get externalsecret -A` shows the store is
reachable, and the Bitwarden values match. Above all, check
`opentodo-backup-passphrase`.

```bash
sudo k3s kubectl -n opentodo delete secret opentodo-secrets
sudo k3s kubectl -n beszel   delete secret beszel-secrets
```

For the generic steps on any cluster, see [`../../argocd/SETUP.md`](../../argocd/SETUP.md).
