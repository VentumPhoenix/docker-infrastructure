# mailcow

Mail server with webmail, calendars, contacts and spam filter. mailcow is not a stack of this repository: it has its own folder, its own compose file and its own update script, and it stays that way. This folder only holds the file that connects it to this setup, so mailcow shows up in Uptime Kuma, Homepage and Dockhand.

**Upstream:** [mailcow/mailcow-dockerized](https://github.com/mailcow/mailcow-dockerized)

| File | What it does |
|---|---|
| `docker-compose.override.yml` | adds the labels for Uptime Kuma and Homepage, and keeps Dockhand from updating mailcow's database, Redis and Memcached |

Compose reads a file with this name automatically, next to mailcow's own `docker-compose.yml`. mailcow's update script leaves it alone.

## Setup

mailcow must already be running on the same host as Dockhand. The commands assume that it's in `/opt/mailcow-dockerized`.

1. Copy `docker-compose.override.yml` into mailcow's folder. If there already is a file with this name, add the labels to it instead of replacing it.
2. Apply it. This recreates four containers (nginx, MySQL, Redis, Memcached), so mail is down for a moment:
   ```bash
   cd /opt/mailcow-dockerized
   docker compose config -q   # must not report an error
   docker compose up -d
   ```
3. Give Dockhand access to the folder: set `DOCKHAND_MAILCOW_DIR=/opt/mailcow-dockerized` in the `.env` of the [dockhand](../dockhand/) stack and redeploy that stack by hand (`docker compose up -d`).
4. In Dockhand, open **Stacks** and click on `mailcowdockerized` (source "Untracked"). Choose **Use detected file**, then **Save**.

   > Don't use the **Adopt** button for this. It names the stack after the folder (`mailcow-dockerized`), which doesn't match mailcow's project name (`mailcowdockerized`). The next deploy would then try to start a second, empty mailcow next to the real one.

## What to do where

| Task | Where |
|---|---|
| Status, logs, start, stop, restart, deploy | Dockhand |
| Update mailcow | on the host: `cd /opt/mailcow-dockerized && ./update.sh` |
| Change settings | on the host: edit `mailcow.conf`, then `docker compose up -d` |

## Notes

- **Updates only with `update.sh`:** it changes the compose file, the configuration and the images together. Dockhand may show newer versions for some images, ignore that.
- **Never delete the volumes:** when you remove the stack or its containers in Dockhand, leave "Delete named volumes" off. All mails and the database are in there.
- **Passwords are visible in Dockhand:** mailcow's `.env` is a link to `mailcow.conf`, so Dockhand shows its database passwords to everyone who may edit the stack. Don't clear the variables there (that deletes the link) and don't mark them as secret (that removes them from `mailcow.conf`, where mailcow's own scripts need them).
- **If mailcow doesn't start after an update** and Compose reports `has neither an image nor a build context specified`, mailcow has dropped a service that the override file still lists. Delete that service from the override file and run `docker compose up -d`.
- **No proxy labels:** the proxy host for the web interface is created by hand in NPMplus. mailcow's nginx isn't in the `npm-proxy` network, so the label sync can't set it up.
- **Mail from other stacks:** how apps on the same host send through mailcow is described under "mailcow on the same host" in the [npmplus README](../npmplus/README.md).
