# llama-swap

Local LLM server: runs GGUF models with llama.cpp on the GPU and switches between them on demand. OpenAI-compatible API plus a web UI. Models download from Hugging Face on first use into a persistent cache volume; the whole config is inlined in the compose file.

**Upstream:** [mostlygeek/llama-swap](https://github.com/mostlygeek/llama-swap) · [ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp)

## Setup

1. The host needs the NVIDIA driver and the [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html); the stack reserves the GPU through it.
2. Copy `.env.example` to `.env` and fill in the required block (domain, API key).
3. Deploy the stack via Dockhand.
4. The first request to a model downloads it from Hugging Face into the `app-cache` volume (egress network), e.g. ~20 GB for `chat`, ~50 GB for `coder`. Later loads and restarts use the cache. To pre-download, start the model once from the UI or `curl` `/v1/chat/completions`.
5. Open the domain: the UI asks for the API key (browser basic auth). API clients send `Authorization: Bearer <key>`; the model id is the config key or one of its aliases (endpoint `https://<domain>/v1/chat/completions`, same for SillyTavern & Co.).

## Models

The key under `models:` in the config is the model id in API requests; every entry also answers to its aliases.

| Id | Aliases | Model | Quant | Context | Purpose |
|---|---|---|---|---|---|
| `coder` | `qwen3-coder-next` | Qwen3 Coder Next (80B MoE) | UD-Q4_K_XL (~50 GB) | 64K | coding, experts partly in RAM (`--n-cpu-moe 32`) |
| `chat` | `qwen3.6-35b` | Qwen3.6 35B A3B (MoE) | UD-Q4_K_XL | 32K | everyday chat |
| `fast` | `qwen3-8b` | Qwen3 8B | Q4_K_M (~5 GB) | 16K | quick tasks, translation-ish work |
| `reasoning` | `qwen3.8-27b`, `qwen3.8` | Qwen3.8 27B (dense) | UD-Q4_K_XL | 192K | deep thinking (`enable_thinking`) |
| `moe` | `qwen4-35b`, `qwen4` | Qwen4 35B A3B (MoE) | UD-IQ4_XS (~21 GB) | 192K | flagship, MTP drafts, engram table in RAM |
| `rp` | `magidonia-24b` | TheDrummer Magidonia 24B | Q5_K_M (~17 GB) | 32K | main roleplay model, no chat template |
| `rp-fast` | `rocinante-xl-16b` | TheDrummer Rocinante XL 16B | Q6_K (~13 GB) | 64K | roleplay, long chats |
| `translate` | `cydonia-24b` | TheDrummer Cydonia 24B | Q4_K_M (~14 GB) | 16K | translation endpoint, low temperature |

Optional models (commented out in the config): `rp-cydonia` (Cydonia Q5_K_M as roleplay), `rp-artemis` (Artemis 31B reasoning RP), `moe-haertetest` (Qwen3 235B A22B with NVMe paging, 128K and 196K variants).

## Notes

- **Login:** `apiKeys` in the config protects the UI and every API endpoint; `/health` stays open, so Uptime Kuma can monitor it. No Authentik variant needed.
- **Config:** inlined via `configs:` so the stack stays one file that Dockhand deploys as is. Add or change models there and redeploy; `LLAMA_SWAP_WATCH_CONFIG` is off because the file never changes inside the container.
- **Model cache:** named volume `app-cache` at `/root/.cache/huggingface`. Deleting it removes all downloaded models. The stack joins `egress` only for these downloads.
- **Streaming:** `npm.proxy.advanced.config` disables buffering and raises the timeouts, so long streamed answers are not cut off (same as the SillyTavern stack).
- **Limits:** llama-server runs as a child process inside the container, so `mem_limit` (48g) covers it too — CPU-offload models like `coder` keep tens of GB in RAM. Adjust for your host RAM.
- **Idle unload:** `globalTTL: 1800` unloads a model after 30 minutes without requests; per-model `ttl` overrides it, so only one big model sits in VRAM at a time.
- **Image:** `unified-cuda13` (CUDA 13, driver ≥ 580) supports the RTX 3090; with an older driver switch the tag to `unified-cuda` (CUDA 12). The image bundles the latest llama.cpp and follows it (`Updates: auto`), which is also what new model architectures need. The flags mirror a hand-tuned config on this hardware; if an update renames a flag, the affected model fails its healthcheck and the flag needs a quick fix.

## Parameters for Qwen MoE models on an RTX 3090 (24 GB)

Research December 2026 (Unsloth docs, community benchmarks, the tuned config this stack adopted):

- **Sampling, Qwen4/Qwen3 thinking mode (official):** `temperature 1.0, top_p 0.95, top_k 20, min_p 0.0, presence_penalty 0.0`. Non-thinking chat: `temperature 0.7, top_p 0.8, top_k 20`, `presence_penalty` 1.0–1.5 against repetition. The `reasoning` entry uses the Qwen3-family thinking values (0.6/0.95/20), the `chat` entry the non-thinking ones.
- **Quantization:** MoE models with ~3B active parameters are the speed sweet spot on a 3090 — UD-Q4_K_XL/IQ4_XS quants of the 35B class fit fully into 24 GB with all layers on the GPU (`-ngl 99`, flash attention on).
- **Qwen4 engram table:** the 11.5 GB table never goes to the GPU — one benchmark measured a ~60× slowdown (IQ4_NL has no CUDA `GET_ROWS`, so the lookup runs on the CPU and copies the table over PCIe every forward pass). The `moe` entry pins it to system RAM with `-ot per_layer_token_embd=CPU` (~12 GB free RAM needed); Unsloth's default is lazy loading from disk, which is also VRAM-safe.
- **MTP speculative decoding:** built into every Qwen4 quant (`--spec-type draft-mtp --spec-draft-n-max 2`, kept in `moe`). Note: one 3090 benchmark measured it *slower* for Qwen4 (33–45 % draft acceptance) while it helped Qwen3.6 code generation (+21 %) — try both if decoding feels slow.
- **KV cache:** `--cache-type-k q8_0 --cache-type-v q8_0` for the long contexts (needs flash attention). One guide uses the fork-specific `--cache-type-v turbo4`/`q4_0`; stock llama.cpp has no `turbo4`.
- **Large models:** `--n-cpu-moe` keeps MoE experts in RAM when VRAM is tight (`coder`: 32 of the layers, `moe-haertetest`: 89–91); on a 3090 with the 35B class it is not needed.
- **Roleplay models:** the `rp*` entries run without `--jinja` — SillyTavern builds the prompt itself in text completion mode, so llama.cpp must not apply a chat template. Sampling comes from the SillyTavern preset, not from the server.

Sources: [Unsloth Qwen4-35B-A3B-GGUF](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF) · [insiderllm – Qwen 4 35B-A3B on RTX 3090/3060](https://insiderllm.com/guides/qwen-4-35b-a3b-rtx-3090-3060/) · [RTX 3090 170 tok/s config reference](https://ic3bl3u-bit.github.io/ai-prompt-engineering-toolkit/blog/rtx-3090-170-tokens-per-second/) · [smeltcore – Qwen3-30B-A3B recipe](https://smeltcore.com/recipes/qwen3-30b-a3b-rtx-3090-ti/) · [jan.ai – Qwen3-30B-A3B settings](https://www.jan.ai/post/qwen3-settings)