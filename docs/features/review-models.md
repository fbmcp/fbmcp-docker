# Review Models

Two model servers read guests' reviews for `fbmcp-crud-real-estate`. They start only with the profile `reviews`.

| Service | Work | Model in the image | Memory limit |
| :--- | :--- | :--- | :--- |
| `reviews-sort` | Finds the subjects, good or bad, and dangers | Qwen3.5-4B, Q4_K_M (3.0 GB) | `REVIEW_SORT_MEMORY` (`5g`) |
| `reviews-reply` | Suggests replies and translates into English | Gemma 4 E4B it, Q4_K_M (5.3 GB) | `REVIEW_REPLY_MEMORY` (`8g`) |

Both run `llama-server` on the processor only. Each works on one review at a time with 8192 tokens of context, on `REVIEW_MODEL_THREADS` threads and at most `REVIEW_MODEL_CPUS` CPUs. The model is read into memory at the start, which takes one to two minutes.

## Switch On

1. Set in `.env`:

```bash
REVIEW_SORT_URL=http://reviews-sort:8080
REVIEW_REPLY_URL=http://reviews-reply:8080
CHANNEX_REVIEWS=true
```

2. Start the application again with the profile `reviews`. Docker downloads the images, about 9 GB together:

```bash
docker compose --profile proxy --profile reviews up -d
```

Use both profiles in every later command too. `COMPOSE_PROFILES=proxy,reviews` in `.env` does the same for commands without `--profile`; a command with `--profile` ignores it.

`CHANNEX_REVIEWS=true` needs `CHANNEX_API_KEY`. It switches on Channex's reviews app for every house with a connected platform account, which Channex may charge for. Reviews appear for those houses only.

While a model server is down, reviews still show, and they are sorted when it is back.

## Server Without Internet

On a computer with internet, in the folder of the compose file, save the images for the server's processor (`amd64` or `arm64`):

```bash
./scripts/save-review-models.sh amd64
```

Copy the two files to the server and load each one:

```bash
docker load -i fbmcp-reviews-sort-1.0.0-linux-amd64.tar
```

## Isolation

- The servers are only on the network `models` (`internal: true`), with `fbmcp-crud-real-estate`. They have no way to the internet and publish no port, so they have no password.
- They run as user `65534` without capabilities, on a read-only file system.

## Images and Versions

`fbmcp-reviews/Dockerfile` builds `fbmcp-reviews-sort` and `fbmcp-reviews-reply`. Each model file comes from one fixed revision on Hugging Face, and the build stops when its SHA-256 differs. The licenses of the models are in `/licenses` in the images.

The images have their own version, `reviewModels` in `components.json` and `REVIEW_MODELS_VERSION` in `docker-compose.yml`. `.github/workflows/review-models.yml` builds them when a tag `review-models-vX.Y.Z` is pushed:

1. The tag must equal `reviewModels`, and the version must not be in the registry yet.
2. `scripts/check-review-model.sh` starts each image without a network and asks it one question.
3. The images are pushed for `linux/amd64` and `linux/arm64`.

`release.yml` stops when the images of `reviewModels` are not in the registry. GitHub release files must be smaller than 2 GiB, so the models are not in the image archives.

To build them from files that are on this computer, name each folder that holds a `model.gguf`. The SHA-256 is not checked then:

```bash
docker buildx build --target sort --build-context sort-file=/path/to/folder -t ghcr.io/fbmcp/fbmcp-reviews-sort:1.0.0 fbmcp-reviews
```
