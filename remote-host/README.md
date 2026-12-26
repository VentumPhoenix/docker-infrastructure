# Remote host

Connects another Docker host to the central infrastructure. The host only needs to be in NetBird. After that, everything is managed from the central host: Dockhand deploys stacks, Beszel monitors it, the central NPMplus serves its apps, Uptime Kuma and Homepage pick up their labels. **App stacks run on it unchanged**, with the same files as on the central host.

**Upstream:** [Finsys/hawser](https://github.com/Finsys/hawser) · [henrygd/beszel](https://github.com/henrygd/beszel) · [VentumPhoenix/npmplus-docker-sync](https://github.com/VentumPhoenix/npmplus-docker-sync) · [wollomatic/socket-proxy](https://github.com/wollomatic/socket-proxy)

| Service | Profile | Purpose |
|---|---|---|
| `socket-proxy` | always | read-only Docker API: locally for the sync and the Beszel agent, via NetBird for AutoKuma and Homepage of the central host |
| `firewall` | always | iptables rules: nothing from outside reaches the apps (only the gateway), apps have no internet and no access to this host |
| `hawser` | `hawser` | Dockhand agent (edge mode, no inbound port) |
| `beszel-agent` | `beszel` | Beszel agent, listens on the NetBird IP only |
| `npmplus-sync` | always | creates proxy hosts for the apps of this host in the central NPMplus, pointing to the gateway; also keeps `npm-proxy` in existence |
| `gateway` | always | the only way into the apps: listens on the NetBird IP on the ports of their `npm.proxy.port` labels, accepts only the central host and forwards each domain to its container |

## How it fits together

```
Central host (NetBird 100.64.0.1)                Remote host (NetBird 100.64.0.2)
┌──────────────────────────────────┐             ┌─────────────────────────────────────┐
│ NPMplus ── :<app port> ──────────┼── NetBird ─▶│ gateway ── npm-proxy ── app         │
│   ▲ admin API :81 on 100.64.0.1 ◀┼─────────────┼── npmplus-sync                      │
│ Dockhand ◀── WebSocket ──────────┼─────────────┼── hawser                            │
│ Beszel hub ── :45876 ────────────┼────────────▶│ beszel-agent                        │
│ AutoKuma, Homepage ── :2375 ─────┼────────────▶│ socket-proxy (read-only)            │
└──────────────────────────────────┘             └─────────────────────────────────────┘
```

- **Same networks as the central host:** this stack creates `npm-proxy` and `socket-proxy` on the remote host too, so app stacks deploy here unchanged.
- **The gateway is the only way into the apps.** It listens on this host's NetBird IP, on every port named in an `npm.proxy.port` label, and forwards each domain (Host header) to its container in `npm-proxy`. The sync points the proxy hosts in the central NPMplus to `NETBIRD_IP:<npm.proxy.port>`. Apps don't publish any ports.
- **Nothing to set up in NetBird:** the central host talks to the NetBird IP of this host like to any other peer. No network, route or resource is needed.
- **Zero trust:** the gateway only accepts the central host's NetBird IP, and the firewall blocks everything else into `npm-proxy`. Apps can't reach each other, the internet or this host, the same as on the central host.

## Setup

### On the central host (once)

1. **NPMplus admin API via NetBird:** in `npmplus/docker-compose.yml`, enable the commented port `"${NETBIRD_IP}:81:81"` and set `NETBIRD_IP` (the central host's NetBird IP) in its `.env`. The remote syncs talk to NPMplus there.
2. **Uptime Kuma:** add the remote socket proxy to `KUMA_REMOTE_DOCKER_HOSTS`, e.g. `;tcp://100.64.0.2:2375` (see `uptime-kuma/.env.example`).
3. **Homepage:** add the remote socket proxy to `HOMEPAGE_REMOTE_DOCKER_HOSTS`, e.g. `, vps1: {host: 100.64.0.2, port: 2375}` (see `homepage/.env.example`).

### In NetBird

Nothing, as long as the two hosts can reach each other (NetBird's default policy allows all peers). If you use your own policies instead, allow central → remote `2375/tcp` (socket proxy), `45876/tcp` (Beszel) and the app ports (the `npm.proxy.port` labels of the apps on this host), and remote → central `81/tcp` (NPMplus API) and `443/tcp` (Dockhand WebSocket via its domain).

### On the remote host

1. Make sure NetBird starts **before** Docker (the ports are bound to the NetBird IP), e.g. `systemctl edit docker` → `[Unit] After=netbird.service`.
2. Copy this folder, copy `.env.example` to `.env`, fill in the required block and the blocks of your profiles.
3. In Dockhand, add the host as a Hawser (edge) environment, and in Beszel, add a system with `NETBIRD_IP` and port `45876`.
4. Deploy **by hand**: `docker compose up -d`. From then on, Dockhand manages the host through Hawser.
5. Deploy app stacks via Dockhand as usual. Their proxy hosts appear in the central NPMplus in the group `REMOTE_HOST_NAME`.
6. Check: from the central host, `curl -H 'Host: <app domain>' http://<NETBIRD_IP>:<port>/` reaches the app; from any other peer it returns 403.

## Notes

- **Profiles:** `COMPOSE_PROFILES` in `.env` chooses the optional parts (`hawser`, `beszel`). `socket-proxy`, `firewall`, `npmplus-sync` and `gateway` always run: the sync and the gateway are what make the apps of this host reachable, and Compose only creates `npm-proxy` because the sync joins it.
- **Which apps the gateway serves:** apps in `npm-proxy` with the labels `npm.proxy.domains` (or `.domain`) and `npm.proxy.port`, optionally `npm.proxy.scheme`. Other `npm.proxy.*` labels are only read by the sync. Apps without a port label or outside `npm-proxy` are listed as `skipped` in the gateway log, and their proxy host answers 421. Starting, stopping or changing apps is picked up within 15 seconds.
- **Ports:** every label port is opened on the NetBird IP. Several apps can share a port (told apart by domain), but not with different schemes (http and https). A port that something else already uses on the NetBird IP (`SOCKET_PROXY_PORT`, `BESZEL_AGENT_PORT`, SSH, …) can't be an app port: nginx keeps its previous config and logs the error.
- **https apps** (`npm.proxy.scheme: https`): the gateway answers NPMplus with a self-signed certificate (NPMplus doesn't verify upstream certificates) and talks TLS to the app without verifying it either.
- **Client IP:** apps see the gateway, i.e. this host's address in `npm-proxy` (`<NPM_PROXY_NET_PREFIX>.1`), instead of NPMplus (`.2`). The real client is in `X-Forwarded-For`, passed on unchanged from NPMplus. Apps that trust only NPMplus' fixed IP (e.g. `real_ip_trusted_addresses` in `gitlab`, `reverseProxy` in `netbird`) need `.1` there on a remote host.
- **Subnet:** `npm-proxy` uses the same default subnet as on the central host, because only the gateway on this host talks to it. Change `NPM_PROXY_NET_PREFIX` only if it collides with another network on this host.
- **Internet at start:** the gateway and the firewall install their tools with `apk` on every start and retry until it works.
- **Other firewalls on this host:** like on the central host, the firewall reapplies its rules when a foreign rule sits above them, except rules matching `FIREWALL_TOLERATED_RULES` (default mailcow's `-j MAILCOW`). See "Other firewalls on the host" in the [npmplus README](../npmplus/README.md).
- **mailcow on this host:** the firewall protects it the same way as on the central host, see "mailcow on the same host" in the [npmplus README](../npmplus/README.md).
- **Shared NPMplus:** the sync only touches its own proxy hosts (`SYNC_INSTANCE_ID`), never deletes orphans and never adopts hand-made hosts.
- **Socket proxy via NetBird:** AutoKuma and Homepage of the central host read the labels of this host through it. It's read-only, but `containers/<name>/json` also returns environment variables, the same as on the central host.
- **Secrets as files:** Hawser token, Beszel key/token and the NPMplus password reach the containers via `/run/secrets`.
- **No `read_only` on `npmplus-sync`:** Compose v5 rejects environment-based secrets in read-only services (only `file:`-based secrets are accepted, which would need a manual file on the host and break the single-file deployment). The sync is a scratch binary that writes nothing, and the read-only socket proxy is the actual security boundary. `socket-proxy` keeps its `read_only` (no secrets there).
- **Updates:** by hand, like Dockhand itself.
