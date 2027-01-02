# 📋 Variable Register

Every variable used in any stack is listed here. **Same purpose → same name**, in every stack.

- Before adding a new variable, check whether one with the same purpose already exists.
- New variables are added here in the same commit.
- Naming patterns and syntax rules: see [CONVENTIONS.md § 7](CONVENTIONS.md#7-environment-variables--env).

**Legend:** ✅ required · ◐ required only in the stated case · – optional, the default applies

---

## General

| Variable | Req. | Default | Description | Used in |
|---|---|---|---|---|
| `APP_DOMAIN` | ✅ | – | Public domain of the stack's main service, without `https://` | every stack |
| `APP_VERSION` | ◐ if used | – | Image tag, when several services share one image or upgrades must go version by version | authentik, nextcloud, gitlab, wazuh, nojoin, openviking |
| `TZ` | – | `Europe/Berlin` | Time zone of the containers | every stack except hastebin and netbird |
| `PUID` | – | `1000` | User ID the app runs as (only images that support it) | homepage, paperless, heimdall, mealie, fireshare |
| `PGID` | – | `1000` | Group ID the app runs as | homepage, paperless, heimdall, mealie, fireshare |

## Additional domains

Public domains of further services in a stack. Pattern: `<SERVICE>_DOMAIN`, without `https://`.

| Variable | Req. | Default | Description | Used in |
|---|---|---|---|---|
| `COLLABORA_DOMAIN` | ✅ | – | Domain of the Collabora online office | nextcloud |
| `WHITEBOARD_DOMAIN` | ✅ | – | Domain of the Nextcloud Whiteboard server | nextcloud |
| `DIRECTUS_DOMAIN` | ✅ | – | Domain of the Directus CMS | website |
| `PRETIX_DOMAIN` | ◐ variant `pretix` | – | Domain of the booking system and shop | website |
| `PAPERLESS_GPT_DOMAIN` | ◐ variant `ai-ocr` | – | Domain of the paperless-gpt UI | paperless |
| `REGISTRY_DOMAIN` | ◐ variant `registry` | – | Domain of the container registry | gitlab |

## Shared networks

These must have the **same value in every stack**.

| Variable | Req. | Default | Description | Used in |
|---|---|---|---|---|
| `NPM_PROXY_NETWORK` | – | `npm-proxy` | Name of the reverse proxy network | every stack |
| `SOCKET_PROXY_NETWORK` | – | `socket-proxy` | Name of the Docker API network | npmplus, homepage, uptime-kuma |
| `EGRESS_NETWORK` | – | `egress` | Name of the shared network for internet access (no LAN, NetBird or host) | npmplus, remote-host, every stack with internet access |
| `EGRESS_LAN_NETWORK` | – | `egress-lan` | Name of the shared network for internet, LAN, NetBird and host access | npmplus, remote-host, beszel, homepage, nextcloud, rdpgw, semaphore, sillytavern, uptime-kuma |
| `SOCKET_PROXY_HOST` | – | `socket-proxy` | Host name under which the socket proxy is reached | homepage, uptime-kuma |
| `SOCKET_PROXY_PORT` | – | `2375` | Port of the socket proxy | homepage, uptime-kuma, beszel, remote-host |

## Stack networks

Per stack: each stack can set its own value.

| Variable | Req. | Default | Description | Used in |
|---|---|---|---|---|
| `INTERNAL_NET_SIZE` | – | `28` | Size of the stack's `internal` network as prefix length (`28` = up to 13 containers, `27` = 29). Docker picks a free block of that size (needs Docker 29, see CONVENTIONS § 10) | authentik, dockhand, fredy, hastebin, llama-swap (qwen-proxy), invoiceninja, mealie, nextcloud, nojoin, openviking, paperless, patchmon, semaphore, sillytavern (vpn), tandoor, uptime-kuma, wazuh, website |
| `EGRESS_NET_SIZE` | – | `28` | Size of the stack-local `egress` network of `influxdb/docker-compose.telegraf.yml` (hosts without `npmplus`) | influxdb |

## NetBird (remote hosts)

| Variable | Req. | Default | Description | Used in |
|---|---|---|---|---|
| `NETBIRD_IP` | ✅ | – | NetBird IP of **this** host. On the central host: where the NPMplus admin API is published for remote syncs | remote-host, npmplus |
| `NETBIRD_CENTRAL_IP` | ✅ | – | NetBird IP of the central host (NPMplus, Dockhand, Beszel, Uptime Kuma) | remote-host |
| `REMOTE_HOST_NAME` | ✅ | – | Short name of a remote host: agent name in Dockhand, group of its proxy hosts in NPMplus | remote-host |
| `REMOTE_EGRESS_NET_PREFIX` | – | `172.28.0` | Subnet of the shared `egress` network on a remote host (the socket proxy allows its gateway) | remote-host |
| `COMPOSE_PROFILES` | ✅ | – | Optional parts of the remote-host stack: `hawser`, `beszel` | remote-host |

## Database

| Variable | Req. | Default | Description | Used in |
|---|---|---|---|---|
| `DB_PASSWORD` | ✅ | – | Password of the stack's own database. Generate: `openssl rand -hex 32` | authentik, dockhand, nextcloud, paperless, mealie, tandoor, semaphore, patchmon, invoiceninja, nojoin |
| `REDIS_PASSWORD` | ✅ | – | Password of the stack's own Redis. Generate: `openssl rand -hex 32` | patchmon |
| `DB_ROOT_PASSWORD` | ✅ | – | Root password of the database, only for images that need one. Generate: `openssl rand -hex 32` | nextcloud |
| `DIRECTUS_DB_PASSWORD` | ✅ | – | Database password of Directus (stacks with more than one database use `<APP>_DB_PASSWORD`) | website |
| `PRETIX_DB_PASSWORD` | ◐ variant `pretix` | – | Database password of pretix | website |

DB name and DB user are not variables. They are hard-coded in the compose file (= stack name).

## Email (outgoing, SMTP)

| Variable | Req. | Default | Description | Used in |
|---|---|---|---|---|
| `EMAIL_HOST` | ◐ if the app should send email | – | SMTP server | authentik, vaultwarden, mealie, tandoor, gitlab, website, invoiceninja |
| `EMAIL_PORT` | – | `587` | SMTP port. 587 = STARTTLS, which every stack uses | authentik, vaultwarden, mealie, tandoor, gitlab, website, invoiceninja |
| `EMAIL_USERNAME` | – | – | SMTP login | authentik, vaultwarden, mealie, tandoor, gitlab, website, invoiceninja |
| `EMAIL_PASSWORD` | – | – | SMTP password | authentik, vaultwarden, mealie, tandoor, gitlab, website, invoiceninja |
| `EMAIL_FROM` | – | – | Sender address, e.g. `Authentik <auth@example.com>` | authentik, vaultwarden, mealie, tandoor, gitlab, website, invoiceninja |

## Shared services

| Variable | Req. | Default | Description | Used in |
|---|---|---|---|---|
| `AUTHENTIK_URL` | ◐ variant `authentik` / OIDC apps | – | Full URL of Authentik including scheme and port, e.g. `https://auth.example.com:443`. Used by NPMplus for forward auth and by apps for OIDC | npmplus, grafana |
| `GOTIFY_URL` | – | – | Full URL of Gotify without a trailing slash, e.g. `https://gotify.example.com`, for stacks that send pushes. Only together with the application token of the stack | fredy, openviking |

## Login via Authentik (OIDC)

OIDC client of an app at Authentik. Pattern: `<APP>_OIDC_CLIENT_ID` / `<APP>_OIDC_CLIENT_SECRET`.

| Variable | Req. | Default | Description | Used in |
|---|---|---|---|---|
| `RDPGW_OIDC_ISSUER` | ✅ | – | Issuer exactly as Authentik shows it ("OpenID Configuration Issuer"), e.g. `https://auth.example.com/application/o/rdpgw/` | rdpgw |
| `RDPGW_OIDC_CLIENT_ID` | ✅ | – | Client ID of the Authentik provider | rdpgw |
| `RDPGW_OIDC_CLIENT_SECRET` | ✅ | – | Client secret of the Authentik provider | rdpgw |
| `GRAFANA_OIDC_ENABLED` | – | `false` | Enable login via Authentik | grafana |
| `GRAFANA_OIDC_CLIENT_ID` | ◐ if enabled | – | Client ID of the Authentik provider | grafana |
| `GRAFANA_OIDC_CLIENT_SECRET` | ◐ if enabled | – | Client secret of the Authentik provider | grafana |
| `GOTIFY_OIDC_ISSUER` | ◐ variant `oidc` | – | Issuer exactly as Authentik shows it ("OpenID Configuration Issuer"), e.g. `https://auth.example.com/application/o/gotify/` | gotify |
| `GOTIFY_OIDC_CLIENT_ID` | ◐ variant `oidc` | – | Client ID of the Authentik provider | gotify |
| `GOTIFY_OIDC_CLIENT_SECRET` | ◐ variant `oidc` | – | Client secret of the Authentik provider (reaches the container as a file) | gotify |
| `NOJOIN_OIDC_ISSUER` | – | – | Issuer exactly as Authentik shows it ("OpenID Configuration Issuer"), e.g. `https://auth.example.com/application/o/nojoin/`. Set all three or none | nojoin |
| `NOJOIN_OIDC_CLIENT_ID` | – | – | Client ID of the Authentik provider | nojoin |
| `NOJOIN_OIDC_CLIENT_SECRET` | – | – | Client secret of the Authentik provider | nojoin |

## Metrics (InfluxDB)

The same names are used by every stack that talks to InfluxDB (influxdb, telegraf, grafana).

| Variable | Req. | Default | Description | Used in |
|---|---|---|---|---|
| `INFLUXDB_ADMIN_USER` | – | `admin` | Admin user, created on the first start | influxdb |
| `INFLUXDB_ADMIN_PASSWORD` | ✅ | – | Password of the admin user, only used on the first start | influxdb |
| `INFLUXDB_ADMIN_TOKEN` | ✅ | – | Admin API token, only used on the first start. Generate: `openssl rand -hex 32` | influxdb |
| `INFLUXDB_ORG` | – | `homelab` | Organization | influxdb, telegraf |
| `INFLUXDB_BUCKET` | – | `telegraf` | Bucket for the metrics | influxdb, telegraf |
| `INFLUXDB_RETENTION` | – | `30d` | How long metrics are kept, only used on the first start | influxdb |
| `INFLUXDB_URL` | ✅ | – | Public URL of InfluxDB, e.g. `https://influx.example.com` | influxdb (`telegraf`) |
| `INFLUXDB_TOKEN` | ✅ | – | API token of the client (Telegraf: write, Grafana: read), not the admin token | influxdb (`telegraf`) |

## Service accounts

Accounts an automation tool uses to log into an app. Pattern: `<APP>_SERVICE_USER` / `<APP>_SERVICE_PASSWORD`.

| Variable | Req. | Default | Description | Used in |
|---|---|---|---|---|
| `NPM_SERVICE_USER` | ✅ | – | Email of the NPMplus account that `npmplus-docker-sync` logs in with. Also becomes the initial admin on first start | npmplus, remote-host |
| `NPM_SERVICE_PASSWORD` | ✅ | – | Password of that account | npmplus, remote-host |
| `KUMA_SERVICE_USER` | ✅ | – | Uptime Kuma user that AutoKuma logs in with | uptime-kuma |
| `KUMA_SERVICE_PASSWORD` | ✅ | – | Password of that user | uptime-kuma |

## VPN (Gluetun)

| Variable | Req. | Default | Description | Used in |
|---|---|---|---|---|
| `VPN_WIREGUARD_PRIVATE_KEY` | ◐ variant `vpn` | – | WireGuard private key from the VPN provider | sillytavern |
| `VPN_SERVICE_PROVIDER` | – | `protonvpn` | VPN provider, see the Gluetun docs | sillytavern |
| `VPN_SERVER_COUNTRIES` | – | (any) | Countries of the VPN servers, comma-separated | sillytavern |
| `VPN_BYPASS` | – | `'["localhost","127.0.0.1"]'` | Hosts reached directly instead of through the VPN (e.g. LLM servers in the LAN), JSON array of exact host names or IPs | sillytavern |

## App-specific

| Variable | Req. | Default | Description | Used in |
|---|---|---|---|---|
| `ACME_EMAIL` | ✅ | – | Contact address for Let's Encrypt (expiry warnings). Not an SMTP setting | npmplus |
| `AUTHENTIK_SECRET_KEY` | ✅ | – | Key for signing cookies and tokens. Never change it after setup. Generate: `openssl rand -base64 60 \| tr -d '\n'` | authentik |
| `CROWDSEC_BOUNCER_KEY` | ◐ variant `crowdsec` | – | Shared key between the NPMplus bouncer and CrowdSec. Generate: `openssl rand -hex 32` | npmplus |
| `CROWDSEC_ENROLL_KEY` | – | – | Connects the instance to the CrowdSec Console | npmplus |
| `CROWDSEC_INSTANCE_NAME` | – | – | Name of the instance in the CrowdSec Console | npmplus |
| `BESZEL_AGENT_KEY` | ◐ variant `agent`, profile `beszel` | – | Public key of the hub, shown in the Beszel UI when adding a system | beszel, remote-host |
| `BESZEL_AGENT_TOKEN` | ◐ variant `agent`, profile `beszel` | – | Registration token from the Beszel UI | beszel, remote-host |
| `DOCKHAND_STACKS_DIR` | – | `/opt/stacks` | Folder on the host with the stack folders Dockhand deploys | dockhand |
| `DOCKHAND_MAILCOW_DIR` | – | `app-mailcow` (empty volume) | Folder of a mailcow on the same host (e.g. `/opt/mailcow-dockerized`), so Dockhand can manage it | dockhand |
| `MAILCOW_HOSTNAME` | ✅ | – | Public name of the mail server. Comes from mailcow's own `mailcow.conf`, don't set it again | mailcow |
| `RDPGW_HOSTS` | ✅ | – | RDP hosts the gateway may connect to, separated by spaces (no commas) with port, e.g. `desktop-pc:3389 10.0.0.20:3389` | rdpgw |
| `RDPGW_SESSION_KEY` | ✅ | – | Session key, exactly 32 characters. Generate: `openssl rand -hex 16` | rdpgw |
| `RDPGW_SESSION_ENCRYPTION_KEY` | ✅ | – | Session encryption key, 32 characters, different from the others | rdpgw |
| `RDPGW_PAA_TOKEN_SIGNING_KEY` | ✅ | – | Signing key for gateway tokens, 32 characters, different from the others | rdpgw |
| `RDPGW_PAA_TOKEN_ENCRYPTION_KEY` | ✅ | – | Encryption key for gateway tokens, 32 characters, different from the others | rdpgw |
| `RDPGW_WOL_IP` | ◐ variant `wake-on-lan` | – | IP of the host with the wol-service, as NPMplus reaches it (NetBird or LAN IP) | rdpgw (`wake-on-lan`, `wol-service`) |
| `RDPGW_WOL_HOSTS` | ◐ `wol-service` | – | PCs to wake, YAML list in one line, see the [rdpgw README](rdpgw/README.md#wake-on-lan) | rdpgw (`wol-service`) |
| `RDPGW_WOL_PORT` | – | `8081` | Port of the wol-service on its host (host network) | rdpgw (`wake-on-lan`, `wol-service`) |
| `WHITEBOARD_JWT_SECRET` | ✅ | – | Shared secret between Nextcloud and the Whiteboard server. Generate: `openssl rand -hex 32` | nextcloud |
| `PAPERLESS_SECRET_KEY` | ✅ | – | Key for signing sessions and tokens. Generate: `openssl rand -hex 32` | paperless |
| `PAPERLESS_OCR_LANGUAGE` | – | `deu+eng` | OCR languages, joined with `+` | paperless |
| `PAPERLESS_CONSUME_DIR` | – | `app-consume` (volume) | Folder for new documents. A host path (e.g. scanner share) replaces the volume | paperless |
| `PAPERLESS_AI_ENABLED` | – | `false` | AI suggestions and chat with your documents | paperless |
| `PAPERLESS_AI_ENDPOINT` | ◐ variant `ai-ocr` or AI enabled | – | Base URL of an OpenAI-compatible API including `/v1`, e.g. llama-swap | paperless |
| `PAPERLESS_AI_API_KEY` | ◐ variant `ai-ocr` or AI enabled | – | API key of that endpoint (for llama-swap: `LLAMA_SWAP_API_KEY`) | paperless |
| `PAPERLESS_AI_MODEL` | – | `small` | Text model id at the endpoint, also for paperless-gpt | paperless |
| `PAPERLESS_AI_EMBEDDING_MODEL` | – | `embed` | Embedding model id at the endpoint, for the chat | paperless |
| `PAPERLESS_AI_OCR_MODEL` | – | `ocr` | Vision model id at the endpoint, for the OCR of variant `ai-ocr` | paperless |
| `PAPERLESS_AI_REASONING` | – | `off` | `reasoning_effort` sent with every AI request, only matters for `moe` (Qwen4: `off`, `low`, `high`, `xhigh`) | paperless |
| `PAPERLESS_AI_LANGUAGE` | – | `German` | Language of your documents, used in the suggestion prompts of paperless-gpt (variant `ai-ocr`) | paperless |
| `PAPERLESS_GPT_TOKEN` | ◐ variant `ai-ocr` | – | API token of the Paperless user that paperless-gpt works as (reaches the container as a file) | paperless |
| `VAULTWARDEN_SIGNUPS_ALLOWED` | – | `true` | Allow anyone who can reach the domain to create an account | vaultwarden |
| `VAULTWARDEN_SIGNUPS_DOMAINS` | – | (empty = all) | Only these email domains may register, comma-separated | vaultwarden |
| `VAULTWARDEN_SIGNUPS_VERIFY` | – | `false` | Email address must be confirmed before the first login (needs `EMAIL_*`) | vaultwarden |
| `VAULTWARDEN_ADMIN_TOKEN` | – | (empty = admin page disabled) | Argon2 hash for the admin page (`/vaultwarden hash`). Contains `$`, so single quotes in `.env` | vaultwarden |
| `RCLONE_AUTH_FILE` | – | `/opt/rclone-sftp/auth.json` | Credentials file of the SFTP server on the host | nextcloud |
| `RCLONE_SFTP_PORT` | – | `18022` | Host port of the SFTP server | nextcloud |
| `NETBIRD_AUTH_SECRET` | ✅ | – | Shared secret of the NetBird relay. Generate: `openssl rand -hex 32` | netbird |
| `NETBIRD_STORE_ENCRYPTION_KEY` | ✅ | – | Encryption key of the NetBird database. Generate: `openssl rand -base64 32`. Never change it after setup | netbird |
| `NETBIRD_STUN_PORT` | – | `3478` | Host port (UDP) for STUN | netbird |
| `RCLONE_LOG_LEVEL` | – | `INFO` | Log level of rclone (`DEBUG`, `INFO`, `NOTICE`, `ERROR`) | nextcloud |
| `HAWSER_SERVER_URL` | ◐ profile `hawser` | – | WebSocket URL of Dockhand for this agent (`wss://…`), shown in Dockhand | remote-host |
| `HAWSER_TOKEN` | ◐ profile `hawser` | – | Token of this agent, shown in Dockhand | remote-host |
| `HAWSER_STACKS_DIR` | – | `/opt/stacks` | Folder on the host with the stack folders Dockhand deploys there | remote-host |
| `BESZEL_HUB_URL` | ◐ profile `beszel` | – | URL of the Beszel hub the agent reports to | remote-host |
| `BESZEL_AGENT_PORT` | – | `45876` | Port on the NetBird IP the hub connects to | remote-host |
| `TELEGRAF_INTERVAL` | – | `30s` | Collection interval | influxdb (`telegraf`) |
| `TELEGRAF_HOSTNAME` | – | (host name) | Host name in the metrics | influxdb (`telegraf`) |
| `TELEGRAF_HEALTH_PORT` | – | `8099` | Localhost port of the health endpoint (host network) | influxdb (`telegraf`) |
| `TELEGRAF_SOCKET_PROXY_PORT` | – | `2376` | Localhost port of Telegraf's own socket proxy | influxdb (`telegraf`) |
| `GRAFANA_ADMIN_USER` | – | `admin` | Local admin user | grafana |
| `GRAFANA_ADMIN_PASSWORD` | ✅ | – | Password of the local admin user, only used when the user is created | grafana |
| `MEALIE_ALLOW_SIGNUP` | – | `false` | Allow anyone who can reach the domain to create an account | mealie |
| `TANDOOR_SECRET_KEY` | ✅ | – | Django secret key, at least 50 characters. Generate: `openssl rand -hex 32` | tandoor |
| `TANDOOR_ALLOW_SIGNUP` | – | `0` | Allow anyone who can reach the domain to create an account (`1` = yes) | tandoor |
| `SEMAPHORE_ADMIN_USER` | – | `admin` | First admin, created on the first start | semaphore |
| `SEMAPHORE_ADMIN_EMAIL` | – | `admin@localhost` | Email of the first admin | semaphore |
| `SEMAPHORE_ADMIN_PASSWORD` | ✅ | – | Password of the first admin, only used on the first start | semaphore |
| `SEMAPHORE_ACCESS_KEY_ENCRYPTION` | ✅ | – | Encrypts stored SSH keys and passwords. Never change it. Generate: `head -c32 /dev/urandom \| base64` | semaphore |
| `CODE_SERVER_HASHED_PASSWORD` | ✅ | – | Argon2 hash of the code-server password. Contains `$`, so single quotes in `.env` | code-server |
| `CODE_SERVER_WORKSPACE` | – | `app-workspace` (volume) | Project folder; a host path (owned by UID 1000) replaces the volume | code-server |
| `GITLAB_ROOT_PASSWORD` | ✅ | – | Password of the root user, only used on the first start | gitlab |
| `GITLAB_SSH_PORT` | – | `2222` | Host port for git over SSH | gitlab |
| `GITLAB_RUNNER_TOKEN` | ◐ `runner` | – | Token of the runner (`glrt-…`), shown once when you create it in GitLab | gitlab (`runner`) |
| `RUNNER_VERSION` | ◐ `runner` | – | Image tag of the runner, same major.minor version as GitLab, e.g. `alpine-v18.0.1` | gitlab (`runner`) |
| `WAZUH_INDEXER_PASSWORD` | ✅ | – | Password of the indexer user `admin`, must match its hash in `internal_users.yml` | wazuh |
| `WAZUH_DASHBOARD_PASSWORD` | ✅ | – | Password of the indexer user `kibanaserver`, must match its hash in `internal_users.yml` | wazuh |
| `WAZUH_API_PASSWORD` | ✅ | – | Password of the API user `wazuh-wui`, must match `wazuh.yml`. 8–64 chars, upper/lower case, digit, symbol | wazuh |
| `WAZUH_CONFIG_DIR` | – | `/opt/stacks/wazuh/config` | Upstream config folder (certificates and config files) on the host | wazuh |
| `WAZUH_AGENT_PORT` | – | `1514` | Host port for agent events | wazuh |
| `WAZUH_ENROLLMENT_PORT` | – | `1515` | Host port for agent enrollment | wazuh |
| `WAZUH_INDEXER_HEAP` | – | `1g` | Java heap of the indexer | wazuh |
| `WEB_IMAGE` | ✅ | – | Image of the website, e.g. `ghcr.io/you/website:latest` | website |
| `DIRECTUS_SECRET` | ✅ | – | Directus secret key. Generate: `openssl rand -hex 32` | website |
| `DIRECTUS_ADMIN_EMAIL` | ✅ | – | First Directus admin, only used on the first start | website |
| `DIRECTUS_ADMIN_PASSWORD` | ✅ | – | Password of the first Directus admin, only used on the first start | website |
| `PRETIX_INSTANCE_NAME` | – | `pretix` | Name of the pretix instance in emails and the UI | website |
| `PRETIX_WEB_WORKERS` | – | `2` | gunicorn processes of pretix (~250 MB each) | website |
| `PRETIX_TASK_WORKERS` | – | `2` | Parallel background tasks of pretix (celery `--concurrency`) | website |
| `NPM_AUTH_REQUEST_PROVIDERS` | – | `authentik` | Forward-auth providers of the central NPMplus, for remote syncs (`none` without Authentik) | remote-host |
| `KUMA_REMOTE_DOCKER_HOSTS` | – | (empty) | Socket proxies of remote hosts for AutoKuma, each starting with `;`, e.g. `;tcp://100.64.0.2:2375` | uptime-kuma |
| `TEAMSPEAK_VOICE_PORT` | – | `9987` | Host port (UDP) for voice | teamspeak |
| `TEAMSPEAK_FILE_TRANSFER_PORT` | – | `30033` | Host port (TCP) for file transfers, also used inside the container (the server tells clients this port) | teamspeak |
| `HOMEPAGE_REMOTE_DOCKER_HOSTS` | – | (empty) | Socket proxies of remote hosts for Homepage, each entry starting with a comma, e.g. `, vps1: {host: 100.64.0.2, port: 2375}` | homepage |
| `KUMA_MAX_RETRIES` | – | `2` | Retries of every AutoKuma monitor before it goes down and notifies (`2` = on the 3rd failed check in a row) | uptime-kuma |
| `LLAMA_SWAP_API_KEY` | ✅ | – | API key for the llama-swap UI and API (Bearer, `x-api-key` or Basic). Generate: `printf "sk-%s\n" "$(head -c 48 /dev/urandom \| base64)"` | llama-swap |
| `LLAMA_SWAP_API_PATH` | – | `v1` | Public API path (no leading slash) of the `qwen-proxy` variant: `v1` keeps the standard API path (client base `https://<APP_DOMAIN>/v1`); a random value hides the API under a secret prefix (client base `https://<APP_DOMAIN>/<path>/v1`) – recommended, the endpoint then stays unknown to scanners and probes on the plain `/v1` hit the Authentik login | llama-swap |
| `PATCHMON_JWT_SECRET` | ✅ | – | Signs login tokens. Never change it after setup, every session is invalid then. Generate: `openssl rand -hex 64` | patchmon |
| `PATCHMON_SESSION_SECRET` | ✅ | – | Encrypts sessions. Never change it after setup. Generate: `openssl rand -hex 64` | patchmon |
| `PATCHMON_AI_ENCRYPTION_KEY` | ✅ | – | Encrypts stored AI provider credentials. Never change it after setup, they become unreadable. Generate: `openssl rand -hex 64` | patchmon |
| `GOTIFY_ADMIN_USER` | – | `admin` | First admin, created on the first start | gotify |
| `GOTIFY_ADMIN_PASSWORD` | ✅ | – | Password of the first admin, only used on the first start | gotify |
| `GOTIFY_MCP_ENABLED` | – | `false` | MCP endpoint at `/mcp`: AI agents send messages with an application token | gotify |
| `FIRESHARE_ADMIN_USER` | – | `admin` | Name of the admin account (Fireshare warns while it is `admin`) | fireshare |
| `FIRESHARE_ADMIN_PASSWORD` | ✅ | – | Password of the admin account, applied on **every** start | fireshare |
| `FIRESHARE_VIDEOS_DIR` | – | `app-videos` (volume) | Video library; a host path (owned by `PUID`/`PGID`) replaces the volume | fireshare |
| `FIRESHARE_IMAGES_DIR` | – | `app-images` (volume) | Image library; a host path (owned by `PUID`/`PGID`) replaces the volume | fireshare |
| `FIRESHARE_TRANSCODING` | – | `false` | Extra 480p/720p/1080p copies of every video (CPU-heavy) | fireshare |
| `FIRESHARE_WEBHOOK_URL` | – | – | Webhook for new clips, e.g. `https://<gotify>/message?token=<app token>`. Only together with the payload | fireshare |
| `FIRESHARE_WEBHOOK_PAYLOAD` | – | – | JSON body with placeholders like `[[video_url]]`; Gotify example in `.env.example`. Only together with the URL | fireshare |
| `FREDY_AI_ENDPOINT` | ✅ | – | Base URL of an OpenAI-compatible API including `/v1` that rates the listings, e.g. llama-swap | fredy |
| `FREDY_AI_API_KEY` | ✅ | – | API key of that endpoint (for llama-swap: `LLAMA_SWAP_API_KEY`) | fredy |
| `FREDY_AI_PREFERENCES` | ✅ | – | What you are looking for, in your own words: limits, likes, dislikes. One line in single quotes | fredy |
| `FREDY_MCP_TOKEN` | ◐ after the first start | – | MCP token of your Fredy user (Administration → Users). Without it nothing is rated | fredy |
| `FREDY_AI_MODEL` | – | `moe` | Model id at the endpoint | fredy |
| `FREDY_AI_REASONING` | – | `low` | `reasoning_effort` sent with every request (Qwen4: `off`, `low`, `high`, `xhigh`) | fredy |
| `FREDY_AI_LANGUAGE` | – | `German` | Language of the ratings | fredy |
| `FREDY_AI_MIN_SCORE` | – | `70` | Score (0–100) from which a listing goes on the watchlist and triggers a push | fredy |
| `FREDY_GOTIFY_TOKEN` | – | – | Token of a Gotify application for the pushes. Only together with `GOTIFY_URL` | fredy |
| `INVOICENINJA_APP_KEY` | ✅ | – | Encryption key of the app (Laravel `APP_KEY`). Never change it after setup. Generate: `echo "base64:$(openssl rand -base64 32)"` | invoiceninja |
| `INVOICENINJA_ADMIN_EMAIL` | ✅ | – | Email (login) of the first admin, created on the first start | invoiceninja |
| `INVOICENINJA_ADMIN_PASSWORD` | ✅ | – | Password of the first admin, only used on the first start, but must stay set | invoiceninja |
| `NOJOIN_FIRST_RUN_PASSWORD` | ✅ | – | Password for the setup wizard, only used until the first account exists. Generate: `openssl rand -hex 16` | nojoin |
| `NOJOIN_AI_ENDPOINT` | – | `https://api.openai.com/v1` | Base URL of an OpenAI-compatible API including `/v1` for notes and chat, e.g. llama-swap | nojoin |
| `NOJOIN_AI_API_KEY` | – | – | API key of that endpoint (for llama-swap: `LLAMA_SWAP_API_KEY`) | nojoin |
| `NOJOIN_TRANSCRIPTION_API_KEY` | – | – | API key of an OpenAI-compatible speech-to-text service, for servers without a GPU | nojoin |
| `OPENVIKING_ROOT_KEY` | ✅ | – | Root key, only for managing accounts (reaches the container as a file). Generate: `openssl rand -hex 32` | openviking |
| `OPENVIKING_AI_ENDPOINT` | ✅ | – | Base URL of the OpenAI-compatible API that extracts and tidies up memories, including `/v1`, e.g. llama-swap | openviking |
| `OPENVIKING_AI_API_KEY` | ✅ | – | API key of that endpoint (for llama-swap: `LLAMA_SWAP_API_KEY`) | openviking |
| `OPENVIKING_AI_MODEL` | – | `moe` | Model id at that endpoint | openviking |
| `OPENVIKING_API_KEY` | – | – | Your personal key, created after the first start. Without it, nothing is tidied up | openviking |
| `OPENVIKING_LANGUAGE` | – | `de` | Language of the memories | openviking |
| `OPENVIKING_EMBED_THREADS` | – | `4` | CPU threads for the search model | openviking |
| `OPENVIKING_NIGHTLY_TIME` | – | `03:30` | Start of the nightly run (HH:MM) | openviking |
| `OPENVIKING_NIGHTLY_MAX_DELETE` | – | `30` | The nightly run is undone if the LLM deletes more than this percentage of the files | openviking |
| `OPENVIKING_GOTIFY_TOKEN` | – | – | Token of a Gotify application for the nightly report. Only together with `GOTIFY_URL` | openviking |

## Infrastructure (`npmplus` and `remote-host`)

| Variable | Req. | Default | Description |
|---|---|---|---|
| `DOCKER_GID` | ✅ | – | Group ID of the Docker socket on the host: `ls -ln /var/run/docker.sock`. Also used by `remote-host` and `influxdb/docker-compose.telegraf.yml`, which bring their own socket proxy |
| `NPM_PROXY_NET_PREFIX` | – | `172.30.0` | First three octets of the `npm-proxy` subnet. Change only if it collides. Also used by `gitlab`, `patchmon`, `gotify`, `invoiceninja`, `netbird`, `nextcloud` and `nojoin` (trusted proxy) |
| `NPM_PROXY_BRIDGE` | – | `br-npm` | Name of the Linux bridge of `npm-proxy` (used by `firewall`, max. 15 characters) |
| `SOCKET_PROXY_NET_PREFIX` | – | `172.31.0` | First three octets of the `socket-proxy` subnet. Also used by the Beszel `agent` variant, which runs in the host network and has to reach the socket proxy by IP |
| `SOCKET_PROXY_BRIDGE` | – | `br-sockprx` | Name of the Linux bridge of `socket-proxy` (max. 15 characters) |
| `EGRESS_BRIDGE` | – | `br-egress` | Name of the Linux bridge of `egress` (used by `firewall`, max. 15 characters) |
| `EGRESS_LAN_BRIDGE` | – | `br-egress-lan` | Name of the Linux bridge of `egress-lan` (used by `firewall`, max. 15 characters) |
| `FIREWALL_TOLERATED_RULES` | – | `-j MAILCOW` | Foreign iptables rules (extended regex on `iptables -S` lines) that `firewall` accepts above its own instead of reapplying. Empty = none |
| `MAILCOW_IPV4_NETWORK` | – | `172.22.1` | First three octets of mailcow's network on the same host (`IPV4_NETWORK` in `mailcow.conf`). `firewall` keeps the real source IP of connections into it, because mailcow trusts its own network |
| `FIREWALL_MAILCOW_PORTS` | – | `465,587,993` | Published mailcow ports that `egress` may reach via the mail server's public name (comma-separated). Port 25 is left out on purpose: apps send through submission with a password |
| `LEGACY_NETWORK` | – | `npm-frontend` | Old proxy network that NPMplus joins during a migration (files in `npmplus/legacy/`) |
| `LEGACY_MIGRATE_FROM_REDTH` | – | `false` | `true` lets `docker-sync` take over proxy hosts created by Redth/npm-docker-sync (files in `npmplus/legacy/`) |
| `LEGACY_LETSENCRYPT_DIR` | ◐ | – | Host path of the old `/etc/letsencrypt` of nginx-proxy-manager. Only for the commented first-start block in the files in `npmplus/legacy/` |

---

Variables that were renamed during the switch to these conventions are listed in [MIGRATION.md](MIGRATION.md).
