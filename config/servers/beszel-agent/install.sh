#!/usr/bin/env bash
# Installs the Beszel agent as a systemd service on any Linux server (amd64 or
# arm64; any cloud) and connects it OUT to the hub over WebSocket — the
# server needs outbound 443 only, no inbound ports.
#
#   sudo ./install.sh --hub https://monitor.kshlab.xyz --key '<KEY>' --token '<TOKEN>'
#
# KEY + TOKEN come from the hub: "Add System" (or Settings → Tokens for a
# universal token you can reuse on every server). Re-run to upgrade or to
# change the settings; --uninstall removes it.
set -euo pipefail

VERSION="${BESZEL_VERSION:-latest}" # e.g. v0.21.2
HUB_URL="" KEY="" TOKEN="" UNINSTALL=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --hub) HUB_URL=$2; shift 2 ;;
    --key) KEY=$2; shift 2 ;;
    --token) TOKEN=$2; shift 2 ;;
    --uninstall) UNINSTALL=1; shift ;;
    -h | --help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 1 ;;
  esac
done

[[ $EUID -eq 0 ]] || { echo "run as root: sudo $0 ..." >&2; exit 1; }

UNIT=/etc/systemd/system/beszel-agent.service
ENV_FILE=/etc/beszel-agent.env
BIN=/usr/local/bin/beszel-agent

if [[ $UNINSTALL -eq 1 ]]; then
  systemctl disable --now beszel-agent 2>/dev/null || true
  rm -f "$UNIT" "$ENV_FILE" "$BIN"
  systemctl daemon-reload
  userdel beszel 2>/dev/null || true
  echo "beszel-agent removed"
  exit 0
fi

[[ -n "$HUB_URL" && -n "$KEY" && -n "$TOKEN" ]] \
  || { echo "need --hub, --key and --token (see --help)" >&2; exit 1; }

case "$(uname -m)" in
  x86_64 | amd64) arch=amd64 ;;
  aarch64 | arm64) arch=arm64 ;;
  *) echo "unsupported architecture: $(uname -m)" >&2; exit 1 ;;
esac

if [[ "$VERSION" == latest ]]; then
  url="https://github.com/henrygd/beszel/releases/latest/download/beszel-agent_linux_${arch}.tar.gz"
else
  url="https://github.com/henrygd/beszel/releases/download/${VERSION}/beszel-agent_linux_${arch}.tar.gz"
fi

echo "== downloading $url"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
curl -fsSL "$url" | tar -xz -C "$tmp" beszel-agent
install -m 0755 "$tmp/beszel-agent" "$BIN"
"$BIN" -v 2>/dev/null || true

id beszel >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin beszel
# Container stats only work with a Docker/Podman socket; let the agent read it if present.
getent group docker >/dev/null && usermod -aG docker beszel

umask 077
cat > "$ENV_FILE" <<ENV
HUB_URL=$HUB_URL
KEY=$KEY
TOKEN=$TOKEN
# Outbound WebSocket is used; keep the SSH-mode listener local-only.
LISTEN=127.0.0.1:45876
ENV

cat > "$UNIT" <<'UNITFILE'
[Unit]
Description=Beszel agent (server monitoring)
Wants=network-online.target
After=network-online.target

[Service]
EnvironmentFile=/etc/beszel-agent.env
ExecStart=/usr/local/bin/beszel-agent
User=beszel
Restart=always
RestartSec=10
# Hardening: read-only system, no privilege escalation.
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=read-only
PrivateTmp=yes
StateDirectory=beszel-agent

[Install]
WantedBy=multi-user.target
UNITFILE

systemctl daemon-reload
systemctl enable --now beszel-agent
systemctl restart beszel-agent
sleep 3
systemctl --no-pager --lines=5 status beszel-agent | sed -n '1,12p'
echo
echo "Agent installed. It should show as 'up' in the hub within a minute."
