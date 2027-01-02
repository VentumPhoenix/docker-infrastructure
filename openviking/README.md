# OpenViking

Second brain for all AI agents and chats: one shared memory with a web UI, reached over MCP. Claude, Claude Code, Qwen Code and others read and write the same knowledge, and a local LLM tidies it up every night.

**Upstream:** [volcengine/OpenViking](https://github.com/volcengine/OpenViking) · [ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp)

## How it is organized

| Place | What belongs there | Who writes it | Nightly run |
|---|---|---|---|
| `viking://resources/` | Your rules and facts: conventions, infrastructure, project docs | you (Git repos, Studio) | snapshot only, never changed |
| `viking://~/memories/` | What agents learned: preferences, decisions, people | agents, with `remember` | duplicates are merged |
| `viking://~/peers/<repo>/memories/` | What coding agents learned in one Git repo | plugins of the coding agents | duplicates are merged |

Searches cover all three.

## Setup

1. Copy `.env.example` to `.env` and fill in the required block.
2. Deploy the stack via Dockhand. The first start downloads the search model (635 MB).
3. Create your account on the Docker host. The answer contains your personal key (`user_key`):
   ```bash
   docker exec openviking-app-1 sh -c 'curl -s http://127.0.0.1:1933/api/v1/admin/accounts \
     -H "X-API-Key: $(cat /run/secrets/root_key)" -H "Content-Type: application/json" \
     -d "{\"account_id\":\"home\",\"admin_user_id\":\"me\"}"'
   ```
4. Set the key as `OPENVIKING_API_KEY` in `.env` and redeploy. The nightly run needs it.
5. Open `https://<APP_DOMAIN>/studio/`, choose **Open source**, enter `https://<APP_DOMAIN>` and your key.
6. Connect the agents (below), then let one of them import this repository once:
   > Use OpenViking's add_resource: path `https://github.com/<you>/<repo>`, to `viking://resources/<repo>`, watch_interval 1440

   It is fetched again every day, so the agents always know the current conventions.

## Connecting agents

| Client | How |
|---|---|
| Claude (web, desktop, phone) | Add a custom connector with the URL `https://<APP_DOMAIN>/mcp`, log in with your key and click **Authorize** |
| Claude Code, Codex, Antigravity | Installer of the project: `curl -fsSL https://openviking.ai/install \| bash`, choose **Custom URL**. Recalls and saves on its own, through hooks |
| Claude Code, without the plugin | `claude mcp add --scope user --transport http openviking https://<APP_DOMAIN>/mcp --header "Authorization: Bearer <key>"` |
| Qwen Code | `qwen mcp add --scope user --transport http openviking https://<APP_DOMAIN>/mcp --header "Authorization: Bearer <key>"` |
| Gemini app | Custom app with the same URL as Claude. Google officially offers custom apps only in the US, in English and with a personal account. Otherwise use Gemini through Antigravity (row above) |

Every client **without** the plugin also needs these rules, in Claude's personal preferences, `~/.claude/CLAUDE.md` or `~/.qwen/QWEN.md`. Without them, models often forget to look:

```markdown
## Second brain (OpenViking)
- Before you answer anything about my projects, servers, conventions or earlier decisions, call OpenViking's `search` with mode "context" and my message as the query. Follow the preferences you find.
- Before you write a Docker Compose file, read viking://resources/docker-infrastructure/CONVENTIONS.md.
- When I state something that will matter later (a decision, a preference, a changed setup, a pitfall and its fix), save it with `remember`, in my words. Not your own guesses or suggestions.
- Never save passwords, keys or tokens, and nothing confidential from work.
- Never delete or move anything there without asking me.
```

## Nightly run

At `OPENVIKING_NIGHTLY_TIME` the service `nightly`

1. takes a snapshot of everything,
2. lets the LLM merge duplicate memories, for you and for every project,
3. takes another snapshot and pushes a report to Gotify: added (`+`), changed (`~`), deleted (`-`).

If the LLM wants to delete more than `OPENVIKING_NIGHTLY_MAX_DELETE` percent of the files of a project (and more than 3), that project is restored right away and the report says so.

```bash
docker exec openviking-nightly-1 python /nightly.py run             # tidy up now
docker exec openviking-nightly-1 python /nightly.py undo <commit>   # back to a snapshot, the commit is in the report
```

Undo also reverts what was saved after that snapshot. It takes a snapshot first, so an undo can be undone. Studio shows the history and differences under **Filesystem → Snapshots**.

## Notes

- **LLM and GPU:** searching never calls the LLM, so it works while the GPU is busy. Saving does: OpenViking extracts the memories with `OPENVIKING_AI_MODEL`, and llama-swap unloads another running model for that. Requests go out one at a time.
- **Search model on the CPU:** in the `llama-swap` stack, `embed` is in an exclusive group. Every search would unload the big model there, so this stack brings its own small one.
- **First import of a repository** sends one or more requests per file to the LLM and can take hours on a local model.
- **"Nothing to do" every night although there are duplicates:** OpenViking also reports success when the answer of the LLM was unusable. The log of `app` then says `memory operations parse failed`. Try another `OPENVIKING_AI_MODEL`.
- **One key for everything:** memories belong to a user, so all agents share one. If a key leaks, create a new one (Admin API, `regenerate_key`), this also logs out Claude.
- **Cloud chats read along:** whatever Claude or Gemini looks up here is sent to their provider. Keep out what must not leave the house.
- **No Authentik in front:** Claude connects from Anthropic's servers and can't pass forward auth. OpenViking has its own login.
- **Secrets:** OpenViking can't read them from files. The entrypoint loads them into the process, so they don't show up in the Docker API. `OPENVIKING_API_KEY` is the exception, it only exists after the first start.
- **Changing the search model** makes the existing index useless, everything has to be reindexed.
- **Backups:** everything is in the volume `app-data`, including the snapshots. Stop `app` for a consistent copy, or use `ov backup`. `embed-models` can be downloaded again.
- **Updates:** read the [upgrade guide](https://github.com/volcengine/OpenViking/blob/main/docs/en/operate/deployment/upgrade.md), back up, then change `APP_VERSION`.
