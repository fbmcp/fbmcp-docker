# Copyright (c) 2026 Ioannis Brant-Ioannidis
# SPDX-License-Identifier: MIT
#
# Multi-arch Linux build for daph (Angular portal served by nginx).

FROM node:22-slim AS build
WORKDIR /src
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
RUN npm run build

FROM nginx:1.27-alpine AS runtime
COPY --from=build /src/dist/daph/browser /usr/share/nginx/html
COPY --from=docker_cfg nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=docker_cfg entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

EXPOSE 80
ENTRYPOINT ["/entrypoint.sh"]
