# fbmcp-docker

Linux Docker orchestration for the full fbmcp stack:

- **postgres**: PostgreSQL 17 (`postgres:17`)
- **keycloak**: Keycloak 26.4 in production mode, its data in PostgreSQL, with an `fbmcp` realm imported on first start (`fbmcp-c`, `fbmcp-portal`, `fbmcp-mcp`, `fbmcp-mcp-client`, `fbmcp-admin`, `fbmcp-assist`, demo users)
- **fbmcp-c**: ASP.NET Core 10 API
- **daph**: Angular 22 portal served via nginx
- **fbmcp-query**: the MCP server beside fbmcp-c ([fbmcp-ai/mcp/fbmcp-query](../fbmcp-ai/mcp/fbmcp-query))
- **fbmcp-admin**: the MCP server that configures the portal ([fbmcp-ai/mcp/fbmcp-admin](../fbmcp-ai/mcp/fbmcp-admin))
- **fbmcp-assist**: the backend of daph's AI mode ([fbmcp-ai/assist/fbmcp-assist](../fbmcp-ai/assist/fbmcp-assist))
- **fbmcp-w**: NativeAOT Linux agent compiled with native `fbme`, `fbmp`, and `fbmdr` shared libraries

Works on both **macOS (Apple Silicon `linux/arm64`)** and **Windows (`linux/amd64`)** with Docker Desktop / Docker Engine.

This README builds the stack from the source repositories. To run a released version instead, download
`fbmcp-docker-X.Y.Z-compose.tar.gz` from this repository's GitHub releases and follow its README ([INSTALL.md](INSTALL.md)).

| File | What it is |
|---|---|
| [CONFIGURATION.md](CONFIGURATION.md) | Every setting of every component, for people and AI agents. |
| [components.json](components.json) | The release tags of the repositories that make up one fbmcp version. |

## Architecture

See [docs/architecture.md](docs/architecture.md): the services, how the images are built, start-up, the Keycloak realm and the release pipeline, with diagrams.

## Prerequisites

All repositories checked out side by side under the same parent directory:

```text
<parent>/
  fbme/
  fbmp/
  fbmdr/
  fbmcp-w/
  fbmcp-c/
  daph/
  fbmcp-ai/
  fbmcp-docker/
```

## Quick start

```sh
cd fbmcp-docker
docker compose up --build
```

Optional: copy `.env.example` to `.env` to customize ports or credentials.

## Endpoints

| Service | URL | Notes |
|---|---|---|
| Portal (`daph`) | http://localhost:4200 | Sign in via Keycloak |
| API (`fbmcp-c`) | http://localhost:5080 | Health: `/health/ready` |
| MCP (`fbmcp-query`) | http://localhost:5090/mcp | Sign in with client `fbmcp-mcp-client` |
| MCP (`fbmcp-admin`) | http://localhost:5110/mcp | Configures the portal. Sign in with client `fbmcp-mcp-client` |
| AI mode (`fbmcp-assist`) | http://localhost:5100 | Called by daph; needs a model (below) |
| Keycloak | http://localhost:8080 | Admin console: `admin` / `admin` |
| PostgreSQL | `localhost:5432` | `fbmcpc` / `fbmcpc`, db `fbmcpc` |

These are the defaults. On a server, set the public URLs (`DAPH_URL`, `KEYCLOAK_URL`, …) in `.env`; for HTTPS, start
with `--profile proxy`, which adds a Caddy reverse proxy. See [INSTALL.md](INSTALL.md#6-running-on-a-server).

## AI mode

AI mode is off until a model is set up. fbmcp-assist does not run one: it calls a model server.

An admin can also choose the model in daph, under Settings > AI model. That choice is kept in the `assist_data` volume and wins over the `LLM_*` variables below. Remove the volume to go back to them.

An admin can switch AI mode off there too. That stops running answers, closes the connections to the model, wipes the
saved API key, and stays off after a restart: the `LLM_*` variables and `ANTHROPIC_API_KEY` are then ignored until an
admin switches AI mode on again with a model and key.

- **Local.** Start an OpenAI-compatible server on the Docker host at port 8081, for example llama.cpp:
  `llama-server -m model.gguf --jinja --port 8081 --host 0.0.0.0`. `--jinja` turns on tool calls. Use an instruct model
  with tool calls, 7B or larger. Set `LLM_BASE_URL=http://host.docker.internal:8081/v1` (Ollama:
  `http://host.docker.internal:11434/v1`) and `LLM_MODEL` to the model name the server knows.
- **Ollama.** Ollama's OpenAI API uses a short context (4096 tokens) unless the model says otherwise, and the tool
  list alone is longer. Make a copy of the model with a larger context, then point `.env` at it:

  ```sh
  printf 'FROM ministral-3:14b\nPARAMETER num_ctx 16384\nPARAMETER temperature 0.15\nPARAMETER repeat_penalty 1.1\n' > Modelfile
  ollama create ministral-3-14b-assist -f Modelfile
  ```

  ```sh
  LLM_BASE_URL=http://host.docker.internal:11434/v1
  LLM_MODEL=ministral-3-14b-assist
  ```

  On an Apple M4 with 24 GB, `ministral-3:14b` answered in 20–60 s and read its numbers from the tools.
  `deepseek-r1:14b` did not call tools. Gemma 4 12B in LM Studio was correct but often over the 3-minute limit.
- **LM Studio.** Load the model with a context of 16k or more (`lms load <model> --context-length 16384`), then use
  `LLM_BASE_URL=http://host.docker.internal:1234/v1` and the model's id as `LLM_MODEL`.
- **Claude.** Set `LLM_PROVIDER=anthropic` and `ANTHROPIC_API_KEY`. Questions and data that the tools read then go to
  Anthropic; daph shows this to the user.

Without a model, the portal works as before, without Ask and the chat.

## Branding

The portal and its sign-in page share one brand. Without one, both look like daph.
Set the brand in `.env` (see `.env.example`), then restart the two containers:

```sh
docker compose up -d keycloak daph
```

| Setting | Meaning |
|---|---|
| `BRAND_NAME` | The portal's name, in place of "daph": the portal's top bar and tab, and the sign-in page's header and tab ("Sign in to Acme Ops"). |
| `BRAND_LOGO` | A file in `./brand` that replaces daph's chip mark. Without `BRAND_NAME`, the logo is shown alone. |
| `BRAND_LOGO_DARK` | The logo for the dark theme, a file in `./brand`. |
| `BRAND_FAVICON` | The browser tab icon, a file in `./brand`. |
| `BRAND_ACCENT` | The highlight color, black by default: primary buttons (Sign in), picked toggles, progress bars. |
| `BRAND_ACCENT_DARK` | The highlight color in the dark theme. Without it, `BRAND_ACCENT` is used. |
| `BRAND_FONT_FAMILY` | The interface font, in place of Outfit. |
| `BRAND_FONT_CSS` | A stylesheet that declares the font, such as a Google Fonts link. |
| `BRAND_FONT_FILE` | Or a font file in `./brand` (`.woff2` is best). |

How it works:

- daph's container writes these settings into the `brand` section of its `config.json` at start (`daph/entrypoint.sh`). The portal side is described in [daph/docs/features/branding.md](../daph/docs/features/branding.md).
- Keycloak's container installs the `daph` login theme from `keycloak/theme/daph` at start, and writes the brand into it (`keycloak/entrypoint.sh`). The realm uses it through `"loginTheme": "daph"` in `keycloak/fbmcp-realm.json`.
- Nothing is rebuilt. A restart picks up a new brand.

## Licenses

`./licenses` is mounted read-only at `/licenses` in fbmcp-c, fbmcp-w and daph. It holds real demo licenses for all six products (customer "Demo"), which expire on 2027-03-31. Each release bundle gets its own demo licenses instead, issued by the release and valid for 90 days. Every image accepts only real licenses; no build trusts fbmcp-l's test keys. For a real installation, replace the files with the licenses you were issued. See [licenses/README.md](licenses/README.md).

Without a usable fbmcp-c license, `/health/ready` answers 503 and the other services wait for it.

## Demo users (realm `fbmcp`)

| Username | Password | Roles |
|---|---|---|
| `admin` | `admin` | `admin`, `operator`, `viewer` |
| `operator` | `operator` | `operator`, `viewer` |
| `viewer` | `viewer` | `viewer` |

## Input archives

Place `.zip` or `.cab` archives in `./input/` — it is mounted into `fbmcp-w` at `/data/input` (which is configured in `runtime.allowedInputRoots`).

## Resetting state

```sh
docker compose down -v
```
