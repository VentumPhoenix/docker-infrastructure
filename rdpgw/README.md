# RDP Gateway

Remote desktop gateway: RDP sessions run over HTTPS through the reverse proxy, so no RDP port is open to the internet. The login goes through Authentik (OIDC).

**Upstream:** [bolkedebruin/rdpgw](https://github.com/bolkedebruin/rdpgw)

## Setup

1. In Authentik, create an OAuth2/OIDC provider + application (e.g. slug `rdpgw`). Redirect URI: `https://<APP_DOMAIN>/callback`.
2. Copy `.env.example` to `.env` and fill in the required block:
   - `RDPGW_OIDC_ISSUER`: copy **OpenID Configuration Issuer** from the provider page in Authentik, character by character.
   - `RDPGW_HOSTS`: the RDP hosts the gateway may connect to (see below).
   - **four different** session keys.
3. Put `cert.pem` and `key.pem` into the volume `app-certs`, and `default.rdp` into `app-config`. The files must be readable by uid 1001, the user rdpgw runs as.
4. Deploy the stack via Dockhand.
5. Connect: open `https://<APP_DOMAIN>/connect?host=desktop-pc:3389` in the browser, log in at Authentik and open the downloaded `.rdp` file. The `host` value is one entry from `RDPGW_HOSTS`, copied exactly.

## Notes

- **Allowed hosts:** with `unsigned`, the client passes the target host (`?host=…`), and rdpgw only accepts one from `RDPGW_HOSTS`. The comparison is exact, including spelling and port: `Desktop-PC:3389` doesn't match `desktop-pc:3389` or `desktop-pc`. Several hosts are separated by **spaces**, not commas: `RDPGW_HOSTS=desktop-pc:3389 10.0.0.20:3389`. With `desktop-pc:3389, 10.0.0.20:3389` the comma becomes part of the first host, it ends up in the `.rdp` file, and Windows rejects the computer name as invalid. rdpgw doesn't start with an empty list (`Not enough hosts to connect to specified`).
- **Hosts without DNS:** names like `desktop-pc` can be mapped via the commented `extra_hosts` block. These mappings are specific to your network, so they don't belong in the repo. Uncomment and adjust them locally.
- **Issuer copied verbatim:** rdpgw compares the issuer from Authentik with `RDPGW_OIDC_ISSUER` character by character and refuses to start if it differs (`issuer did not match`). Authentik writes it without a port, so a URL built from `AUTHENTIK_URL` (`https://auth.example.com:443`, like other stacks use) would not match. Same as in the gotify stack.
- **Authentik via its public domain:** `app` reaches Authentik through `egress-lan` and NPMplus (hairpin, CONVENTIONS § 10), for the OIDC discovery at start and the token exchange at login.
- **No volume on `/opt/rdpgw`:** the image keeps the program itself there. A volume would hold the version of the first start forever, and updates would have no effect. Sessions are in `/tmp` and only last two minutes, just long enough to download the `.rdp` file.
- **TLS inside:** RDPGW serves HTTPS itself on port 443 with its own certificate. NPMplus forwards to it with `scheme: https`.
- **Healthcheck:** the image has no health endpoint, so the healthcheck only checks that the `rdpgw` process runs.
