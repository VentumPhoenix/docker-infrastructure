# Invoice Ninja

Invoicing for freelancers and small businesses: clients, invoices, quotes, recurring invoices, payments, expenses and time tracking. Clients see and pay their invoices in a portal; PDFs are rendered with the Chrome inside the image.

**Upstream:** [invoiceninja/invoiceninja](https://github.com/invoiceninja/invoiceninja) · [invoiceninja/dockerfiles](https://github.com/invoiceninja/dockerfiles)

| Service | Purpose |
|---|---|
| `app` | Invoice Ninja: PHP-FPM, queue workers and scheduler (supervisord) |
| `web` | nginx: serves the static files and uploads, passes PHP to `app` |
| `mariadb` | database |
| `redis` | cache, sessions and the job queue |

## Setup

1. Copy `.env.example` to `.env` and fill in the required block. `INVOICENINJA_APP_KEY` is generated with `echo "base64:$(openssl rand -base64 32)"`.
2. Deploy the stack via Dockhand. The first start creates the database and takes a minute or two.
3. Log in at `https://<APP_DOMAIN>` with `INVOICENINJA_ADMIN_EMAIL` and `INVOICENINJA_ADMIN_PASSWORD`, then fill in your company details (Settings → Company Details) and change the password.
4. Optional: set the `EMAIL_*` variables so Invoice Ninja can send invoices, quotes and reminders by email.

## Notes

- **APP key:** encrypts stored secrets such as payment gateway credentials. Never change it after setup and keep it with your backups; without it, a restored database is only partly readable.
- **Secrets as files:** the image's entrypoint (5.14) only reads plain environment variables. A short wrapper in `entrypoint` reads the APP key, the admin password and the database password from `/run/secrets` and hands over to the original entrypoint, so they don't show up in `docker inspect`. The command is the image's own; Compose resets it when `entrypoint` is set.
- **First admin:** only used when the database is created. Changing `INVOICENINJA_ADMIN_PASSWORD` afterwards has no effect, but it must stay set: the entrypoint expects it.
- **Behind NPMplus:** Invoice Ninja trusts `X-Forwarded-*` only from the `npm-proxy` subnet (`NPM_PROXY_NET_PREFIX`), so it sees the real client IP and that the request came in over HTTPS. `REQUIRE_HTTPS` redirects plain HTTP to HTTPS.
- **Email:** without `EMAIL_HOST`, no email goes out; everything else works. Emails to clients use your company name (or the sender name from the email settings) with the address `EMAIL_FROM`.
- **PDFs:** rendered by Chrome inside `app` (`PDF_GENERATOR=snappdf`). Chrome runs without its sandbox (upstream default), so it needs no extra capabilities. Logos and images in a PDF are loaded via the public domain, one of the reasons `app` joins `egress`.
- **Internet access (`egress`):** email, payment gateways for online payments in the client portal (Stripe, PayPal …), and images in PDFs (hairpin through NPMplus, CONVENTIONS § 10).
- **Capabilities:** the entrypoint runs as root, copies the new `public/` folder into its volume after an update, fixes ownership and permissions of `public/` and `storage/`, runs the migrations as `www-data`, and starts supervisord, which drops to `www-data` for PHP-FPM, the queue workers and the scheduler. That needs `CHOWN`, `DAC_OVERRIDE`, `FOWNER`, `SETUID` and `SETGID`.
- **`web`:** `nginx-unprivileged` runs as uid 101 on port 8080 without capabilities and mounts `public/` and `storage/` read-only. It resolves `app` at request time, so a restarted `app` with a new IP is found again without restarting `web`.
- **Uploads:** up to 10 MB (PHP limit of the image); `web` and the NPMplus label use the same limit.
- **Backups:** dump the database (`mariadb-dump -u invoiceninja -p invoiceninja` in `mariadb`, or `mariadb-dump` in a UrBackup pre-backup script), plus the volume `app-storage` (logos, documents, uploaded files) and the APP key from `.env`. `app-public` is recreated from the image on every start, `redis-data` only holds the queue and cache.
- **Updates:** auto, on the major tag `5`. Invoice Ninja releases often; each start runs the migrations and copies the new `public/` folder. The safety nets are the database dump and the Uptime Kuma monitor on `/health`.
