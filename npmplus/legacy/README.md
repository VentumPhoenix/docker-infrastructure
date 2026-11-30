# NPMplus – legacy network support

Temporary files for switching from an older proxy network (e.g. `npm-frontend` of a previous NPM or NPMplus setup). Apps that still sit in the old network keep working while you migrate their stacks one by one. Delete this folder once no setup needs it anymore.

Each file here is the [variant](../README.md#variants) of the same name, plus:

- **NPMplus also joins the old network** (`LEGACY_NETWORK`, default `npm-frontend`). Existing proxy hosts keep working, including those that forward to container names or IPs of the old network.
- **`docker-sync` finds apps in both networks:** it takes the upstream IP from any network NPMplus is in, not only from `npm-proxy`. Old stacks with labels keep their proxy hosts before they move to `npm-proxy`. Apps in neither network are still skipped.
- **Optional:** `LEGACY_MIGRATE_FROM_REDTH=true` takes over proxy hosts created by [Redth/npm-docker-sync](https://github.com/Redth/npm-docker-sync), if the old stacks used that tool.
- **Optional, coming from nginx-proxy-manager (jc21) by hand:** a commented block mounts the old `/etc/letsencrypt` (`LEGACY_LETSENCRYPT_DIR`) for the first start, so NPMplus takes over the certificates. [`migrate-from-npm.sh`](../README.md#migrating-from-nginx-proxy-manager) does that automatically, with a backup and rollback, and is the better way.

## Usage

**Dockhand:** replace the compose file of the existing `npmplus` stack with the legacy file of your variant. Keep the stack name and its variables, and add `LEGACY_NETWORK` if the old network isn't called `npm-frontend`.

**By hand**, from the `npmplus` folder (`--project-directory .` makes Compose read `npmplus/.env`):

```sh
docker compose -p <project> --project-directory . -f legacy/docker-compose.<variant>.yml up -d
```

**When no app is left** in the old network (`docker network inspect <old network>` shows only NPMplus), switch the stack back to the normal variant file and delete the old network: `docker network rm <old network>`.

## Things to know

- **The firewall doesn't filter the old network.** Apps there can still reach each other and the internet, as before. The isolation only applies once an app is in `npm-proxy`.
- **The project name matters:** `docker-sync` finds NPMplus as `<project>-app-1`. Keep the stack name (`-p`) the same as for the normal variant.
- **Don't edit these files by hand.** They are generated from the variant files: after changing a variant, run `python3 npmplus/legacy/generate.py`. CI fails if they are out of date.
