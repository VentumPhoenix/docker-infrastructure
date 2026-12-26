# llama-swap

Local LLM server: runs GGUF models with llama.cpp on the GPU and switches between them on demand. OpenAI-compatible API plus a web UI. Models download from Hugging Face on first use into a persistent cache volume; the whole config is inlined in the compose file.

**Upstream:** [mostlygeek/llama-swap](https://github.com/mostlygeek/llama-swap) · [ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp)

## Variants

| File | What it adds |
|---|---|
| `docker-compose.yml` | base |
| `docker-compose.qwen-proxy.yml` | OpenResty sidecar that defaults `reasoning_effort` per request, the UI behind Authentik, the API without login and optionally under a secret path (see [Reasoning proxy](#reasoning-proxy)). `rp` is a different model here (see [Models](#models)) |

## Setup

1. The host needs the NVIDIA driver and the [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html); the stack reserves the GPU through it.
2. Copy `.env.example` to `.env` and fill in the required block (domain, API key).
3. Deploy the stack via Dockhand.
4. The first request to a model downloads it from Hugging Face into the model cache (egress network), e.g. ~21 GB for `moe`. Later loads and restarts use the cache. To pre-download, start the model once from the UI or `curl` `/v1/chat/completions`.
5. Open the domain: the UI asks for the API key (browser basic auth). API clients send `Authorization: Bearer <key>`; the model id is the config key or one of its aliases (endpoint `https://<domain>/v1/chat/completions`, same for SillyTavern & Co.; the `qwen-proxy` variant moves the API under `LLAMA_SWAP_API_PATH` — see [Reasoning proxy](#reasoning-proxy)).

## Models

The key under `models:` in the config is the model id in API requests; every entry also answers to its aliases.

| Id | Aliases | Model | Quant | Context | Purpose |
|---|---|---|---|---|---|
| `moe` | `qwen4-35b`, `qwen4` | Qwen4 35B A3B (MoE) | UD-IQ4_XS (~21 GB) | 192K | flagship, MTP drafts, engram table in RAM |
| `moe-xl` | `qwen4-xl` | Qwen4 35B A3B (MoE) | UD-Q4_K_XL (~25 GB) | 192K | test: 3 expert layers in RAM (`--n-cpu-moe 3`), slower decode than `moe` |
| `rp` | `magidonia-24b` | TheDrummer Magidonia 24B | Q5_K_M (~17 GB) | 32K | main roleplay model, no chat template |
| `translate` | `cydonia-24b` | TheDrummer Cydonia 24B | Q4_K_M (~14 GB) | 16K | translation endpoint, low temperature |
| `small` | `qwen3.5-4b` | Qwen3.5 4B | Q8_0 (~4.5 GB) | 16K | text model for [Paperless](../paperless/README.md#ai-suggestions-and-chat): suggestions (tool calls) and chat, thinking off |
| `ocr` | `glm-ocr` | GLM-OCR 0.9B | Q8_0 (~1.4 GB) | 8K | document OCR for Paperless ([variant ai-ocr](../paperless/README.md#ai-ocr-paperless-gpt)) |
| `embed` | `embeddinggemma` | EmbeddingGemma 300M | Q8_0 (~0.3 GB) | 2K | embeddings for the chat in [Paperless](../paperless/README.md#ai-suggestions-and-chat), multilingual |

The curated set covers chat/agent (`moe`), roleplay (`rp`) and translation (`translate`), plus three small models for Paperless (`small`, `ocr`, `embed`). To add a model, copy an entry in the config and redeploy.

**`rp` in the `qwen-proxy` variant:** TheDrummer Artemis 31B v1.2 (Q4_K_M, 32K context) instead of Magidonia, with the aliases `artemis-31b` and `rp-artemis`. `magidonia-24b` doesn't exist there, so clients that use it need the new id. The model thinks before it answers: it runs with `--jinja` and its chat template (`enable_thinking`), and `--reasoning-format deepseek` returns the thinking separately in `reasoning_content`, without a budget limit. These settings only apply to chat completion (`/v1/chat/completions`). In text completion mode SillyTavern builds the prompt itself, as with Magidonia.

### Paperless models

Paperless needs no big model: suggestions are one tool call on one document, chat answers come from a few matching text passages. `small`, `ocr` and `embed` run on the GPU, and the group `paperless` under `routing.router.settings.groups` loads them **together** (`swap: false`, roughly 10 GB of VRAM), so suggestions, chat and OCR never push each other out. `moe` fills the 3090 on its own (~20.5 GB weights + ~2 GB KV cache), so the group swaps with the big models as a whole (`exclusive: true`): the first Paperless request unloads `moe`, the next `moe` request unloads the Paperless models.

Every other model sits in llama-swap's default group, one at a time on the GPU. After 10 idle minutes (`ttl: 600`) the Paperless models unload again.

- **`small`** ([Qwen3.5 4B](https://huggingface.co/Qwen/Qwen3.5-4B)): strong tool calling for its size (TAU2-Bench 79.9, BFCL-V4 50.3), 201 languages. Thinking is off (`--reasoning-budget 0`), the official non-thinking sampling is set, and `--no-mmproj` skips its vision part.
- **`ocr`** ([GLM-OCR](https://huggingface.co/zai-org/GLM-OCR), #1 on OmniDocBench v1.5): reads whole pages, also crooked phone photos and faxes where Tesseract fails. Greedy decoding like upstream, and `--n-predict 4096` caps a page in case a bad scan makes it repeat itself. Test results and the comparison with other OCR models: [AI OCR in the paperless stack](../paperless/README.md#ai-ocr-paperless-gpt).
- **`embed`** ([EmbeddingGemma](https://huggingface.co/google/embeddinggemma-300m)): `/v1/embeddings`, trained on 100+ languages, so German questions find German documents (the Paperless default `all-MiniLM-L6-v2` is English-only).

## Notes

- **Login:** `apiKeys` in the config protects the UI and every API endpoint; `/health` stays open, so Uptime Kuma can monitor it. No Authentik variant needed.
- **Config:** inlined via `configs:` so the stack stays one file that Dockhand deploys as is. Add or change models there and redeploy; `LLAMA_SWAP_WATCH_CONFIG` is off because the file never changes inside the container.
- **Model cache:** host bind mount `/srv/models/hf → /cache` on llm-server, selected via `LLAMA_CACHE=/cache`. Deleting the directory removes all downloaded models. The stack joins `egress` only for these downloads.
- **Streaming:** `npm.proxy.advanced.config` disables buffering and raises the timeouts, so long streamed answers are not cut off (same as the SillyTavern stack).
- **Limits:** llama-server runs as a child process inside the container, so `mem_limit` covers it too — the Qwen4 engram table (~11.5 GB) stays in RAM. `mem_limit: 22g` leaves headroom on the 24 GiB host so Docker stops a runaway model before the host OOM killer fires. Adjust for your host RAM.
- **Idle unload:** `globalTTL: 1800` unloads a model after 30 minutes without requests; per-model `ttl` overrides it, so only one big model sits in VRAM at a time.
- **Image:** `unified-cuda` (CUDA 12) because the driver on llm-server is older than what `unified-cuda13` (CUDA 13, driver ≥ 580) requires. Both bundles the latest llama.cpp and follow it (`Updates: auto`), which is also what new model architectures need. The flags mirror a hand-tuned config on this hardware; if an update renames a flag, the affected model fails its healthcheck and the flag needs a quick fix.

## Parameters for Qwen MoE models on an RTX 3090 (24 GB)

Research December 2026 (Unsloth docs, community benchmarks, the tuned config this stack adopted):

- **Sampling, Qwen4 thinking mode (official):** `temperature 1.0, top_p 0.95, top_k 20, min_p 0.0, presence_penalty 0.0`, as used by the `moe` entry. Non-thinking chat would use `temperature 0.7, top_p 0.8, top_k 20`, `presence_penalty` 1.0–1.5 against repetition.
- **Thinking depth:** Qwen4's template takes a `reasoning_effort` kwarg (`low`/`high`/`xhigh`/`off`, default `high`). **Do not set `--reasoning-effort` server-side:** the template rejects `enable_thinking=false` combined with an explicit effort level (`HTTP 500, Conflicting thinking settings`), and clients like Qwen Code send `enable_thinking=false` for internal work such as context compression and summarization — a server-level effort level breaks those requests. Pass `reasoning_effort` per request where you want deeper thinking. `--reasoning-budget` stays at the default -1 (unlimited), so thinking is never cut short. Lower effort does not always finish agentic tasks faster — insufficient analysis causes retries.
- **Quantization:** MoE models with ~3B active parameters are the speed sweet spot on a 3090 — UD-Q4_K_XL/IQ4_XS quants of the 35B class fit fully into 24 GB with all layers on the GPU (`-ngl 99`, flash attention on).
- **Qwen4 engram table:** the 11.5 GB table never goes to the GPU — one benchmark measured a ~60× slowdown (IQ4_NL has no CUDA `GET_ROWS`, so the lookup runs on the CPU and copies the table over PCIe every forward pass). The `moe` entry pins it to system RAM with `-ot per_layer_token_embd=CPU` (~12 GB free RAM needed); Unsloth's default is lazy loading from disk, which is also VRAM-safe.
- **MTP speculative decoding:** built into every Qwen4 quant (`--spec-type draft-mtp --spec-draft-n-max 2`, kept in `moe`). Note: one 3090 benchmark measured it *slower* for Qwen4 (33–45 % draft acceptance) while it helped Qwen3.6 code generation (+21 %) — try both if decoding feels slow.
- **KV cache:** `--cache-type-k q8_0 --cache-type-v q8_0` for the long contexts (needs flash attention). One guide uses the fork-specific `--cache-type-v turbo4`/`q4_0`; stock llama.cpp has no `turbo4`.
- **Large models:** `--n-cpu-moe` keeps MoE experts in RAM when VRAM is tight; on a 3090 with the 35B class it is not needed.
- **Roleplay models:** the `rp*` entries of the base file run without `--jinja` — SillyTavern builds the prompt itself in text completion mode, so llama.cpp must not apply a chat template. The `qwen-proxy` variant is the exception: its `rp` uses the chat template for reasoning (see [Models](#models)). Sampling comes from the SillyTavern preset, not from the server.

Sources: [Unsloth Qwen4-35B-A3B-GGUF](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF) · [insiderllm – Qwen 4 35B-A3B on RTX 3090/3060](https://insiderllm.com/guides/qwen-4-35b-a3b-rtx-3090-3060/) · [RTX 3090 170 tok/s config reference](https://ic3bl3u-bit.github.io/ai-prompt-engineering-toolkit/blog/rtx-3090-170-tokens-per-second/) · [smeltcore – Qwen3-30B-A3B recipe](https://smeltcore.com/recipes/qwen3-30b-a3b-rtx-3090-ti/) · [jan.ai – Qwen3-30B-A3B settings](https://www.jan.ai/post/qwen3-settings)

## Reasoning proxy

The `qwen-proxy` variant puts an [OpenResty](https://github.com/openresty/openresty) sidecar in front of llama-swap so chat requests get `reasoning_effort: "xhigh"` by default — deeper thinking for normal use, without a server-side `--reasoning-effort` flag (which would break clients that send `enable_thinking=false`, see the note above). The Lua filter rewrites only the request JSON of `/v1/chat/completions` and `/v1/completions`:

- no `reasoning_effort` in the request → injects `xhigh`
- `enable_thinking: false` present → drops it (the conflict trigger), so the template falls back to its own default (`high`)
- a valid effort level (`xhigh`/`high`/`low`/`off`) → passes through unchanged

Everything else (`/health`, model loads, non-chat endpoints) goes through untouched. GLM-OCR (`ocr`) simply ignores the injected `reasoning_effort`. The proxy talks to the app over a per-stack `internal` network (alias `app-internal`), because `npm-proxy` has inter-container communication off. The proxy needs the capabilities `CHOWN`, `SETUID` and `SETGID` — the hardened base drops all caps, and the nginx master needs them to drop privileges to `nobody`.

### UI login and hidden API path

The variant splits UI and API on the one domain:

- **UI** (everything under `/`): behind Authentik forward auth (`npm.proxy.auth_request: "authentik"`), because the llama-swap UI has no login of its own. Requires the `authentik` variant of the npmplus stack.
- **API**: **no** Authentik login — a custom NPMplus location (`npm.proxy.location.0.*`) exempts the API path, and the llama-swap API key protects it.

`LLAMA_SWAP_API_PATH` (optional, default `v1`) controls where the API lives:

| Value | API URL | Client base URL |
|---|---|---|
| `v1` (default) | `https://<domain>/v1/chat/completions` | `https://<domain>/v1` — unchanged for existing clients |
| random, e.g. `openssl rand -hex 8` | `https://<domain>/<path>/v1/chat/completions` | `https://<domain>/<path>/v1` |

**Recommendation: set a random path.** With the default `v1` the API sits on the standard, well-known path that every scanner on the internet probes first. A random prefix keeps the endpoint unknown to anyone who did not read the `.env`: probes on the plain `/v1` hit the Authentik login instead of the API, and blind guesses only ever see 404s and login redirects — scanning activity CrowdSec picks up on the proxy. The API key still protects the endpoint in both modes, so the random path adds a second, unguessable barrier on top.

Uptime Kuma monitors `<LLAMA_SWAP_API_PATH>/health`, which is exempt from the login like the rest of the API path. The proxy strips the prefix again, so llama-swap only ever sees its normal `/v1/...` routes — with the default `v1` the standard routes pass through untouched.