# 🐳 docker-infrastructure

Docker Compose stacks for a self-hosted homelab, built around one idea: **zero trust that stays readable.** Nothing talks to anything unless the compose file explicitly allows it, and every stack is built the same way.

The repository is public to back up and version the configuration, and as inspiration for others in the self-hosting community.

## Stacks

| Stack | Group | What it does | Variants |
|---|---|---|---|
| [npmplus](npmplus/) | Infrastructure | Reverse proxy, certificates, Docker label sync, socket proxy, firewall. **Deploy first.** | `authentik`, `crowdsec`, `authentik-crowdsec` |
| [dockhand](dockhand/) | Infrastructure | Deploys and updates all other stacks | – |
| [netbird](netbird/) | Infrastructure | Self-hosted WireGuard mesh VPN | – |
| [rdpgw](rdpgw/) | Infrastructure | Remote desktop gateway (RDP over HTTPS), login via Authentik | `wake-on-lan`, `wol-service` (host in the LAN of the PCs) |
| [semaphore](semaphore/) | Infrastructure | Web UI for Ansible, Terraform/OpenTofu and scripts | – |
| [patchmon](patchmon/) | Infrastructure | Linux patch management with agents on your hosts | `rdp` |
| [remote-host](remote-host/) | Infrastructure | Connects another Docker host via NetBird: Dockhand (Hawser), Beszel agent, NPMplus sync with a gateway to its apps, socket proxy for Uptime Kuma and Homepage | – |
| [authentik](authentik/) | Security | Single sign-on (OIDC) and forward auth | – |
| [vaultwarden](vaultwarden/) | Security | Bitwarden-compatible password manager | – |
| [wazuh](wazuh/) | Security | Security monitoring (SIEM/XDR) with agents | – |
| [uptime-kuma](uptime-kuma/) | Monitoring | Uptime monitoring, monitors created from labels (AutoKuma) | – |
| [beszel](beszel/) | Monitoring | Server and container monitoring | `agent` |
| [homepage](homepage/) | Monitoring | Dashboard, filled from labels | – |
| [influxdb](influxdb/) | Monitoring | Time series database for metrics. Telegraf collector for every host included | `telegraf` (every host) |
| [grafana](grafana/) | Monitoring | Dashboards for metrics (InfluxDB) | – |
| [heimdall](heimdall/) | Monitoring | Start page with tiles for all web apps | – |
| [gotify](gotify/) | Monitoring | Push notifications for alerts and scripts, live to phone and browser | `oidc` |
| [nextcloud](nextcloud/) | Apps | Files, office (Collabora), whiteboard, virus scan, SFTP | – |
| [paperless](paperless/) | Apps | Document management with OCR and full-text search | `tika`, `ai-ocr` |
| [sillytavern](sillytavern/) | Apps | LLM chat frontend, API requests optionally through a VPN | `vpn` |
| [llama-swap](llama-swap/) | Apps | Local LLM server (llama.cpp) with GPU, models switch on demand | `qwen-proxy` |
| [openviking](openviking/) | Apps | Second brain: shared memory for all AI agents and chats (MCP), tidied up every night by your own LLM | – |
| [hastebin](hastebin/) | Apps | Pastebin for code snippets | – |
| [mealie](mealie/) | Apps | Recipe manager with meal planner and shopping lists | – |
| [tandoor](tandoor/) | Apps | Recipe manager with meal planning and nutrition data | – |
| [code-server](code-server/) | Apps | VS Code in the browser, behind Authentik | – |
| [gitlab](gitlab/) | Apps | Git hosting with merge requests, issues and CI/CD | `registry`, `runner` (runs CI/CD jobs, on any host) |
| [fireshare](fireshare/) | Apps | Share game clips and videos with a link | – |
| [fredy](fredy/) | Apps | Flat hunting: searches property portals, your own LLM rates every new listing | – |
| [invoiceninja](invoiceninja/) | Apps | Invoices, quotes, payments and time tracking with a client portal | – |
| [nojoin](nojoin/) | Apps | Meeting recorder: transcripts, speakers and notes on your own server | `gpu` |
| [teamspeak](teamspeak/) | Apps | Voice chat server (TeamSpeak 3), clients connect directly | `ts6` |
| [website](website/) | Apps | Template: website + Directus CMS, optional pretix for bookings and shop | `pretix` |

Every stack folder contains a `docker-compose.yml`, a `.env.example` and a `README.md`.

## How it fits together

```
Internet ──80/443──▶ NPMplus ──npm-proxy──▶ app of each stack ──internal──▶ its database
                        ▲                         │
                        │ labels                  ├──egress──────▶ internet (only if needed)
               npmplus-docker-sync               └──egress-lan──▶ internet + LAN/NetBird/host (only if needed)
                        │
              socket-proxy (read-only Docker API) ◀── AutoKuma, Homepage
```

- **Only NPMplus publishes ports.** Apps join the shared network `npm-proxy`, where only NPMplus may open connections to them. Apps can't reach each other.
- **Outbound access only on request.** Apps that need the internet join the shared network `egress` (no LAN, NetBird or host). Apps that also need the LAN, NetBird or the host join `egress-lan`. Containers can't reach each other in either.
- **Labels instead of clicking.** Each app carries labels for three tools:
  - `npm.proxy.*`: [npmplus-docker-sync](https://github.com/VentumPhoenix/npmplus-docker-sync) creates the proxy host and certificate.
  - `kuma.*`: AutoKuma creates the uptime monitor.
  - `homepage.*`: Homepage adds the dashboard tile.
- **Login everywhere.** Apps without a login of their own get Authentik in front of them with a single label: `npm.proxy.auth_request: "authentik"`.
- **No direct Docker socket.** Everything that needs the Docker API goes through a read-only socket proxy.
- **Secrets as files.** Passwords reach the containers via `/run/secrets/…`, not as environment variables.

The full rule set is in **[CONVENTIONS.md](CONVENTIONS.md)**. Every variable is listed in **[VARIABLES.md](VARIABLES.md)**. How to switch a stack to a new compose file and copy, rename or move volumes safely is in **[OPERATIONS.md](OPERATIONS.md)**.

## Requirements

| Component | Minimum | Why |
|---|---|---|
| Docker Engine | **29.0** | size-only subnets of the stack networks (`0.0.0.0/28`, so a network doesn't take a whole /16). Docker 28 creates them **broken without an error**. `gw_priority` on `egress` / `egress-lan` needs 28.0 |
| Docker Compose | **v2.33.1** (`docker compose`, not the old `docker-compose`) | `gw_priority` in compose files |
| Host | Linux with iptables (nft or legacy) | the `firewall` of the `npmplus` stack manages `DOCKER-USER` and `INPUT` |

Check with `docker version` and `docker compose version`. Dockhand runs Compose itself, so its bundled Compose must meet the same minimum.

## Tools this setup relies on

- **[Dockhand](https://github.com/Finsys/dockhand):** deploys and updates the stacks. Every stack is a single compose file, so it can be deployed through Dockhand as is.
- **[NPMplus](https://github.com/ZoeyVid/NPMplus):** reverse proxy with automatic certificates, HTTP/3 and a built-in CrowdSec bouncer.
- **[UrBackup](https://github.com/uroni/urbackup_backend):** backs up all hosts and Windows computers to a separate machine. It's not a stack; [`urbackup`](urbackup/) holds the scripts that connect new devices.
- **[mailcow](https://github.com/mailcow/mailcow-dockerized):** mail server with its own folder and update script. It's not a stack; [`mailcow`](mailcow/) holds the file that connects it to Dockhand, Uptime Kuma and Homepage.
- **[npmplus-docker-sync](https://github.com/VentumPhoenix/npmplus-docker-sync):** creates NPMplus proxy hosts from container labels.

## Getting started

1. Deploy [npmplus](npmplus/) **by hand**. It creates the shared networks that every other stack joins. Coming from nginx-proxy-manager? Use its [migration script](npmplus/README.md#migrating-from-nginx-proxy-manager).
2. Deploy [dockhand](dockhand/) **by hand**:
   ```bash
   cp .env.example .env   # fill in the REQUIRED block
   docker compose up -d
   ```
3. Deploy every other stack **through Dockhand**, with its variables from `.env.example`.
4. The stack's `README.md` lists any first-time steps.

Each `docker-compose.yml` lists its required variables at the top (`x-required`). Compose refuses to start and names the missing variable if one isn't set.

## License

[MIT](LICENSE)

---
*Happy self-hosting!* 🚀
