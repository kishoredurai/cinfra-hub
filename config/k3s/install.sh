#!/usr/bin/env bash
# Bootstraps a single-node k3s cluster for GitOps: installs k3s, installs
# Argo CD, then applies the root (argocd/clusters/k3s/root.yaml). From then on Argo
# CD deploys everything else from Git (cert-manager, External Secrets, the
# Let's Encrypt issuer, Argo CD itself, and every app).
#
# Run ON THE VM, from a copy of the repo, as root:
#
#   sudo ./install.sh                                   # asks for the Bitwarden token
#   sudo -E ./install.sh   (with BWS_ACCESS_TOKEN set)   # non-interactive
#
# It asks for the READ-ONLY Bitwarden Secrets Manager access token and stores
# it before Argo CD starts, so External Secrets can fetch every app secret.
# Safe to re-run: an existing token is kept unless BWS_ACCESS_TOKEN is set.
set -euo pipefail

K3S_CHANNEL="${K3S_CHANNEL:-stable}"
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$HERE/../.." && pwd)"
ARGOCD_OVERLAY="$REPO_ROOT/k8s/core/argocd/overlays/k3s-argocd"
ROOT_APP="$REPO_ROOT/argocd/clusters/k3s/root.yaml"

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
log "2/4 Bitwarden access token (External Secrets Operator)"
# The one secret Argo CD can't take from Git: the READ-ONLY Bitwarden Secrets
# Manager machine-account token. ESO uses it to fetch every app secret.
# Stored as external-secrets/bitwarden-access-token (key "token").
if k -n external-secrets get secret bitwarden-access-token >/dev/null 2>&1 && [[ -z "${BWS_ACCESS_TOKEN:-}" ]]; then
  echo "already present — keeping it (set BWS_ACCESS_TOKEN to replace it)"
else
  token="${BWS_ACCESS_TOKEN:-}"
  if [[ -z "$token" ]]; then
    [[ -t 0 ]] || { echo "no terminal to ask for the token: set BWS_ACCESS_TOKEN (sudo -E)" >&2; exit 1; }
    read -rsp "Bitwarden Secrets Manager access token (read-only machine account): " token; echo
  fi
  [[ -n "$token" ]] || { echo "empty token" >&2; exit 1; }
  k create namespace external-secrets --dry-run=client -o yaml | k apply -f - >/dev/null
  # Value via stdin, so it never appears in the process list.
  printf '%s' "$token" \
    | k -n external-secrets create secret generic bitwarden-access-token \
        --from-file=token=/dev/stdin --dry-run=client -o yaml \
    | k apply -f - >/dev/null
  unset token
  echo "stored in external-secrets/bitwarden-access-token"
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
- App secrets come from Bitwarden (project cinfra-hub) — add/rotate them there.
OUT
