# RDP Gateway

Remote desktop gateway: RDP sessions run over HTTPS through the reverse proxy, so no RDP port is open to the internet. The login goes through Authentik (OIDC).

**Upstream:** [bolkedebruin/rdpgw](https://github.com/bolkedebruin/rdpgw) · [VentumPhoenix/rdpgw-wake-on-lan](https://github.com/VentumPhoenix/rdpgw-wake-on-lan)

## Files

| File | Runs on | Purpose |
|---|---|---|
| `docker-compose.yml` | gateway host | base |
| `docker-compose.wake-on-lan.yml` | gateway host, instead of the base | variant: base plus Wake-on-LAN on the start page (see [Wake-on-LAN](#wake-on-lan)) |
| `docker-compose.wol-service.yml` | a host in the same LAN as the PCs, in addition | wakes the PCs for the variant `wake-on-lan` |

## Setup

1. In Authentik, create an OAuth2/OIDC provider + application (e.g. slug `rdpgw`). Redirect URI: `https://<APP_DOMAIN>/callback`.
2. Copy `.env.example` to `.env` and fill in the required block:
   - `RDPGW_OIDC_ISSUER`: copy **OpenID Configuration Issuer** from the provider page in Authentik, character by character.
   - `RDPGW_HOSTS`: the RDP hosts the gateway may connect to (see below).
   - **four different** session keys.
3. Put `cert.pem` and `key.pem` into the volume `app-certs`, and `default.rdp` into `app-config`. The files must be readable by uid 1001, the user rdpgw runs as.
4. Deploy the stack via Dockhand.
5. Connect: open `https://<APP_DOMAIN>/connect?host=desktop-pc:3389` in the browser, log in at Authentik and open the downloaded `.rdp` file. The `host` value is one entry from `RDPGW_HOSTS`, copied exactly.

## Wake-on-LAN

With the variant `wake-on-lan`, the start page (`https://<APP_DOMAIN>`) shows whether each PC is on. If it's off or in standby, a click on **Connect** wakes it, waits until Remote Desktop answers and then downloads the `.rdp` file.

A magic packet is a broadcast and doesn't get through a VPN, so it has to come from a host in the same LAN as the PC. That's the job of the `wol-service`:

```
Browser ──► NPMplus ─┬─ /      ──► rdpgw
                     └─ /wol/  ──NetBird or LAN──► wol-service ──magic packet──► PC
```

1. Prepare the PC: switch on Wake-on-LAN in the BIOS and in the settings of the Windows network adapter, switch off Windows fast startup, use a LAN cable and give the PC a fixed IP. The [project's README](https://github.com/VentumPhoenix/rdpgw-wake-on-lan#pc-vorbereiten-und-testen) describes every step (in German).
2. On the host in the LAN of the PCs, deploy `docker-compose.wol-service.yml` as a stack of its own, e.g. `rdpgw-wol`. Its variables are in `.env.wol-service.example`: copy that file to `.env` there and fill in the required block (`APP_DOMAIN`, `RDPGW_WOL_IP`, `RDPGW_WOL_HOSTS`).
3. If NPMplus reaches that host via NetBird, allow TCP port `8081` from the NPMplus host to it (Access Control).
4. On the gateway host, set `RDPGW_WOL_IP` and deploy `docker-compose.wake-on-lan.yml` instead of `docker-compose.yml`.
5. Check: `https://<APP_DOMAIN>/wol/healthz` answers `ok`. After the login, each PC from `RDPGW_WOL_HOSTS` shows its status.
6. Test waking while you're at home. By hand, on the host of the `wol-service`: `docker exec rdpgw-wol-wol-service-1 /wol-service -wake desktop-pc:3389`.

- **PC list:** `RDPGW_WOL_HOSTS` is a YAML list in one line. `rdp_host` has to match the entry in `RDPGW_HOSTS` exactly. A PC that is only in `RDPGW_HOSTS` (e.g. a VM) stays usable, just without a status.
- **Waiting times:** `ready_delay` (default `5s`) is the time between Remote Desktop answering in the LAN and the download. If rdpgw reaches the PC via NetBird, use about `20s`, because the VPN client on the PC needs a moment. `boot_timeout` (default `120s`) is how long the page waits for the PC.
- **Who may wake:** everyone who can log in to rdpgw, or only some users with `allowed_users: [alice, bob]`. The `wol-service` has no login of its own: it asks rdpgw through `APP_DOMAIN` whether the browser is logged in. Without a login, only the script and the health check are reachable.
- **Unencrypted hop:** NPMplus talks HTTP to the `wol-service`, including the session cookie. Via NetBird that's encrypted by the tunnel. Don't use a public IP for `RDPGW_WOL_IP`.
- **If the `wol-service` is down,** the start page works as in the base, just without a status. If NetBird starts later than Docker, the service restarts until its IP exists.
- **Updates:** both images update automatically, but the start page (`app-index` in the variant) is a copy and stays as it is. It only has to be renewed when the [changelog](https://github.com/VentumPhoenix/rdpgw-wake-on-lan/blob/main/CHANGELOG.md) of the `wol-service` says so ("index.html neu laden"), or when the page looks wrong after an rdpgw update. Then copy the `index.html` of the [latest release](https://github.com/VentumPhoenix/rdpgw-wake-on-lan/releases/latest) into `app-index` and raise `config.version`. Until then, the base works as before.

## Notes

- **Allowed hosts:** with `unsigned`, the client passes the target host (`?host=…`), and rdpgw only accepts one from `RDPGW_HOSTS`. The comparison is exact, including spelling and port: `Desktop-PC:3389` doesn't match `desktop-pc:3389` or `desktop-pc`. Several hosts are separated by **spaces**, not commas: `RDPGW_HOSTS=desktop-pc:3389 10.0.0.20:3389`. With `desktop-pc:3389, 10.0.0.20:3389` the comma becomes part of the first host, it ends up in the `.rdp` file, and Windows rejects the computer name as invalid. rdpgw doesn't start with an empty list (`Not enough hosts to connect to specified`).
- **Hosts without DNS:** names like `desktop-pc` can be mapped via the commented `extra_hosts` block. These mappings are specific to your network, so they don't belong in the repo. Uncomment and adjust them locally.
- **Issuer copied verbatim:** rdpgw compares the issuer from Authentik with `RDPGW_OIDC_ISSUER` character by character and refuses to start if it differs (`issuer did not match`). Authentik writes it without a port, so a URL built from `AUTHENTIK_URL` (`https://auth.example.com:443`, like other stacks use) would not match. Same as in the gotify stack.
- **Authentik via its public domain:** `app` reaches Authentik through `egress-lan` and NPMplus (hairpin, CONVENTIONS § 10), for the OIDC discovery at start and the token exchange at login.
- **No volume on `/opt/rdpgw`:** the image keeps the program itself there. A volume would hold the version of the first start forever, and updates would have no effect. Sessions are in `/tmp` and only last two minutes, just long enough to download the `.rdp` file.
- **TLS inside:** RDPGW serves HTTPS itself on port 443 with its own certificate. NPMplus forwards to it with `scheme: https`.
- **Healthcheck:** the image has no health endpoint, so the healthcheck only checks that the `rdpgw` process runs.
