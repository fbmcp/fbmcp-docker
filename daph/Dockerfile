# syntax=docker/dockerfile:1.10
# Copyright (c) 2026 Ioannis Brant-Ioannidis
# SPDX-License-Identifier: MIT
#
# Multi-arch Linux build for daph (Angular portal served by nginx).

FROM node:26-slim@sha256:0266f6c9d930c7e62881a56f737231ea23fc02b0e96703da0784a09032f71389 AS build
WORKDIR /src
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
# The signing key comes from the build secrets integrity_signing_key and integrity_key_id (docker-compose.yml),
# so it is never stored in a layer. The build fails without it.
RUN --mount=type=secret,id=integrity_signing_key,env=INTEGRITY_SIGNING_KEY,required=true \
    --mount=type=secret,id=integrity_key_id,env=INTEGRITY_KEY_ID \
    REQUIRE_INTEGRITY_KEY=true npm run build
# The hashes of index.html's inline scripts, for the Content-Security-Policy (entrypoint.sh).
COPY --from=docker_cfg csp-hashes.mjs /csp-hashes.mjs
RUN node /csp-hashes.mjs dist/daph/browser/index.html > /csp-script-hashes

# nginx as a non-root user (uid 101), listening on 8080.
FROM nginxinc/nginx-unprivileged:1.27-alpine@sha256:65e3e85dbaed8ba248841d9d58a899b6197106c23cb0ff1a132b7bfe0547e4c0 AS runtime
COPY --from=build /src/dist/daph/browser /usr/share/nginx/html
COPY --from=build --chown=root:root /csp-script-hashes /etc/nginx/csp-script-hashes
COPY --from=docker_cfg nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=docker_cfg --chmod=755 entrypoint.sh /entrypoint.sh

EXPOSE 8080
ENTRYPOINT ["/entrypoint.sh"]
