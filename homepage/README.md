# Homepage

Dashboard of the setup. Services appear automatically: Homepage reads the `homepage.*` labels of all containers through the socket proxy.

**Upstream:** [gethomepage/homepage](https://github.com/gethomepage/homepage)

## Setup

1. Copy `.env.example` to `.env` and fill in the required block.
2. Make sure NPMplus runs with the `authentik` variant. Homepage has no login of its own (see below).
3. Deploy the stack via Dockhand.
4. The group order is set automatically: the one-shot job `config-init` adds a `layout` with the four standard groups (Infrastructure, Security, Monitoring, Apps) to `settings.yaml` (volume `app-config`), if it has none yet.

## Notes

- **Login via Authentik:** Homepage has no login, so it's protected with `npm.proxy.auth_request: "authentik"`. Without the `authentik` variant of NPMplus, the label is ignored and the dashboard is public.
- **Remote hosts:** list the socket proxy of every remote host (stack [remote-host](../remote-host/)) in `HOMEPAGE_REMOTE_DOCKER_HOSTS`, each entry starting with a comma, e.g.
  ```
  HOMEPAGE_REMOTE_DOCKER_HOSTS=, vps1: {host: 100.64.0.2, port: 2375}, vps2: {host: 100.64.0.3, port: 2375}
  ```
  Homepage then also shows the labeled containers of those hosts. It reaches them via `egress-lan` and NetBird.
- `docker.yaml` is defined inline in the compose file and points to the socket proxy. It's written in YAML flow style on one line, so the variable can append the remote hosts. Any changes to it belong in the compose file, not in the volume.
- **Order:** groups follow the `layout` in `settings.yaml`. `config-init` only writes it once: if `settings.yaml` already has a `layout:` line, it changes nothing, so edit the layout freely in the volume (e.g. add a group). Within a group, services are sorted by the label `homepage.weight` (lower first, default `0`), then by name.
