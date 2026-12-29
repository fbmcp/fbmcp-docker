# Copyright (c) 2026 Ioannis Brant-Ioannidis
# SPDX-License-Identifier: MIT
#
# The two models that read guests' reviews, each with its server (llama-server) in one image: target "sort" and
# target "reply". A model file is taken from one fixed revision, and the build stops if its SHA-256 is another one.
# To build from files that are here already, replace a file's stage: --build-context sort-file=<folder with model.gguf>.

# The file is the same for every processor, so it is fetched and stored once.
FROM --platform=$BUILDPLATFORM scratch AS sort-file
ADD --chmod=444 --checksum=sha256:217002fa8008ef4fc6d548353a3aebef055a96e6ff8e0e2c0953ef8254a89c14 \
    https://huggingface.co/ggml-org/Qwen3.5-4B-GGUF/resolve/8d43d974efc48399cb58957ad49c8b26bf5a109c/Qwen3.5-4B-Q4_K_M.gguf /model.gguf

FROM --platform=$BUILDPLATFORM scratch AS reply-file
ADD --chmod=444 --checksum=sha256:d264fb541e1fd4cb67ff710664cef60a50aaa8ab6f7acdf2bf5c76911dbd5b76 \
    https://huggingface.co/lmstudio-community/gemma-4-E4B-it-GGUF/resolve/38c9137c10f36b466816b14912d5a9f5e5bd3ccd/gemma-4-E4B-it-Q4_K_M.gguf /model.gguf

FROM ghcr.io/ggml-org/llama.cpp:server-v1.2.0@sha256:e3f7294ef852457f7eaebcd34bf021e26a5d3433d5f8f01183787debd3e109ca AS server
COPY NOTICE.txt LICENSE-APACHE-2.0.txt /licenses/
# nobody: the server needs no rights of its own.
USER 65534:65534
ENV HOME=/tmp LLAMA_ARG_HOST=0.0.0.0 LLAMA_ARG_PORT=8080
EXPOSE 8080
# One review at a time (-np 1). 8192 tokens hold the longest review with its question and answer. The whole model is
# read into memory at the start (--load-mode none), so no answer waits for the disk.
CMD ["-m", "/model.gguf", "-c", "8192", "-np", "1", "--reasoning-budget", "0", "--no-webui", "--offline", "--load-mode", "none"]

FROM server AS sort
COPY --link --from=sort-file /model.gguf /model.gguf

FROM server AS reply
COPY --link --from=reply-file /model.gguf /model.gguf
