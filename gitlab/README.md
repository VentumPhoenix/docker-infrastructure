# GitLab CE

Git hosting with merge requests, issues, wiki and CI/CD, all in one omnibus container. Optionally with a container registry for Docker images and a runner that builds them.

**Upstream:** [gitlab-org/omnibus-gitlab](https://gitlab.com/gitlab-org/omnibus-gitlab) · [gitlab-org/gitlab-runner](https://gitlab.com/gitlab-org/gitlab-runner) · [docker-library/docker](https://github.com/docker-library/docker) · [GitLab Docker docs](https://docs.gitlab.com/install/docker/)

## Files

| File | Runs on | Purpose |
|---|---|---|
| `docker-compose.yml` | GitLab host | base |
| `docker-compose.registry.yml` | GitLab host, instead of the base | variant: base plus container registry (see [Container registry](#container-registry)) |
| `docker-compose.runner.yml` | GitLab host or any other host, in addition | runs the CI/CD jobs, e.g. to build images (see [Runner](#runner)) |

## Setup

1. Copy `.env.example` to `.env` and fill in the required block. Pick `APP_VERSION` from the [image tags](https://hub.docker.com/r/gitlab/gitlab-ce/tags).
2. Open the SSH port (`GITLAB_SSH_PORT`, default 2222) in the host firewall.
3. Deploy the stack via Dockhand. The first start takes several minutes.
4. Log in at `https://<APP_DOMAIN>` as `root` with `GITLAB_ROOT_PASSWORD`. Disable open registration in the admin area if you don't want it.

## Container registry

The variant `registry` adds a registry for Docker images on its own domain. Every project gets its own area in it, under **Deploy → Container registry**. The login and the permissions are those of GitLab.

1. Create a DNS record for `REGISTRY_DOMAIN` that points to NPMplus. NPMplus needs a certificate for this domain, a wildcard certificate is used automatically.
2. Set `REGISTRY_DOMAIN` and deploy `docker-compose.registry.yml` instead of `docker-compose.yml`. The data stays, GitLab restarts once.
3. Log in with your GitLab user name and a personal access token (scopes `read_registry` and `write_registry`), then push:

   ```sh
   docker login registry.example.com
   docker build -t registry.example.com/<group>/<project>:latest .
   docker push registry.example.com/<group>/<project>:latest
   ```

- **Who can pull:** the images are as visible as the project. For a public project, everyone can pull them without a login.
- **For a server that only pulls,** create a deploy token in the project (Settings → Repository, scope `read_registry`) instead of using your own account.
- **Disk space:** images are stored in the volume `app-data` and are part of its backup. Set up a cleanup policy per project (Settings → Packages and registries), otherwise every build stays forever.
- **Freeing disk space:** if you add the registry on GitLab 19.0 or newer, it deletes images without a tag by itself, 24 hours later at the earliest. A registry from an older version only frees the space with `docker exec <stack>-app-1 gitlab-ctl registry-garbage-collect -m`, and it's offline meanwhile. The command stops with an error if the automatic way is active.

## Runner

GitLab only manages the jobs of a pipeline, a runner executes them. It's a stack of its own, because it needs a token from the running GitLab, and it may run on another host.

1. In GitLab, open the project, then Settings → CI/CD → Runners → **Create project runner**. Tick "Run untagged jobs" and copy the token (`glrt-…`), it's only shown once.
2. Deploy `docker-compose.runner.yml` as a stack of its own, e.g. `gitlab-runner`. Its variables are in `.env.runner.example`: copy that file to `.env` there and fill in the required block.
3. Check: the runner is shown as online in the same place in GitLab.

A pipeline that builds an image and pushes it to the registry (`.gitlab-ci.yml`):

```yaml
build:
  image: docker:29
  services:
    - docker:29-dind
  script:
    - echo "$CI_REGISTRY_PASSWORD" | docker login -u "$CI_REGISTRY_USER" --password-stdin "$CI_REGISTRY"
    - docker build -t "$CI_REGISTRY_IMAGE:$CI_COMMIT_REF_SLUG" .
    - docker push "$CI_REGISTRY_IMAGE:$CI_COMMIT_REF_SLUG"
```

The `$CI_REGISTRY…` variables come from GitLab, there is nothing to set up.

- **Only for trusted projects:** `dind` is privileged, and so is the `docker:dind` service of a job. Whoever may change a pipeline can therefore take over the host with some effort. So create it as a project runner (or for a group whose members you all trust), not as an instance runner, and don't let it run pipelines of forks. For more distance, deploy it on a host of its own.
- **Own Docker instead of the host's:** the jobs run in the Docker daemon of the service `dind`, not in that of the host. They don't see its containers and volumes, and `docker prune` in a job doesn't touch them. All jobs together get at most 4 GB of memory (`mem_limit` of `dind`), raise it for large builds.
- **More jobs at the same time:** raise `concurrent` in `configs.runner-config`.
- **GitLab in the LAN:** `egress` only reaches the internet and the apps behind the NPMplus of the same host. If the GitLab domain leads to an address in the LAN or in NetBird, use `egress-lan` for both services.
- **New token or changed config:** raise the number in the label `config.version`, otherwise the container keeps the old file.
- **Disk space:** downloaded images stay in the volume `dind-data`. Clean it up with `docker exec gitlab-runner-dind-1 docker system prune -af --volumes`. It doesn't belong into a backup: exclude `/var/lib/docker/volumes/*_dind-data/*` in UrBackup.

## Notes

- **Configuration as a file:** the whole `gitlab.rb` part is defined inline (`configs:`) and loaded via `GITLAB_OMNIBUS_CONFIG: from_file(...)`. Passwords (SMTP, root) never appear as environment variables. Add more GitLab settings in `configs.app-config`.
- **Root password** comes from a Compose secret and is only used on the first start.
- **No single quotes** in the email values: they end up in Ruby strings.
- **SSH (exception):** git over SSH can't go through the reverse proxy, so its port is published. The clone URLs use `GITLAB_SSH_PORT`.
- **Resources:** GitLab is heavy. The official baseline is 16 GB RAM for the host, 8 GB at minimum. `mem_limit` is 8 GB, the bundled Prometheus is off to save memory.
- **Updates:** manual. GitLab must be upgraded along its [upgrade path](https://docs.gitlab.com/update/upgrade_paths/), stopping at every required version. Back up first.
- **Newer GitLab versions** move some nginx settings to `gitlab_rails['nginx'][...]`, and `registry_nginx[...]` to `registry['nginx'][...]`. Up to 19.7, both spellings work and the old one only causes a warning. If a later version removes it, move them accordingly.
