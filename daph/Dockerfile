# syntax=docker/dockerfile:1.10
# Copyright (c) 2026 Ioannis Brant-Ioannidis
# SPDX-License-Identifier: MIT
#
# Multi-arch Linux build for daph (Angular portal served by nginx).

FROM node:22-slim@sha256:be979e5523c76fa4d5ca4ebd3099078f220aa47ec39c48ad5b5df9314debd6eb AS build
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
FROM nginxinc/nginx-unprivileged:1.31-alpine@sha256:b5047b9b76845eac124358373c6852377c52e4b05834a47647e955dd91cb8f1e AS runtime
COPY --from=build /src/dist/daph/browser /usr/share/nginx/html
COPY --from=build --chown=root:root /csp-script-hashes /etc/nginx/csp-script-hashes
COPY --from=docker_cfg nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=docker_cfg --chmod=755 entrypoint.sh /entrypoint.sh

EXPOSE 8080
ENTRYPOINT ["/entrypoint.sh"]
