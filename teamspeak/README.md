# TeamSpeak

Voice chat server. Clients connect directly to the server's ports, not through NPMplus.

**Upstream:** [TeamSpeak-Systems/teamspeak-linux-docker-images](https://github.com/TeamSpeak-Systems/teamspeak-linux-docker-images) · [teamspeak/teamspeak6-server](https://github.com/teamspeak/teamspeak6-server)

## Variants

| File | Adds |
|---|---|
| `docker-compose.yml` | base: TeamSpeak 3 server, for TeamSpeak 3 and TeamSpeak 6 clients |
| `docker-compose.ts6.yml` | TeamSpeak 6 beta server instead of TeamSpeak 3 (see [TeamSpeak 6](#teamspeak-6-beta)) |

## Setup

1. Create a DNS record for `APP_DOMAIN` that points straight at this host (with Cloudflare: DNS only, no proxy). TeamSpeak doesn't go through NPMplus.
2. If your provider has a firewall in front of the host, open `9987/udp` (voice) and `30033/tcp` (file transfers) there, or the ports set in `TEAMSPEAK_VOICE_PORT` and `TEAMSPEAK_FILE_TRANSFER_PORT`.
3. Copy `.env.example` to `.env` and fill in the required block.
4. Deploy the stack via Dockhand.
5. In the log of `app`, look for the privilege key (`token=…`) and the ServerQuery login (`loginname= "serveradmin", password= …`). The server prints both **only on its very first start**, so save them right away.
6. Connect with the TeamSpeak client to `APP_DOMAIN` and enter the privilege key when it asks (or later under Permissions → Use Privilege Key). You're now server admin.

## TeamSpeak 6 (beta)

`docker-compose.ts6.yml` runs the TeamSpeak 6 server, which is still a beta.

- **Clients:** use the TeamSpeak 6 client. TeamSpeak 3 clients can't reliably join a TeamSpeak 6 server, while the TeamSpeak 6 client also joins TeamSpeak 3 servers. If some of your users still have TeamSpeak 3, stay with the base.
- **License with an end date:** the beta brings a free license (one server, 32 slots) that ends on a fixed date per build: February 1, 2027 for `6.0.0-beta15`. The log shows it at every start under `ending date`. Upstream renews it about every two months with a new build. After that date, the server won't start until it runs a newer build, so raise the image tag in time.
- **Updates:** pinned to an exact version and manual. Updates change the database schema, and an older build can't start on an updated database. Back up the volume `app-ts6-data` first, read the server announcements in the [TeamSpeak community forum](https://community.teamspeak.com/), then raise the tag.
- **Separate data:** the variant uses the volume `app-ts6-data` instead of `app-data`. There is no migration from TeamSpeak 3 (upstream), so switching starts an empty server with a new privilege key (setup step 5). Switching back to the base finds the TeamSpeak 3 server as it was.
- **Link:** the Homepage tile uses `teamspeak://`, the link scheme of the newer clients; upstream doesn't document it for TeamSpeak 6. If it doesn't open the client, connect by hand.
- **Log hint "Socket buffers limited by the kernel":** harmless, the server runs with the smaller buffers. To follow it, raise `net.core.rmem_max` and `net.core.wmem_max` on the host (sysctl), e.g. to `4194304`.

## Notes

- **Published ports** (exception to CONVENTIONS § 10): voice is UDP, and the server needs the real client IP for bans and flood protection, which a proxy in between would hide. Both ports can be changed. The file transfer port is the same inside and outside the container, because the server tells clients which port to use.
- **ServerQuery** (admin interface for bots and tools like YaTQA) is not reachable from outside: TeamSpeak 3 listens only on `127.0.0.1` inside the container (healthcheck, `docker exec`), TeamSpeak 6 has it switched off.
- **Monitoring:** Uptime Kuma can't check UDP, so its monitor checks the file transfer port (TCP) at `APP_DOMAIN`. That shows whether the server runs and is reachable from outside.
- **License:** without a license file, both versions run one virtual server with 32 slots. The TeamSpeak 3 build has an end date as well (`3.13.9`: July 1, 2027, shown in the log); the base updates automatically, so newer builds arrive on their own.
- **Hardening:** the server runs as uid 9987 without capabilities and with a read-only root filesystem. The TeamSpeak 3 entrypoint writes its ini files to a tmpfs.
- **Internet:** at start, the server loads the myTeamSpeak identity revocation list through `egress`, which the published ports need anyway.
- **Backups:** the volume holds the SQLite database, uploaded files and logs. A copy of the running database can be inconsistent (SQLite with WAL). For a reliable backup, stop `app` in the UrBackup pre-backup script and start it again afterwards; it's back within seconds.
