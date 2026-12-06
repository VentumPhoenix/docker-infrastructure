# PatchMon

Linux patch management: which updates your hosts need, whether they install cleanly, and a run history you can audit. Agents report from the hosts, patching happens from the UI.

**Upstream:** [PatchMon/PatchMon](https://github.com/PatchMon/PatchMon) · [PatchMon/PatchMon-agent](https://github.com/PatchMon/PatchMon-agent)

## Variants

| File | Adds |
|---|---|
| `docker-compose.yml` | base |
| `docker-compose.rdp.yml` | `guacd` for the in-browser RDP of Windows hosts (see [Notes](#notes)) |

## Setup

1. Copy `.env.example` to `.env` and fill in the required block. The five secrets are generated with `openssl rand -hex`, the comment above each one says which.
2. Deploy the stack via Dockhand.
3. Open the domain and **create the admin user** in the UI — there is no bootstrap command or CLI for it.
4. Add a host in the UI (**Hosts** → add). PatchMon shows a one-line install command with a per-host API key; run it on the target server with root or sudo, and the agent enrols itself. The agent is a single Go binary that only makes outbound connections, so the hosts need no open port and no reachability from the server. On Windows the install is a PowerShell script run in an elevated session, and the agent runs as the Windows service `PatchMonAgent` — same outbound model, no WinRM or open port.

## Notes

- **Agents reach the server over the public domain.** They connect to `https://<APP_DOMAIN>` for reports and for the WebSocket stream, so the domain has to resolve and the certificate has to be valid on every host. That is also why the stack needs the `egress` network from the server side: agent binaries and update checks come from GitHub.
- **Real client IP:** `TRUST_PROXY` is on and `TRUSTED_PROXY_RANGES` is set to the `npm-proxy` subnet, so rate limiting, login lockout and the audit log see the visitor's address from `X-Forwarded-For` instead of NPMplus. If you renamed that subnet, set `NPM_PROXY_NET_PREFIX` to match.
- **Long-running requests:** live patch output and the SSH terminal are WebSocket streams, so `npm.proxy.advanced.config` raises the read and send timeouts to an hour. NPMplus passes WebSocket upgrades through on its own.
- **`guacd` (variant `rdp`)** serves the in-browser RDP for Windows hosts; the base file leaves that feature out. It shares the app's network namespace (`network_mode: "service:app"`), because the app hands it a per-session port on `127.0.0.1` that it cannot reach from a network of its own. There is no `depends_on` between the two: through the shared namespace that would be a dependency cycle, and neither needs the other at start-up. The image is pinned to an exact version upstream and ships no healthcheck, so `guacd` has none either. Switch between base and variant through Dockhand like any other stack; nothing in `.env` changes.
- **Host name:** the agent presence registry identifies the server by its host name. Without the fixed `hostname: patchmon-server`, an update recreates the container, Docker derives a new name from the container ID, and the presence records of the previous process cannot be recognised.
- **Secrets:** PatchMon reads its secrets from plain environment variables, it has no `*_FILE` support, so `JWT_SECRET`, `SESSION_SECRET`, `AI_ENCRYPTION_KEY`, the database password and the Redis password are passed as env vars (CONVENTIONS § 8 fallback). Only the database password of the `postgres` container itself goes as a file, because that image supports `POSTGRES_PASSWORD_FILE`.
- **First run:** the server runs its own database migrations. Because an update can migrate the schema, this stack updates manually — switch off auto-update for it in Dockhand.
- **Backups:** the `patchmon_postgres-data` volume is backed up with `pg_dump`, not as a raw file copy, see [OPERATIONS.md](../OPERATIONS.md).
- **Windows hosts:** PatchMon patches them too, not only reports. From agent 2.1.4 it installs Windows Updates through the Windows Update Agent and applications through winget (by exact winget id; apps winget does not know are reported as not patchable, Chocolatey is not collected). Supported: Windows 10/11 (amd64, native ARM64 on Copilot+ PCs) and Server 2019/2022/2025. Limits worth knowing: PatchMon never reboots a Windows host (runs that need it only flag the host as needing a reboot), hosts without winget (often Server Core/LTSC) patch Windows Updates only, WSUS hosts install only WSUS-approved updates, and the server refuses Windows patch runs on agents older than 2.1.4.
- **Browser RDP for Windows:** the `rdp` variant's `guacd` serves the in-browser RDP sessions — relevant when you want to work on a Windows host from the PatchMon UI instead of an RDP client.