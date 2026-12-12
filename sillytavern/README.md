# SillyTavern

Chat frontend for LLMs, for cloud APIs and your own LLM servers (e.g. the [llama-swap](../llama-swap/) stack). Optionally, requests to cloud APIs go through a VPN (Gluetun), so the providers don't see your IP.

**Upstream:** [SillyTavern/SillyTavern](https://github.com/SillyTavern/SillyTavern) · [qdm12/gluetun](https://github.com/qdm12/gluetun)

| Service | Purpose |
|---|---|
| `app` | SillyTavern |
| `vpn` | *(variant vpn)* Gluetun: WireGuard tunnel + HTTP proxy on `vpn:8888` |

## Variants

| File | Adds |
|---|---|
| `docker-compose.yml` | base: requests go out directly |
| `docker-compose.vpn.yml` | outgoing requests through a WireGuard VPN (Gluetun), except the hosts in `VPN_BYPASS` |

## Setup

1. Copy `.env.example` to `.env` and fill in the required block, for the vpn variant also its block (WireGuard key from your VPN provider).
2. Make sure NPMplus runs with the `authentik` variant (see below).
3. Deploy the stack via Dockhand.
4. Variant vpn: add your own LLM servers to `VPN_BYPASS` (see below), otherwise their requests go into the tunnel too and fail there.

## Notes

- **Login via Authentik:** the UI holds your API keys, so it's protected with `npm.proxy.auth_request: "authentik"`. Without the `authentik` variant of NPMplus, the label is ignored.
- **Streaming:** `npm.proxy.advanced.config` disables buffering and raises timeouts, so long streamed answers don't get cut off.
- **LLM server without DNS:** use the commented `extra_hosts` block. The mapping is specific to your network, so adjust it locally.
- **Network:** `app` is in `egress-lan`, so it reaches cloud APIs as well as LLM servers in the LAN and NetBird.
- **Proxy via environment variables (variant vpn):** `SILLYTAVERN_REQUESTPROXY_*` sends every outgoing request through `http://vpn:8888`. They override `requestProxy` in `config.yaml`, so there's nothing to set there.
- **`VPN_BYPASS`** lists the hosts reached directly instead of through the tunnel, as a JSON array in single quotes, e.g. `'["localhost","127.0.0.1","llm-server","192.168.1.50"]'`. Entries are exact host names or IPs, as they appear in the API URL in SillyTavern; ranges like `10.0.0.0/8` don't work, `.example.com` covers all subdomains. Invalid JSON means nothing is bypassed.
- **Kill switch:** Gluetun's firewall only lets traffic through the tunnel. If the tunnel is down, cloud requests fail instead of going out with your IP. `app` only starts once the tunnel is up.
- Gluetun reads the WireGuard key from `/run/secrets/wireguard_private_key` and ships its own healthcheck.
- **Switching variants:** switching to the base file leaves a `requestProxy` you may have set in `config.yaml` by hand active. Remove it there, or requests go to `vpn:8888`, which no longer exists.
