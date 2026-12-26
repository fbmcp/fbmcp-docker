# Copyright (c) 2026 Ioannis Brant-Ioannidis
# SPDX-License-Identifier: MIT
#
# Multi-arch Linux build for fbme, fbmp, fbma, fbmq, fbmdr, fbmcp-w and the plugs of fbmcp-plugs (NativeAOT).

FROM mcr.microsoft.com/dotnet/sdk:10.0-noble@sha256:cf3f65c82e25016f002204a1940137934f5a368b4fa7084b6b744b08a4832eff AS build
ARG TARGETARCH
RUN apt-get update && apt-get install -y --no-install-recommends \
      build-essential cmake ninja-build clang patchelf zlib1g-dev \
      libpcre2-dev libcurl4-openssl-dev pkg-config dpkg-dev \
    && rm -rf /var/lib/apt/lists/*
# What fbma and fbmq are built with: libpq from postgresql.org, DuckDB's release and the other database clients.
COPY scripts/install-source-deps.sh /tmp/
RUN bash /tmp/install-source-deps.sh && rm -rf /var/lib/apt/lists/*

WORKDIR /src
COPY --from=fbme  . /src/fbme
COPY --from=fbmp  . /src/fbmp
COPY --from=fbma  . /src/fbma
COPY --from=fbmq  . /src/fbmq
COPY --from=fbmdr . /src/fbmdr
COPY .              /src/fbmcp-w

WORKDIR /src/fbmcp-w
RUN chmod +x scripts/build-native.sh && scripts/build-native.sh

RUN case "$TARGETARCH" in \
      amd64) rid="linux-x64" ;; \
      arm64) rid="linux-arm64" ;; \
      *) echo "unsupported TARGETARCH: $TARGETARCH" >&2; exit 1 ;; \
    esac && \
    dotnet publish src/Fbmcp.Cli -c Release -r "$rid" -p:FbmcpAot=true \
      -p:CopyOutputSymbolsToPublishDirectory=false \
      -p:PublishDocumentationFiles=false \
      -p:PublishReferencesDocumentationFiles=false \
      -o /out && \
    /out/fbmcp version

COPY --from=plugs . /src/fbmcp-plugs
RUN /src/fbmcp-plugs/scripts/publish.sh /out-plugs

FROM mcr.microsoft.com/dotnet/runtime-deps:10.0-noble@sha256:29940fa004965aebb98cf9629ecc139be9115c9469601111ed0a7830cb61b3d0 AS runtime
# libpq5, libsqlite3-0, libmariadb3, libodbc2 and tdsodbc are fbmq's database clients; libpq5 is postgresql.org's,
# because fbmq needs libpq 17 and Ubuntu 24.04 has 16.
COPY --from=build /usr/share/postgresql-common/pgdg/apt.postgresql.org.asc /usr/share/postgresql-common/pgdg/
COPY --from=build /etc/apt/sources.list.d/pgdg.list /etc/apt/sources.list.d/
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates \
    && apt-get install -y --no-install-recommends \
      libcurl4t64 libzstd1 curl jq libpq5 libsqlite3-0 libmariadb3 libodbc2 tdsodbc \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /opt/fbmcp
COPY --from=build /out/fbmcp /opt/fbmcp/fbmcp
COPY --from=build /out/runtimes /opt/fbmcp/runtimes
COPY --from=build /out-plugs /opt/fbmcp/plugs
COPY --from=docker_cfg entrypoint.sh /opt/fbmcp/entrypoint.sh
COPY --from=docker_cfg fbmcp.template.json /opt/fbmcp/fbmcp.template.json
COPY --from=docker_cfg plugs.json /opt/fbmcp/plugs.json
RUN echo '{"instanceId":"smoke"}' > /opt/fbmcp/smoke.json
RUN chmod +x /opt/fbmcp/fbmcp /opt/fbmcp/entrypoint.sh \
    # fbmcp loads fbma and fbmq only when a source needs them, so a missing client library must fail here.
    && if /opt/fbmcp/fbmcp version --config /opt/fbmcp/smoke.json | grep unavailable; then exit 1; fi \
    && rm /opt/fbmcp/smoke.json

RUN mkdir -p /data && chown app:app /data
# The non-root user of the .NET images (uid 1654).
USER app
ENTRYPOINT ["/opt/fbmcp/entrypoint.sh"]
