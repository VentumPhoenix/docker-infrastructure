# NetBird

Self-hosted WireGuard mesh VPN. Peers connect directly to each other, the server only coordinates. Uses the combined server image (management, signal, relay and STUN in one container) plus the dashboard.

**Upstream:** [netbirdio/netbird](https://github.com/netbirdio/netbird) · [netbirdio/dashboard](https://github.com/netbirdio/dashboard)

| Service | Purpose |
|---|---|
| `app` | dashboard (web UI) |
| `server` | combined server: management API, signal, relay, STUN, embedded IdP |

## Setup

1. Copy `.env.example` to `.env` and fill in the required block.
2. Open UDP port 3478 in the host firewall.
3. Deploy the stack via Dockhand.
4. Open `https://<APP_DOMAIN>` and create the first user.
5. Optional: add Authentik as an identity provider in the dashboard (Settings → Identity Providers). This needs no change to the compose file.

## Notes

- **Everything in one file:** `config.yaml` is defined inline (`configs:`), and the dashboard settings that used to be in `dashboard.env` are plain environment variables. The stack needs no files on the host, so Dockhand can deploy it as is.
- **Routing:** one domain for everything. NPMplus sends `/` to the dashboard and the API, gRPC and websocket paths to the server (`npm.proxy.advanced.config` on `app`). The server has the unique network alias `netbird-server`, which NPMplus resolves at request time. This way NPMplus also starts while NetBird is down.
- **HTTP/2** must be active on the proxy host, because gRPC needs it.
- **STUN (exception):** UDP 3478 is published directly, because UDP can't go through the reverse proxy.
- **Secrets:** `NETBIRD_AUTH_SECRET` and `NETBIRD_STORE_ENCRYPTION_KEY` end up in the inline `config.yaml` (a file in the container), not in environment variables.
- **Real client IP:** `reverseProxy` trusts `X-Forwarded-For` only from NPMplus (`<NPM_PROXY_NET_PREFIX>.2/32`), for the HTTP API (`trustedHTTPProxies`) and gRPC (`trustedPeers`). Left empty, `trustedPeers` would trust the header from every client, and NetBird warns about it at start. Entries must be CIDRs; NetBird drops a bare IP without a message.
- **Healthcheck:** the server's `/health` dials its own relay via the public domain (`rels://<APP_DOMAIN>:443`), from `egress` through NPMplus (hairpin, CONVENTIONS § 10). If that path is blocked, the container is `unhealthy` and logs `failed to dial WebSocket listener`, even though clients connect fine.
- **`/health` always answers 503:** the combined server serves the relay through the management port and never registers a relay listener, so `/health` reports `"listeners": null` and `unhealthy` on every setup (upstream PR [#8367](https://github.com/netbirdio/netbird/pull/8367), open). The healthcheck therefore only checks `"certificate_valid":true`, which the endpoint reports when the dial above worked. It keeps working once the fix is released.

### Migrating from an existing setup

- Copy `server.authSecret` and `server.store.encryptionKey` from your old `config.yaml` into `.env` **unchanged**, without quotes. A new encryption key can't read the existing database, and a stray `"` makes NetBird fail with `yaml: … found unexpected end of stream`.
- Compare the rest of your old `config.yaml` with the inline one. Add any settings you changed yourself (e.g. a Postgres store or `owner`) to `configs.server-config`.
- **Copy the data volume:** this stack keeps the data in `server-data`, so Compose creates a new, empty volume instead of using the old one (in NetBird's own compose file `netbird_data`). Stop the old stack (without `-v`), then copy before the first deploy, with the volume names from `docker volume ls`:
  ```bash
  docker run --rm -v <old project>_netbird_data:/from:ro -v <stack>_server-data:/to alpine:3.24 cp -a /from/. /to/
  ```
  Compose then warns that the volume was not created by Compose; that's harmless.
- Delete the manually created proxy host in NPMplus before the first deploy, otherwise the domain collides.
- Migrate over SSH via the public IP, not through the NetBird tunnel: NetBird is down during the switch.
