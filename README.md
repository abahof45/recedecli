# Recede CLI

A stylish coding agent for your terminal, written only in POSIX shell. It brings free API model providers together, helps you get a key when one is needed, and lets the model read and write files, search your code, and run commands.

No TypeScript. No Node.js. No Python. The whole app is one `sh` script with `curl` for HTTP and `jq` for JSON.

```
  ◢ RECEDE  free models · one terminal
  ──────────────────────────────────────────────────

  provider  Kilo Gateway
  model     kilo-auto/free
  workspace /home/you/project
  tools     read · write · edit · search · shell

  › fix the failing test in app.sh
```

## What it does

- Shows a searchable picker of free providers and free chat models.
- Opens the provider's key page in your browser when a key is missing, then asks for the key and checks it.
- Keeps keys on your machine with file mode `600`, or reads them from environment variables.
- Streams replies in the terminal with a Cursor-style chat layout, colors, spinner, and tool status lines.
- Fits your terminal: menus, tables and help wrap or switch to a small layout, from 40 to 100 columns.
- Uses truecolor, 256 colors or 16 colors, whichever your terminal supports.
- Runs a coding agent with tools: `read_file`, `write_file`, `edit_file`, `list_files`, `search_files`, `run_command`.
- Asks before file writes, edits, and shell commands. Use `/yolo` or `--yolo` to auto-approve for a session.
- Works with models that support native function calling and models that do not. If native tools fail, it switches to text tool blocks.
- Has install and uninstall shell scripts and a `--doctor` check.

## Requirements

- A POSIX shell (`sh`; `dash` and `bash` both work)
- `curl`
- `jq`
- `base64`, `awk`, `sed`, `grep`, `find` (standard on Linux and macOS)
- `stty` for interactive menus and hidden key input (standard on terminals)
- `xdg-open`, `open`, `wslview`, or `gio` to open a browser (optional; the key link is always printed too)
- `timeout` (optional; used to cap shell commands)

## Install

```sh
cd recede-cli
sh install.sh
```

This copies `recede` to `~/.local/bin/recede` and adds that folder to your PATH when needed. No root access and no build step.

To install somewhere else:

```sh
RECEDE_INSTALL_DIR="$HOME/bin" sh install.sh
```

Open a new terminal (or run `export PATH="$HOME/.local/bin:$PATH"`), then start it:

```sh
recede
```

## Uninstall

```sh
sh uninstall.sh
```

This removes the `recede` command and the PATH line added by `install.sh`. Saved keys and config stay in `~/.config/recede`.

Remove those too:

```sh
sh uninstall.sh --purge
```

If you installed to a custom folder, pass the same folder:

```sh
RECEDE_INSTALL_DIR="$HOME/bin" sh uninstall.sh
```

## Quick start

1. Run `recede`.
2. Pick a provider. Providers that need a key open their key page in your browser. Paste the key at the hidden prompt; Recede checks it before saving.
3. Pick a free model.
4. Ask for something:

```
› explain what this project does
› add a --verbose flag to run.sh and test it
› find where the timeout is set
```

On first run, there is also a keyless path if you want to try without an account: pick **Kilo Gateway**, **OVHcloud AI Endpoints**, **LLM7.io**, or **AI Horde**. Pick a local provider if you already run Ollama, LM Studio, or `llama-server`.

## Free providers included

Free offers change often. These were checked against provider docs and live APIs in December 2026. The CLI fetches the live model list from each provider where possible and filters for free chat models. When a live list is not possible, it falls back to the built-in list shown below.

| Provider | ID | Type | What is free | Key |
| --- | --- | --- | --- | --- |
| Google Gemini | `gemini` | Free tier | Free tier on selected Gemini Flash and Gemma models | Required: https://aistudio.google.com/apikey |
| OpenRouter | `openrouter` | Free models | Models ending in `:free`; about 20 req/min, 50/day (1,000/day after a one-time $10 credit purchase) | Required: https://openrouter.ai/settings/keys |
| Groq | `groq` | Free tier | Free plan on open chat models; limits per model (about 30 req/min, 1,000/day) | Required: https://console.groq.com/keys |
| Cerebras | `cerebras` | Trial credits | Free trial credits (about $5 for 30 days); a card may be required | Required: https://cloud.cerebras.ai/ |
| Cohere | `cohere` | Trial key | Trial keys: about 20 req/min, 1,000 calls/month, evaluation use | Required: https://dashboard.cohere.com/api-keys |
| Z.AI | `zai` | Free models | GLM Flash models (for example GLM-4.7-Flash) | Required: https://z.ai/manage-apikey/apikey-list |
| NVIDIA NIM | `nvidia` | Free tier | Free prototyping access to open models; trial rate limits | Required: https://build.nvidia.com/settings/api-keys |
| SambaNova Cloud | `sambanova` | Free tier | About 20 req/min, 20 req/day, 200K tokens/day per model | Required: https://cloud.sambanova.ai/apis |
| Cloudflare Workers AI | `cloudflare` | Free tier | 10,000 Neurons/day; some models need a paid plan | Required: API token + account ID |
| Requesty | `requesty` | Free tier | Free models at $0/token; about 200 req/day, 20 req/min | Required: https://app.requesty.ai/api-keys |
| Typhoon | `typhoon` | Free tier | Free research showcase API for Typhoon models | Required: https://playground.opentyphoon.ai/ |
| Kilo Gateway | `kilo` | Keyless | Free models and `kilo-auto/free`; about 200 req/hour per IP without an account | No key needed |
| OVHcloud AI Endpoints | `ovh` | Keyless | Anonymous sandbox: about 2 req/min per IP per model | No key needed |
| LLM7.io | `llm7` | Keyless | Keyless `default`, `fast`, and `pro` auto-routers | No key needed |
| AI Horde | `aihorde` | Keyless | Community-run models with the public anonymous key | No key needed |
| Ollama | `ollama` | Local | Models on your computer at `http://127.0.0.1:11434/v1` | No key |
| LM Studio | `lmstudio` | Local | Local server at `http://127.0.0.1:1234/v1` | No key |
| llama.cpp | `llamacpp` | Local | Local `llama-server` at `http://127.0.0.1:8080/v1` | No key |
| Custom endpoint | `custom-*` | Custom | Any OpenAI-compatible endpoint you add | Optional |

Cloudflare needs one more value: your account ID. Recede asks for it and saves it with `recede --login cloudflare` or during onboarding. You can also set `CLOUDFLARE_ACCOUNT_ID`.

### Providers left out on purpose

These appeared in older free-API lists but no longer have free API access as of December 2026:

- **GitHub Models** — fully retired on 30 July 2026 (playground, catalog, and inference API).
- **Mistral La Plateforme** — no free API tier; billing activation is needed.
- **Hugging Face Inference Providers** — free credits removed; paid credits only.

There are many smaller or regional free offers. Use **Custom OpenAI-compatible endpoint** in the provider picker to add any endpoint not listed. You can save more than one custom endpoint. Each gets an ID such as `custom-my-api`.

### Free limits matter

Free tiers have rate limits, daily caps, and data policies. Some free routes log prompts or use them for training. Do not send secrets or private data unless you accept the provider's terms. Limits in this table are approximate summaries. Check each provider's page before relying on it.

## Keys and login

When a provider needs a key and none is found, Recede:

1. Shows the provider's notes and key page.
2. Opens the key page in your browser (`xdg-open`, `open`, `wslview`, or `gio open`). If no browser opener is found, the link stays on screen.
3. Asks for the key with hidden input.
4. Checks the key against the provider's model list.
5. Saves the key in `~/.config/recede/config.json` with mode `600`.

Useful commands:

```sh
recede --login openrouter     # add or replace a key for one provider
recede --login                # run provider, key and model setup
recede --logout               # remove the saved key for the current provider
recede --logout openrouter    # remove one provider's saved key
recede --logout all           # remove all saved keys
recede --config               # show config path and provider names, never key values
```

Environment variables take priority over saved keys. Use them if you do not want a key on disk:

```sh
export OPENROUTER_API_KEY="..."
export GROQ_API_KEY="..."
export GEMINI_API_KEY="..."   # GOOGLE_API_KEY also works
```

Full list of environment variables:

| Provider | Key variable(s) | Extra variable |
| --- | --- | --- |
| Gemini | `GEMINI_API_KEY`, `GOOGLE_API_KEY` | |
| OpenRouter | `OPENROUTER_API_KEY` | |
| Groq | `GROQ_API_KEY` | |
| Cerebras | `CEREBRAS_API_KEY` | |
| Cohere | `COHERE_API_KEY` | |
| Z.AI | `ZAI_API_KEY`, `Z_AI_API_KEY` | |
| NVIDIA NIM | `NVIDIA_API_KEY`, `NVIDIA_NIM_API_KEY` | |
| SambaNova | `SAMBANOVA_API_KEY` | |
| Cloudflare | `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_API_KEY` | `CLOUDFLARE_ACCOUNT_ID` |
| Requesty | `REQUESTY_API_KEY` | |
| Typhoon | `TYPHOON_API_KEY` | |
| Kilo (optional) | `KILO_API_KEY` | |
| OVHcloud (optional) | `OVH_AI_ENDPOINTS_KEY`, `OVH_AI_ENDPOINTS_ACCESS_TOKEN` | |
| LLM7 (optional) | `LLM7_API_KEY` | |
| AI Horde (optional) | `AI_HORDE_API_KEY` | |
| Custom endpoint | `RECEDE_<CUSTOM-ID>_API_KEY` (for example `RECEDE_CUSTOM_MY_API_API_KEY`) | |

`--logout` does not change environment variables.

## Usage

### Interactive chat

```sh
recede
recede --cwd ~/projects/my-app
recede --provider kilo --model kilo-auto/free
```

Inside chat:

| Command | Action |
| --- | --- |
| `/model [id]` | Pick or set a model |
| `/provider [id]` | Pick or set a provider and run its setup |
| `/login [id]` | Add or replace an API key |
| `/keys` | Show providers, key status, and free notes |
| `/logout [id\|all]` | Remove saved key(s) |
| `/clear`, `/new` | Start a new chat with the same model |
| `/tools` | Show agent tools and approval mode |
| `/yolo` | Toggle auto-approval for writes and commands |
| `/verbose` | Toggle more command output |
| `/status` | Show provider, model, workspace, tool mode |
| `/cwd` | Show the workspace folder |
| `/help` | Show commands |
| `/exit`, `/quit` | Quit |

While a reply is streaming, press `Ctrl+C` to stop it. At an empty prompt, `Ctrl+C` exits.

### One-shot mode

```sh
recede -p "summarize README.md"
recede --provider kilo --model kilo-auto/free -p "reply with pong"
recede --yolo -p "fix the typo in hello.txt and run the tests"
```

In one-shot mode, assistant text goes to stdout and status, tool lines, and errors go to stderr. Writes, edits, and commands are blocked unless you pass `--yolo`; read-only tools work without it.

### Other commands

```sh
recede --list-providers
recede --models openrouter
recede --models                 # current provider
recede --doctor
recede --help
recede --version
```

## Agent tools

| Tool | What it does | Approval |
| --- | --- | --- |
| `read_file` | Read a file with line numbers; optional `start_line` and `end_line` | No |
| `write_file` | Create or replace a file; makes parent folders | Yes |
| `edit_file` | Replace exact text; errors if missing or ambiguous; optional `replace_all` | Yes |
| `list_files` | List workspace files up to a depth; skips `.git`, `node_modules`, `dist`, caches | No |
| `search_files` | Regex search; optional folder and file glob; returns `path:line:text` | No |
| `run_command` | Run a non-interactive shell command in the workspace; timeout 1–600s (default 120s) | Yes |

Approval prompt:

```
  ╭─ run_command ──────────────────────────────────────────
  │ $ npm test
  ╰────────────────────────────────────────────────────────
  Allow? [y] once · [n] no · [a] always ›
```

- `y` allows this call once.
- `n` or Enter denies it. The model sees the denial and can continue.
- `a` allows all writes, edits, and commands for the rest of the session.

Safety rules:

- All file paths are resolved inside the workspace root. Paths outside it are rejected.
- Commands run in the workspace root without a terminal; interactive commands will not work.
- Tools are run by the model, so review approval previews before accepting. Free models can make mistakes.
- `--yolo` or `/yolo` removes approval prompts. Use it only when you trust the request and the workspace.

### Native tools and text tool mode

Most providers support OpenAI-style function calling. Recede sends tool definitions and handles streaming tool-call deltas.

Some free models do not support function calling, or a provider may reject it. In that case Recede switches to text tool mode: the model writes blocks like this, and Recede runs them:

```
<tool_call>
{"name":"read_file","arguments":{"path":"README.md"}}
</tool_call>
```

LLM7 always uses text tool mode. If a provider returns an error about tools, Recede switches automatically and retries the request.

## Config and files

| Path | Purpose |
| --- | --- |
| `~/.config/recede/config.json` | Default provider, model, saved keys, saved model per provider, custom endpoints |
| `$RECEDE_CONFIG_DIR` | Override the config folder (useful for testing or separate profiles) |
| `$XDG_CONFIG_HOME/recede` | Config folder when `XDG_CONFIG_HOME` is set |
| `$TMPDIR/recede.XXXXXX` | Temporary request, response, and SSE files; removed on exit |

Config file permissions are `600`. Request bodies and SSE streams are written to a private temp folder (`700`) during a request because the shell app builds and parses JSON with `jq`. The temp folder is removed on exit.

`RECEDE_KEEP_TMP=1` keeps the temp folder for debugging and prints its path to stderr. Do not share that folder because it contains prompts and responses.

No chat history is saved to disk. The conversation lives in the temp folder for the current session only.

## How it works

- `recede` is a single POSIX shell script.
- `curl` sends model-list requests and streams chat completions (`stream: true`).
- An SSE pipeline (`tr` → `sed` → `jq`) turns events into text chunks and tool-call deltas.
- Text chunks are base64-wrapped between pipeline stages so newlines and special characters pass safely, then decoded to the terminal.
- Tool results, conversation messages, and request bodies are kept as JSON in the temp folder and updated with `jq`.
- Models are discovered from each provider's `/models` endpoint and filtered to chat models. Free filters use price fields, `:free` IDs, or provider rules.
- If the live model list fails and a built-in list exists, Recede shows a warning and uses the built-in list. Key errors (HTTP 401/403, or a 400 that says the key is invalid) are not hidden by a fallback.

## Tested and known limits

- Live tested in this workspace against keyless providers: model discovery for Kilo Gateway, OVHcloud, and OpenRouter, plus chat and tool calls through Kilo Gateway (`kilo-auto/free`) for read, write, edit, and command tools.
- LLM7 keyless access hit its free daily token limit during testing; the 429 error is shown clearly. Text tool mode was verified with a local mock OpenAI-compatible server.
- Interactive menus, live model filtering, hidden key input, key rejection and retry, browser opening (with a stub browser), approval deny/allow, and a blocked non-interactive write were tested in a pseudo-terminal against a local mock OpenAI-compatible server.
- CLI checks passed for `--config`, `--models <provider>`, `--doctor`, `--logout`, `--list-providers`, and `--login`. Saved config files were mode `600`, and secrets were not echoed.
- No Windows native terminal support is built in. WSL works if `wslview` or `xdg-open` is available.
- A single reply is capped at 24 agent steps.
- Context length is not automatically compacted. Use `/clear` if a provider says the conversation is too long.
- Free provider lists and limits change. Run `recede --doctor` and check provider pages if a model stops working.

## Development

The app has no build step and no dependencies to install beyond `curl` and `jq`.

```sh
sh -n recede          # syntax check
sh recede --help
RECEDE_CONFIG_DIR=/tmp/recede-test sh recede --list-providers
```

To test without touching your real config, set `RECEDE_CONFIG_DIR` to a temp folder.

## License

Use and modify freely inside your own projects.
