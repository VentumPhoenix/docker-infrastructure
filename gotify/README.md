# Gotify

Self-hosted push notifications: apps and scripts send a message with a simple HTTP request, the Android app and the web UI receive it live over a WebSocket. A good target for alerts from Uptime Kuma, Beszel, [Fireshare](../fireshare/) webhooks or your own scripts.

**Upstream:** [gotify/server](https://github.com/gotify/server)

## Variants

| File | Adds |
|---|---|
| `docker-compose.yml` | base, local login only |
| `docker-compose.oidc.yml` | login via Authentik (OIDC), in the web UI and the Android app (see [Login via Authentik](#login-via-authentik)) |

## Setup

1. Copy `.env.example` to `.env` and fill in the required block (for the variant `oidc` also its block, see below).
2. Deploy the stack via Dockhand.
3. Log in at `https://<APP_DOMAIN>` with `GOTIFY_ADMIN_USER` (default `admin`) and `GOTIFY_ADMIN_PASSWORD`, or with Authentik in the variant `oidc`.
4. Create an **application** for every sender (e.g. "Fireshare"). Its token goes into the sender: `https://<APP_DOMAIN>/message?token=<app token>`.
5. Install the Gotify app on your phone and log in with `https://<APP_DOMAIN>` and the **same user** that owns the applications (see Notes). The app keeps a WebSocket open to Gotify and shows every message as a notification, also over mobile data.

## Login via Authentik

Variant `docker-compose.oidc.yml`. The local login stays as a fallback.

1. In Authentik, create an application with an **OAuth2/OpenID provider** (client type confidential). Redirect URIs, both strict:
   - `https://<APP_DOMAIN>/auth/oidc/callback` (web UI)
   - `gotify://oidc/callback` (Android app)
2. Create the group **Gotify Admins** in Authentik and add yourself. Its members become admins in Gotify, everyone else a normal user. Authentik sends the groups in the default `profile` scope, nothing else to configure.
3. Optional: bind a group or user to the application in Authentik. Without a binding, every Authentik user may log in (as a normal user with an empty account).
4. Copy from the provider page into `.env`: **OpenID Configuration Issuer** as `GOTIFY_OIDC_ISSUER`, plus client ID and secret.
5. Deploy `docker-compose.oidc.yml` instead of `docker-compose.yml` via Dockhand.

## Notes

- **Messages belong to a user:** applications (senders) and clients (phones, browsers) belong to the user who created them, and a phone only receives the messages of its own user's applications. With Authentik, your first OIDC login creates a **new** user, separate from the local admin (`GOTIFY_ADMIN_USER`). So log in via Authentik first, create the applications there, and log in on the phone via Authentik too. Gotify doesn't link the two accounts on its own.
- **Issuer copied verbatim:** Gotify compares the issuer character by character and refuses to start if it differs. Authentik builds it from the host name of the request. Gotify sends a port in the `Host` header if the URL contains one, so a URL built from `AUTHENTIK_URL` (`https://auth.example.com:443`, like other stacks use) would not match. That's why the issuer is its own variable.
- **Authentik needed at start (variant `oidc`):** Gotify reads Authentik's discovery document on start and exits if it can't reach it; Docker restarts it until Authentik answers (at the latest every minute). Once running, an Authentik outage only blocks new logins. Push to logged-in phones and messages from senders keep working.
- **Admin password:** only used when the database is created. Change it later in the UI; changing `GOTIFY_ADMIN_PASSWORD` has no effect afterwards. It reaches the container as a file (`GOTIFY_DEFAULTUSER_PASS_FILE`), and so does the OIDC client secret (`GOTIFY_OIDC_CLIENTSECRET_FILE`).
- **Registration is off:** only the admin creates local users (UI → Users). In the variant `oidc`, Authentik users get their account on their first login.
- **Port 8080 inside the container:** Gotify listens on 8080 instead of 80, so it runs with all capabilities dropped. The image runs as root without a separate user; with all capabilities dropped and `no-new-privileges`, root inside can only write its own data volume.
- **Real client IP:** Gotify trusts `X-Forwarded-For` only from the `npm-proxy` subnet (`NPM_PROXY_NET_PREFIX`). On a [remote host](../remote-host/), the gateway connects from `.1` of the same subnet, so this works there too.
- **MCP endpoint** (`/mcp`, since Gotify 3.2): lets AI agents send messages with an application token. Off by default, turn it on with `GOTIFY_MCP_ENABLED=true`.
- **Internet access:** the base file has none. Senders and clients connect to Gotify, Gotify itself never connects out. The variant `oidc` joins `egress` to reach Authentik via its public domain (hairpin through NPMplus, CONVENTIONS § 10).
- **Senders in other stacks** reach Gotify via its public domain. They need `egress` for that (hairpin through NPMplus), see CONVENTIONS § 10.
- **Backups:** messages, users and app tokens live in a SQLite database in the volume `app-data` (`gotify.db`, plus `images/` for app icons). Back it up consistently, e.g. with `sqlite3 gotify.db ".backup backup.db"` in a UrBackup pre-backup script.
- **Updates:** auto, on the major tag `3`. A single Go binary that migrates its own small database; a major upgrade (like 2 → 3, which changed the configuration) needs a change of the tag in the compose file.
