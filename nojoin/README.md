# Nojoin

Records online meetings (Meet, Teams, Zoom) in the browser, transcribes them on your own server, tells the speakers apart and writes notes and tasks. No bot joins the call, and the audio stays with you.

**Upstream:** [Valtora/Nojoin](https://github.com/Valtora/Nojoin) · [pgvector/pgvector](https://github.com/pgvector/pgvector)

| Service | Purpose |
|---|---|
| `app` | API, login, MCP connector |
| `frontend` | web app |
| `web` | nginx in front of both, the only one NPMplus reaches |
| `worker-gpu` | speech recognition, live captions, speaker separation (in the base on the CPU) |
| `worker-cpu` | converts audio, imports, backups |
| `worker-io` | notes, chat, search index, calendar sync, periodic jobs |
| `worker-parse` | reads attached documents |
| `postgres`, `redis` | database with search index, job queue |

## Variants

| File | Adds |
|---|---|
| `docker-compose.yml` | base, everything runs on the CPU |
| `docker-compose.gpu.yml` | speech recognition on an NVIDIA GPU, much faster. Needs a GTX 16 / RTX 20 or newer with 8 GB of free VRAM, driver 580 or newer and the [Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html) |

## Setup

1. Copy `.env.example` to `.env` and fill in the required block. Set the AI endpoint too if you have one (see [AI](#ai-for-notes-and-chat)).
2. Deploy the stack via Dockhand. The two worker images are large (together about 5 GB to download).
3. Open `https://<APP_DOMAIN>/setup` **right away** and enter `NOJOIN_FIRST_RUN_PASSWORD`. The sign-in page has no link to it.
4. In the wizard, choose the transcription model: *Turbo* with a GPU, *Small* or *Base* without one. After you created the owner account, Nojoin downloads the models in the background.
5. The last step checks whether your browser can record. Then make a short test recording.

**Recording** works best in Chrome or Edge: join the meeting in a browser tab, start the recording in Nojoin and share that tab **with audio**. Firefox, Safari and phones only record the microphone.

## AI for notes and chat

Recording, transcripts and search work without AI. For notes, titles, chat and live hints there are two ways:

- **Your own LLM or an API:** set `NOJOIN_AI_ENDPOINT` and `NOJOIN_AI_API_KEY`, e.g. those of the [llama-swap](../llama-swap/) stack, then choose the model in Settings → AI providers and press *Test connection*. Nojoin itself only knows OpenAI, the endpoint works because its OpenAI library accepts another address. A long meeting needs a model with a large context: two hours are about 30,000 tokens.
- **A Claude or ChatGPT subscription:** every user connects their own in Settings → Your AI. The transcripts then go to that provider.

## Login via Authentik

Optional, Nojoin has its own user accounts.

1. In Authentik, create an OAuth2/OIDC provider + application (slug `nojoin`, client type *Confidential*). Redirect URI: `https://<APP_DOMAIN>/api/v1/login/oidc/callback`.
2. Set `NOJOIN_OIDC_ISSUER`, `NOJOIN_OIDC_CLIENT_ID` and `NOJOIN_OIDC_CLIENT_SECRET` and redeploy.
3. Link your existing owner account: Settings → Profile and security → Single sign-on. Otherwise your first login via Authentik creates a second account.

Everyone who may open the application in Authentik gets an account at the first login. Limit that in Authentik with a binding on the application.

## Notes

- **Ask before you record:** in many countries, Germany included, recording a conversation without the consent of everyone involved is a criminal offence. Nojoin doesn't tell the others that you are recording, that's up to you. It also stores voiceprints to recognize speakers, which are biometric data.
- **Memory:** the final transcript of one meeting needs about 6 GB. The `mem_limit` values are upper limits, an idle stack needs far less. With less than 16 GB on the host, use a small model or a speech-to-text service.
- **Speech-to-text service instead of a GPU:** set `NOJOIN_TRANSCRIPTION_API_KEY`, then enter address and model in Settings → Transcription → Advanced. The recordings are sent to that service.
- **GPU shared with an LLM:** if llama-swap fills the VRAM of the same card, the transcription runs out of memory. Leave 8 GB free or use another host.
- **No usage data:** Nojoin sends a daily heartbeat and usage statistics to its developer by default. Both are off here.
- **Secrets as files:** database and setup password reach the containers as Compose secrets. The image can't read files, so the entrypoints export them. The optional keys (AI, transcription, OIDC) are normal environment variables, because a secret can't be optional.
- **Encryption key:** Nojoin creates its own in `app-data` (`.data_encryption_key`). It encrypts calendar and AI logins, so back up `app-data` together with the database.
- **Backup:** `app-data` holds recordings, documents and keys, the database needs a dump (`docker exec nojoin-postgres-1 pg_dump -U nojoin nojoin`). `worker-models` can be downloaded again. Nojoin also has its own export in Settings → Backup and restore, an unencrypted ZIP file with all password hashes.
- **Updates:** manual. Read the [release notes](https://github.com/Valtora/Nojoin/releases), make a backup, stop the stack, raise `APP_VERSION` and start it again. All images need the same version. Compare `web-nginx` with the upstream `nginx/nginx.conf` if the notes mention the proxy.
- **Healthcheck of the workers:** only checks that the process runs. A worker that is busy with a long recording doesn't answer Celery's ping and would count as broken.
- **GPU fallback:** if the driver is too old, `worker-gpu` works on the CPU without an error. Settings → System and logs shows the device in use.
