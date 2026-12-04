#!/usr/bin/env bash
# Bootstraps a single-node k3s cluster for GitOps: installs k3s, installs
# Argo CD, then applies the root (argocd/root.yaml). From then on Argo
# CD deploys everything else from Git (cert-manager, Sealed Secrets, the
# Let's Encrypt issuer, Argo CD itself, and every app in k8s/apps/).
#
# Run ON THE VM, from a copy of the repo, as root:
#
#   sudo ./install.sh
#   sudo SEALED_SECRETS_KEY=/path/sealed-secrets-key.yaml ./install.sh   # rebuild
#
# SEALED_SECRETS_KEY restores the Sealed Secrets private key BEFORE Argo CD
# starts the controller, so the sealed secrets already in Git decrypt on a
# rebuilt cluster. Safe to re-run.
set -euo pipefail

K3S_CHANNEL="${K3S_CHANNEL:-stable}"
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$HERE/../.." && pwd)"
ARGOCD_OVERLAY="$REPO_ROOT/k8s/core/argocd/overlays/k3s-argocd"
ROOT_APP="$REPO_ROOT/argocd/root.yaml"

[[ $EUID -eq 0 ]] || { echo "run as root: sudo $0" >&2; exit 1; }
[[ -f "$ROOT_APP" && -d "$ARGOCD_OVERLAY" ]] \
  || { echo "run from a full copy of the repo (missing $ROOT_APP or $ARGOCD_OVERLAY)" >&2; exit 1; }

log() { printf '\n== %s\n' "$*"; }
k() { k3s kubectl "$@"; }

wait_for() { # wait_for <description> <command...>
  local what=$1; shift
  for _ in $(seq 1 90); do "$@" >/dev/null 2>&1 && return 0; sleep 5; done
  echo "timed out waiting for $what" >&2; exit 1
}

# ---------------------------------------------------------------------------
log "1/4 k3s"
if command -v k3s >/dev/null; then
  echo "already installed: $(k3s --version | head -1)"
else
  # Traefik needs ports 80/443.
  if ss -ltnH '( sport = :80 or sport = :443 )' | grep -q .; then
    echo "something already listens on 80/443 — stop it first:" >&2
    ss -ltnp '( sport = :80 or sport = :443 )' >&2
    exit 1
  fi
  curl -sfL https://get.k3s.io | INSTALL_K3S_CHANNEL="$K3S_CHANNEL" sh -s - --write-kubeconfig-mode 600
fi
wait_for "node Ready" sh -c 'k3s kubectl get nodes --no-headers | grep -q " Ready"'
wait_for "Traefik CRDs" k get crd middlewares.traefik.io
k get nodes

# ---------------------------------------------------------------------------
log "2/4 Sealed Secrets key"
if [[ -n "${SEALED_SECRETS_KEY:-}" ]]; then
  # The key lives in the controller's namespace; Argo CD's
  # sealed-secrets-namespace Application adopts the namespace later.
  k create namespace sealed-secrets --dry-run=client -o yaml | k apply -f - >/dev/null
  k apply -f "$SEALED_SECRETS_KEY"
  echo "restored (the controller picks it up when Argo CD starts it)"
else
  echo "none given — a new key is generated (fine for a NEW cluster; on a rebuild,"
  echo "pass SEALED_SECRETS_KEY or the sealed secrets in Git won't decrypt)"
fi

# ---------------------------------------------------------------------------
log "3/4 Argo CD ($ARGOCD_OVERLAY)"
# The base has no Namespace (Argo CD's own argocd-namespace Application
# manages it later), so create it for the first apply.
k create namespace argocd --dry-run=client -o yaml | k apply -f - >/dev/null
# Server-side: Argo CD's CRDs are too large for client-side apply.
k apply --server-side --force-conflicts -k "$ARGOCD_OVERLAY" >/dev/null
for d in argocd-server argocd-repo-server argocd-redis argocd-applicationset-controller; do
  k -n argocd rollout status "deploy/$d" --timeout=300s
done
k -n argocd rollout status statefulset/argocd-application-controller --timeout=300s

# ---------------------------------------------------------------------------
log "4/4 root → app of apps ($ROOT_APP)"
k apply -f "$ROOT_APP"
echo "Argo CD now syncs the rest from Git (main). Watch:"
echo "  sudo k3s kubectl -n argocd get applicationsets,applications"

cat <<'OUT'

Next:
- Admin password: sudo k3s kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
- Apps that need data dirs under /srv/<app> — see each app's README.
- Back up the Sealed Secrets key once it exists (argocd/README.md).
OUT
