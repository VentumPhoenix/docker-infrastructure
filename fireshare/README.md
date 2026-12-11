# Fireshare

Share game clips and other videos with a link: upload or drop them into a folder, Fireshare creates posters and previews, and anyone with the link can watch without an account. Your own library stays private unless you mark a video as public.

**Upstream:** [fireshare-app/fireshare](https://github.com/fireshare-app/fireshare)

## Setup

1. Copy `.env.example` to `.env` and fill in the required block. To use existing clips, set `FIRESHARE_VIDEOS_DIR` to their folder on the host (see Notes).
2. Deploy the stack via Dockhand.
3. Log in at `https://<APP_DOMAIN>` with `FIRESHARE_ADMIN_USER` (default `admin`) and `FIRESHARE_ADMIN_PASSWORD`.
4. Upload clips in the UI, or copy them into the library folder. Fireshare scans it every 5 minutes.
5. Optional, a push message on your phone for every new clip: in [Gotify](../gotify/), create an application "Fireshare" and copy its token. Set `FIRESHARE_WEBHOOK_URL` to `https://<gotify domain>/message?token=<token>` and copy `FIRESHARE_WEBHOOK_PAYLOAD` from `.env.example`, then redeploy. The button *Test Webhook* in the UI settings (Integrations) sends a sample message.

## Notes

- **Public upload is closed:** out of the box, Fireshare accepts uploads **without a login** (`/api/upload/public`; only the button is hidden), so anyone who finds the domain could fill your disk. The one-shot job `config-init` turns `allow_public_upload` off once after the first start. If you want public uploads, turn them back on in the UI settings; the job doesn't touch them again (marker file `.public_upload_closed` in `app-data`).
- **Admin password:** applied on **every** start, so change it in `.env`, not in the UI. Fireshare has no `*_FILE` support, so it's a plain environment variable (CONVENTIONS § 8). Fireshare shows a warning in the UI as long as the user name is `admin`; set `FIRESHARE_ADMIN_USER` to something else to get rid of it.
- **Library on the host:** `FIRESHARE_VIDEOS_DIR` and `FIRESHARE_IMAGES_DIR` default to Docker volumes. A host path (e.g. the folder your capture software writes to) must be readable and, for uploads, writable by `PUID`/`PGID`. Fireshare never changes ownership of a library that isn't empty; it logs a warning if it can't write there.
- **Image `latest-lite`:** CPU transcoding with the system FFmpeg, about a fifth of the size of the CUDA image. GPU transcoding (NVENC) would need the standard image plus a GPU reservation.
- **Transcoding** (`FIRESHARE_TRANSCODING=true`) creates 480p/720p/1080p copies of every video for slow connections. It costs a lot of CPU and disk (volume `app-processed`); without it, viewers get the original file.
- **Capabilities:** the entrypoint runs as root, creates the app user, fixes ownership of `/data` and `/processed`, starts nginx and then drops to `PUID`/`PGID` with gosu. That needs `CHOWN`, `DAC_OVERRIDE`, `SETUID` and `SETGID`. Port 8080 inside the container avoids `NET_BIND_SERVICE`.
- **`pids_limit: 4096`:** nginx inside starts one worker per CPU core, each with a pool of 64 threads. On a 28-core host that's about 1,800 threads at idle; with a lower limit the workers fail with `pthread_create() failed` and the site doesn't load.
- **Notifications about new clips:** Fireshare posts a JSON payload to `FIRESHARE_WEBHOOK_URL` once a new clip is scanned and its poster exists. Placeholders like `[[video_title]]` and `[[video_url]]` (the public link `https://<APP_DOMAIN>/w/<id>`) are filled in; the list is in `.env.example`. The example payload is Gotify's message format, and tapping the notification opens the clip. Both variables are needed together, otherwise Fireshare refuses to start; invalid JSON in the payload stops it as well. When set, they overwrite the webhook settings in the UI on every start; when empty, the UI settings stay. The URL contains the app token in plain text, because Fireshare has no `*_FILE` support.
- **Internet access (`egress`):** for the webhook, which reaches Gotify via its public domain (hairpin through NPMplus, CONVENTIONS § 10), and for game artwork from SteamGridDB (API key in the UI settings). The library itself needs no internet.
- **Backups:** the database is SQLite in `app-data` (`db.sqlite`, back it up with `sqlite3 db.sqlite ".backup backup.sqlite"`), plus your library (`app-videos`, `app-images` or the host folders). `app-processed` only holds posters, previews and transcodes, which Fireshare can recreate.
- **Updates:** auto, on `latest-lite` (there is no major tag). A single container that runs its own database migrations on start; the safety net is the backup above plus the Uptime Kuma monitor.
