# Paperless-ngx

Document management: scanned or uploaded documents are OCR'd, tagged automatically and become full-text searchable.

**Upstream:** [paperless-ngx/paperless-ngx](https://github.com/paperless-ngx/paperless-ngx) · [gotenberg/gotenberg](https://github.com/gotenberg/gotenberg) · [apache/tika-docker](https://github.com/apache/tika-docker) · [icereed/paperless-gpt](https://github.com/icereed/paperless-gpt)

| Service | Purpose |
|---|---|
| `app` | Paperless-ngx (web UI, OCR, background tasks) |
| `postgres` | database |
| `redis` | task queue |
| `gotenberg` | *(variant tika)* converts Office documents and emails to PDF |
| `tika` | *(variant tika)* extracts text from Office documents |
| `paperless-gpt` | *(variant ai-ocr)* re-reads scanned pages with a vision model |

## Variants

| File | Adds |
|---|---|
| `docker-compose.yml` | base (PDFs and images) |
| `docker-compose.tika.yml` | Office documents (Word, Excel, …) and emails via Tika + Gotenberg |
| `docker-compose.ai-ocr.yml` | AI OCR: paperless-gpt re-reads scans and photos with a vision model, e.g. from llama-swap (see [AI OCR](#ai-ocr-paperless-gpt)) |
| `docker-compose.ai-ocr-tika.yml` | both |

## Setup

1. Copy `.env.example` to `.env` and fill in the required block.
2. Deploy the stack via Dockhand. For the ai-ocr variants, start with the base or tika file: paperless-gpt needs an API token, and that only exists once Paperless runs (see [AI OCR](#ai-ocr-paperless-gpt)).
3. Create the admin account in the console of `app` (Dockhand console or `docker compose exec app`):
   ```bash
   createsuperuser
   ```
   Use the image's wrappers (`createsuperuser`, `document_exporter`, `document_llmindex` …), not `python3 manage.py`: only they load the secrets that reach the container as files.
4. Log in at `https://<APP_DOMAIN>`.
5. Optional, AI with llama-swap: see [AI](#ai-suggestions-and-chat) and [AI OCR](#ai-ocr-paperless-gpt).

## AI (suggestions and chat)

Paperless has a built-in AI, off by default. With it, a document gets AI suggestions for title, tags, correspondent and document type (button in the document view), and you can ask questions about your documents in a chat. Paperless only calls the model when you use one of these, not for every new scan.

With the [llama-swap](../llama-swap/) stack, everything stays on your own hardware:

1. Set `PAPERLESS_AI_ENABLED=true`, `PAPERLESS_AI_ENDPOINT` (e.g. `https://llm.example.com/v1`, with the qwen-proxy variant `https://llm.example.com/<LLAMA_SWAP_API_PATH>/v1`) and `PAPERLESS_AI_API_KEY` (= `LLAMA_SWAP_API_KEY`).
2. Redeploy. The model is `small` (Qwen3.5 4B) unless you set `PAPERLESS_AI_MODEL`, embeddings come from `embed` (`PAPERLESS_AI_EMBEDDING_MODEL`).
3. Optional, to use the chat on existing documents right away: run `document_llmindex rebuild` in the console of `app`. Otherwise Paperless updates the index every night at 02:10.
4. Optional, better text from scans and photos: the [ai-ocr variant](#ai-ocr-paperless-gpt) re-reads them with the `ocr` model of llama-swap and replaces Tesseract's text.

- **Request:** OpenAI-compatible chat completions with tool calling (`tool_choice: required`), which llama-server supports with `--jinja`. The answers come in the language of your Paperless UI.
- **Why a small model:** suggestions are one tool call on one document, chat answers come from a few matching text passages. A 4B model with strong tool calling does both; `moe` (35B) would only add load time. `small` has thinking switched off in llama-swap, so suggestions come right away.
- **Reasoning:** every request carries `reasoning_effort` (`PAPERLESS_AI_REASONING`, default `off`). It only matters if you set `PAPERLESS_AI_MODEL=moe`: without it, the qwen-proxy variant of llama-swap would default to `xhigh`, and every suggestion would take long.
- **Embeddings for the chat** come from the same endpoint and key: the `embed` model of llama-swap (EmbeddingGemma 300M), multilingual, so German questions find German documents. It loads together with `small` (see [Paperless models](../llama-swap/README.md#paperless-models)). Without embeddings, suggestions would fall back to the full-text search for similar documents. Another endpoint needs an embedding model there, set its id as `PAPERLESS_AI_EMBEDDING_MODEL`.
- **Model swaps:** `small`, `embed` and `ocr` load together on the GPU of llama-swap. The first request unloads a big model like `moe` or `rp` (they don't fit next to each other), after that chat questions, suggestions and OCR need no further swaps.
- **Memory:** the AI libraries add several hundred MB to `app`, so its limit is 3 GB.
- **UI settings win:** the same options exist in the UI (Settings → Configuration). Values set there override the environment variables.

## AI OCR (paperless-gpt)

The ai-ocr variants add [paperless-gpt](https://github.com/icereed/paperless-gpt): it sends every scanned page as an image to a vision model and replaces the text Paperless got from Tesseract. With the `ocr` model of llama-swap (GLM-OCR), crooked phone photos and faxes come out almost error-free where Tesseract returns nothing or garbage. Better text means better full-text search, and better AI suggestions and chat answers. It works without `PAPERLESS_AI_ENABLED`; the two only share endpoint and key.

1. Paperless runs (base or tika file, see [Setup](#setup)), and so does llama-swap. llama-swap brings the `ocr` model in its config; it downloads on the first request (~1.4 GB).
2. In Paperless, create an API token: profile menu (top right) → **My Profile** → API Auth Token. The user must be able to see and edit the documents; the simplest choice is your own account.
3. Fill in the block `REQUIRED FOR VARIANT ai-ocr` in `.env`: the token as `PAPERLESS_GPT_TOKEN`, a domain for the paperless-gpt UI, and the AI endpoint and key (the same values as for the AI above).
4. Switch the stack in Dockhand to `docker-compose.ai-ocr.yml` (or `docker-compose.ai-ocr-tika.yml`) and redeploy. Paperless and its data stay as they are.
5. In Paperless, create the tag `paperless-gpt-ocr-auto` (paperless-gpt doesn't create it), then a workflow (Workflows → Add): trigger **Document Added**, action **Assignment** → that tag. From then on every new document goes through the AI OCR. For existing documents, select them in the document list and add the same tag.
6. paperless-gpt picks up every document with that tag and replaces its content with the OCR text; a document whose OCR keeps failing gets `paperless-gpt-failed` instead (after `OCR_MAX_RETRIES`, default 3). The UI at `https://<PAPERLESS_GPT_DOMAIN>` (behind Authentik) shows the OCR runs and can OCR a single document by hand.

- **What changes:** only the document's text (content) in Paperless, which full-text search, AI suggestions and the chat use. The PDF and its text layer (from Tesseract) stay as they are. A searchable PDF from paperless-gpt needs word positions, which only Google Document AI delivers, not a vision model (upstream limitation).
- **Digital pages are skipped** (`OCR_SKIP_DIGITAL_PAGES`): pages with a clean text layer, such as born-digital invoices, keep their own text, only scanned pages go to the model. So the workflow can tag every document.
- **All pages:** `OCR_LIMIT_PAGES` is `0`. With the upstream default of 5, the text of every later page would be lost, because the result replaces the whole content.
- **Speed and GPU:** the `ocr` model runs on the GPU of llama-swap, much faster than the CPU times in the table below. It loads together with the other Paperless models; `moe` fills the GPU on its own, so an OCR batch unloads it, and the next request for `moe` loads it again (see [Paperless models](../llama-swap/README.md#paperless-models)).
- **Model choice**, tested on a German invoice (umlauts, table, IBAN) with the paperless-gpt prompt, on a CPU with 4 threads (times on the GPU are much shorter):

  | | Scan | Phone photo (crooked, blurred, noisy) | Fax (~95 dpi, black and white) | Time per page |
  |---|---|---|---|---|
  | Tesseract (Paperless) | 0.8 % errors | nothing readable | 3.6 % errors | seconds |
  | **GLM-OCR 0.9B** (`ocr`) | **0 %** | **0 %** | **0.2 %** (one missing umlaut) | ~50–65 s |
  | LightOnOCR-2 1B | 0 % | 0 % | 0 % | ~55–90 s |

  LightOnOCR-2 also gets the fax umlaut right, but is about 40 % slower, needs more RAM and writes tables as HTML, which would end up in the document text. GLM-OCR writes plain text and ranks first on OmniDocBench v1.5. paperless-gpt's own OCR prompt and GLM-OCR's native prompt gave the same results, so the prompt stays the upstream default.
- **Suggestions from paperless-gpt** (optional): it can also suggest titles, tags and correspondents with `PAPERLESS_AI_MODEL` (tag `paperless-gpt` for review in its UI, `paperless-gpt-auto` for automatic). Paperless has this built in (see [AI](#ai-suggestions-and-chat)), so the variant is meant for OCR. Its suggestions are written in `PAPERLESS_AI_LANGUAGE` (default German).
- **Inside the stack:** `paperless-gpt` calls the Paperless API at `http://app-internal:8000`, not via the public domain. For that, `app` allows the host `app-internal` (`PAPERLESS_ALLOWED_HOSTS`); `APP_DOMAIN` stays allowed, because Paperless adds the host of `PAPERLESS_URL` itself.
- **Login:** paperless-gpt has none, and its UI and API can read and change your documents, so Authentik sits in front of it (`npm.proxy.auth_request: "authentik"`). Without the `authentik` variant of NPMplus, the label is ignored and paperless-gpt is public: anyone who finds the domain can read and change your documents through it.
- **Secrets:** paperless-gpt only reads plain environment variables, so a small entrypoint wrapper reads the Paperless token and the API key from `/run/secrets` and hands over to the image's entrypoint (like the invoiceninja stack).
- **Root at start:** the image's entrypoint creates its user (uid 10001), fixes the ownership of `/app` and the volumes, then drops to that user. That needs `CHOWN`, `SETUID` and `SETGID`. The line `adduser: /home/paperless-gpt: Operation not permitted` at start is harmless: the entrypoint fixes the ownership of the home folder right after.
- **Data:** `paperless-gpt-prompts` (prompt templates, editable in the UI), `paperless-gpt-config` (UI settings), `paperless-gpt-db` (SQLite: change history for undo, OCR runs). Nothing in there that Paperless can't do without; a backup is optional.
- **Updates:** `paperless-gpt` is pinned to an exact version. The project is young (0.x) and changes a lot between releases; read the release notes before raising the tag. Upstream tests against Paperless 2.20 and 3.0; it only uses the stable document, tag and correspondent API.

## Notes

- **Scanner share:** new documents are picked up from the consume folder. By default, that's the Docker volume `app-consume`. For a scanner or SMB share, set `PAPERLESS_CONSUME_DIR` to a host path. The files there should belong to `PUID`/`PGID`.
- **OCR languages:** German, English, French, Italian and Spanish are included in the image. Other languages are downloaded at every start (`PAPERLESS_OCR_LANGUAGES`, needs internet), so they're deliberately not configured here.
- **Gotenberg without internet:** it only sits in `internal`, JavaScript is off and only local files are allowed. A document can't make it load anything from outside.
- **AI endpoint via the public domain:** `app` and `paperless-gpt` reach llama-swap through `egress` and NPMplus (hairpin, CONVENTIONS § 10), like any other client. Your documents' text and scans go only to that endpoint.
- **Login via Authentik (optional):** Paperless supports OIDC via django-allauth. It has its own login, so Authentik isn't required.
- **Postgres 18:** the volume is mounted at `/var/lib/postgresql` (new layout of version 18), unlike the other stacks that still run 16.
- **Updates:** manual, because updates run database migrations. Switch off auto-update for this stack in Dockhand and read the release notes before a major version jump.
