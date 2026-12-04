# Beszel agent (server monitoring)

Installs the [Beszel](https://beszel.dev) agent on **any** Linux server
(amd64/arm64, any cloud, k3s or not) as a systemd service. It reports CPU,
memory, disk, network, load and temperatures to the hub at
https://monitor.kshlab.xyz (`k8s/tools/beszel/`).

The agent connects **out** to the hub over WebSocket, so the server needs
outbound HTTPS (443) only. No inbound ports or firewall changes are needed.

## Add a server

1. In the hub: **Add System**. Give it a name, choose the **WebSocket /
   token** connection, and copy the **KEY** (hub public key) and **TOKEN**.
   For many servers, create a universal token under **Settings → Tokens**
   and reuse it.
2. On the server:
   ```bash
   scp -r config/servers/beszel-agent <user>@<server>:~/
   ssh <user>@<server> "sudo ~/beszel-agent/install.sh \
     --hub https://monitor.kshlab.xyz --key '<KEY>' --token '<TOKEN>'"
   ```
3. It shows as **up** in the hub within a minute. Set alerts per system, or
   for all systems, in the hub (CPU / memory / disk thresholds, server down)
   and add a notification channel (email, ntfy, Telegram, ...) under
   **Settings → Notifications**.

Upgrade: re-run the same command (`BESZEL_VERSION=v0.21.2` pins a version).
Remove: `sudo ./install.sh --uninstall`.

## Notes

- Settings live in `/etc/beszel-agent.env` (root-only); the binary is
  `/usr/local/bin/beszel-agent`, run as the unprivileged `beszel` user.
- Per-container stats need a Docker/Podman socket. On k3s servers
  (containerd) you get host-level metrics only; pod-level metrics would
  need a separate Kubernetes stack.
