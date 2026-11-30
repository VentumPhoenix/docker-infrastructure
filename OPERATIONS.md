# 🛠️ Operations: migrating stacks and moving volumes

How to switch a running stack to a new compose file, and how to copy, rename or move its data without losing anything. This applies to every stack, not only to the one-time switch described in [MIGRATION.md](MIGRATION.md).

> ⚠️ **Docker can't rename a volume.** "Renaming" always means: create a new volume, copy the data, check it, and delete the old volume only at the very end. Until then, the old volume is your rollback.

---

## Contents

1. [Rules](#1-rules)
2. [Before you start](#2-before-you-start)
3. [Switching a stack to a new compose file](#3-switching-a-stack-to-a-new-compose-file)
4. [Renaming a volume](#4-renaming-a-volume)
5. [Large volumes with little downtime](#5-large-volumes-with-little-downtime)
6. [Databases](#6-databases)
7. [Moving a stack to another host](#7-moving-a-stack-to-another-host)
8. [Backup to a file and restore](#8-backup-to-a-file-and-restore)
9. [Rollback](#9-rollback)
10. [Cleaning up](#10-cleaning-up)

---

## 1. Rules

- **Copy, never move.** The old volume stays untouched until the new stack has run correctly for a while.
- **Stop the writers first.** A volume is only copied while no container writes to it. Mount the source `:ro` in the copy container, so a typo can't damage it.
- **Let Compose create the target volume** (`docker compose create`). Volumes made by hand with `docker volume create` lack the Compose labels, and Compose then warns that the volume "was not created by Docker Compose".
- **Keep owners and permissions.** `cp -a`, `tar -p` and `rsync -a --numeric-ids` keep the numeric user and group IDs. Only change ownership if the new compose file runs the service as a different user (see [Ownership](#ownership)).
- **Databases need special care:** a file copy only works with the database stopped and the same major version. For anything else, use a dump (see [Databases](#6-databases)).
- **One stack at a time.** Check each stack before starting the next one.

## 2. Before you start

```sh
docker compose ls                       # real project names (Dockhand may differ from the folder name)
docker volume ls --filter label=com.docker.compose.project=<project>   # the stack's volumes
docker ps -a --filter volume=<volume>   # which containers use a volume
docker system df -v | grep <project>    # size per volume
df -h /var/lib/docker                   # free space: you need at least the size of the volumes you copy
```

- **Backup:** make sure the last UrBackup run succeeded, or create a file backup first (see [section 8](#8-backup-to-a-file-and-restore)).
- **Write down** the project name, the old volume names and the old `.env`. Keep the old compose file and `.env` next to the new ones until the end, because the [rollback](#9-rollback) needs them.
- **Read the stack's README** and the release notes of the images, if the new file also changes image versions.

In this guide, `<project>` is the Compose project name, `<old>` / `<new>` the volume name **without** the project prefix. Docker stores volumes as `<project>_<volume>`.

## 3. Switching a stack to a new compose file

The general procedure, e.g. when service, volume or network names change:

```sh
# 1. Stop the old stack. "down" keeps volumes (never add -v)
docker compose -p <project> -f <old file> down

# 2. Create the new stack without starting it: creates networks, containers and empty volumes
docker compose -p <project> -f docker-compose.yml create

# 3. Copy every renamed volume (section 4), or dump and restore databases (section 6)

# 4. Start and watch the logs
docker compose -p <project> -f docker-compose.yml up -d
docker compose -p <project> logs -f --tail 100

# 5. Check: healthchecks, login, data visible, proxy host online in NPMplus, Uptime Kuma green
docker compose -p <project> ps
```

- **Same project name:** Use the same `-p` as before (in Dockhand: the same stack name). Then volumes that keep their name are reused without copying.
- **Renamed services:** `down` with the **old** file removes the old containers. If they are already gone from the file, `docker compose up -d --remove-orphans` removes them.
- **Changed proxy hosts:** If the new file gets its proxy host from labels, first delete a manually created proxy host for the same domain in NPMplus, otherwise they collide.
- **With Dockhand:** stop the stack in Dockhand, run steps 2–3 on the host with the stack's folder and project name, then deploy in Dockhand.

## 4. Renaming a volume

With the stack stopped and the new volume created (steps 1–2 above):

```sh
# Copy
docker run --rm \
  -v <project>_<old>:/from:ro \
  -v <project>_<new>:/to \
  alpine sh -c 'cp -a /from/. /to/'

# Check: no output means identical content
docker run --rm \
  -v <project>_<old>:/from:ro \
  -v <project>_<new>:/to:ro \
  alpine diff -rq /from /to

# Check owners (compare the numeric IDs)
docker run --rm -v <project>_<old>:/v:ro alpine ls -lan /v
docker run --rm -v <project>_<new>:/v:ro alpine ls -lan /v
```

- `/from/.` (with the dot) copies the content including hidden files, not the folder itself.
- **The target must be empty.** If the new stack already started with the empty volume, the app may have written fresh files into it (new database, default config). Then stop the stack and empty the target first: `docker run --rm -v <project>_<new>:/to alpine sh -c 'rm -rf /to/* /to/.[!.]* /to/..?*'`. Check the volume name twice before running this.
- **Into another project** (e.g. a stack gets a new name): it works the same way, only the prefix of the target changes: `-v <new project>_<new>:/to`.

### Ownership

Containers see numeric IDs, not user names. If the old file ran a service as root and the new one sets `user: "1000:1000"` (or the image switched to a non-root user), the copied files still belong to root and the app can't write to them. Then adjust the owner in the new volume, never in the old one:

```sh
docker run --rm -v <project>_<new>:/to alpine chown -R 1000:1000 /to
```

Which ID is right is in the compose file (`user:`) or in the image docs. Database images (`postgres`, `mariadb`) handle their own data directory, so don't change those.

## 5. Large volumes with little downtime

For volumes with many gigabytes (e.g. Nextcloud `app-data`), copy in two passes with `rsync`. The first pass runs while the app is still running, the second one only copies what changed since then:

```sh
SYNC='apk add --no-cache rsync >/dev/null && rsync -aH --numeric-ids --delete --info=progress2 /from/ /to/'

# 1. First pass, app still running (create the new volume beforehand, e.g. with "docker compose create")
docker run --rm -v <project>_<old>:/from:ro -v <project>_<new>:/to alpine sh -c "$SYNC"

# 2. Stop the old stack, then the final pass (fast, only changes)
docker compose -p <project> -f <old file> down
docker run --rm -v <project>_<old>:/from:ro -v <project>_<new>:/to alpine sh -c "$SYNC"
```

- `--delete` removes files from the target that were deleted in the source meanwhile. It only touches `/to`.
- An interrupted `rsync` can simply be started again and continues where it stopped.
- The container needs internet access once for `apk add`. Without it, use `cp -a` and plan the downtime accordingly.
- Never copy **database** volumes like this while the database runs. Only the final pass with the database stopped counts, or use a dump.

## 6. Databases

| Situation | Method |
|---|---|
| Volume renamed, same image and major version | stop the database, copy the files ([section 4](#4-renaming-a-volume)) |
| **Major upgrade** (e.g. `postgres:16` → `postgres:17`, `mariadb:10.11` → `mariadb:11.8`) | **dump and restore**. The new major version can't read the old files |
| Other engine or other host architecture | dump and restore |

> Read the app's upgrade notes first. Some apps (e.g. Authentik) document their own procedure for a database upgrade.

### PostgreSQL

```sh
# 1. Dump while the old database runs (stop the app and workers first, so nothing writes)
docker compose -p <project> -f <old file> stop app worker   # every service that uses the database
docker compose -p <project> -f <old file> exec -T postgres \
  sh -c 'pg_dumpall -U "$POSTGRES_USER"' > <project>-postgres.sql
docker compose -p <project> -f <old file> down

# 2. Start only the new, empty database
docker compose -p <project> -f docker-compose.yml up -d postgres

# 3. Restore. "role ... already exists" for the main user is expected and harmless
docker compose -p <project> -f docker-compose.yml exec -T postgres \
  sh -c 'psql -U "$POSTGRES_USER" -d postgres' < <project>-postgres.sql

# 4. Start everything
docker compose -p <project> -f docker-compose.yml up -d
```

### MariaDB

```sh
# Dump (the root password comes from the secret file)
docker compose -p <project> -f <old file> exec -T mariadb sh -c \
  'mariadb-dump -u root -p"$(cat /run/secrets/db_root_password)" --all-databases --single-transaction --routines --events' \
  > <project>-mariadb.sql

# Restore into the new, empty database
docker compose -p <project> -f docker-compose.yml exec -T mariadb sh -c \
  'mariadb -u root -p"$(cat /run/secrets/db_root_password)"' < <project>-mariadb.sql
```

Old MariaDB images (before 11) call the tools `mysqldump` and `mysql`.

- The dump file holds all data in plain text, including password hashes. Store it like a backup and delete it at the end.
- **Check the dump before going on:** it must not be empty and must end without an error (`tail <file>`).
- For a major upgrade, keep the old database volume until the app runs correctly with the new version. A rollback then just means starting the old file again.

## 7. Moving a stack to another host

The volume is streamed as a `tar` archive over SSH, without a temporary file:

```sh
# On the new host: put the stack folder and .env in place, then create the volumes
docker compose -p <project> -f docker-compose.yml create

# On the old host: stop the stack, then stream every volume
docker compose -p <project> down
docker run --rm -v <project>_<volume>:/from:ro alpine tar -C /from -cf - . \
  | ssh <new host> 'docker run --rm -i -v <project>_<volume>:/to alpine tar -C /to -xpf -'
```

- Use the **same project name** on the new host, otherwise the target volume is called differently.
- `tar -p` keeps the permissions. Owner IDs are kept because the extracting container runs as root.
- For large volumes, use `rsync` over SSH on the hosts' `/var/lib/docker/volumes/<project>_<volume>/_data` paths (as root, with the stacks stopped on both sides), or the two-pass approach from [section 5](#5-large-volumes-with-little-downtime).
- On the new host, the shared networks must exist first: deploy [npmplus](npmplus/) or [remote-host](remote-host/) before the app stack.
- Afterwards, update DNS, the NPMplus proxy host (if the app now runs on a remote host) and the Uptime Kuma monitors.

## 8. Backup to a file and restore

A quick extra backup before a risky change, independent of UrBackup:

```sh
mkdir -p ~/volume-backups

# Backup (stack stopped)
docker run --rm -v <project>_<volume>:/from:ro -v ~/volume-backups:/backup alpine \
  tar -C /from -czf /backup/<project>_<volume>.tar.gz .

# Restore into an empty volume (stack stopped)
docker run --rm -v <project>_<volume>:/to -v ~/volume-backups:/backup:ro alpine \
  tar -C /to -xzpf /backup/<project>_<volume>.tar.gz
```

Check the archive with `tar -tzf <file> | head` before relying on it.

## 9. Rollback

As long as the old volumes exist, a rollback is just the old file:

```sh
docker compose -p <project> -f docker-compose.yml down        # stop the new stack (volumes stay)
docker compose -p <project> -f <old file> --env-file <old .env> up -d
```

Data written by the new stack in the meantime is not in the old volumes. If the new stack has already been running in production for a while, copy back with the same commands as in [section 4](#4-renaming-a-volume), in the other direction.

## 10. Cleaning up

Only when the new stack has been running correctly for some days and at least one backup of the new volumes exists:

```sh
docker volume rm <project>_<old>                          # one by one, with the exact name
docker network ls                                         # leftover networks of the old file
docker network rm <old network>
rm <project>-postgres.sql <project>-mariadb.sql           # dump files
```

- **No `docker volume prune -a`.** It deletes every volume not used by a container, including those of stopped stacks.
- `docker volume rm` refuses to delete a volume that a container still uses. Then check with `docker ps -a --filter volume=<name>` which one it is.
