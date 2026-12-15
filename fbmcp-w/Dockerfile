# Copyright (c) 2026 Ioannis Brant-Ioannidis
# SPDX-License-Identifier: MIT
#
# Multi-arch Linux build for fbme, fbmp, fbmdr and fbmcp-w (NativeAOT).

FROM mcr.microsoft.com/dotnet/sdk:10.0-noble@sha256:8e275ae10c1e25bad09a33afd15ae38a96fb8c7b7183b3a158a35d58e4dd46da AS build
ARG TARGETARCH
RUN apt-get update && apt-get install -y --no-install-recommends \
      build-essential cmake ninja-build clang patchelf zlib1g-dev \
      libpcre2-dev libcurl4-openssl-dev pkg-config dpkg-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /src
COPY --from=fbme  . /src/fbme
COPY --from=fbmp  . /src/fbmp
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

FROM mcr.microsoft.com/dotnet/runtime-deps:10.0-noble@sha256:29940fa004965aebb98cf9629ecc139be9115c9469601111ed0a7830cb61b3d0 AS runtime
RUN apt-get update && apt-get install -y --no-install-recommends \
      libcurl4t64 libzstd1 ca-certificates curl jq \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /opt/fbmcp
COPY --from=build /out/fbmcp /opt/fbmcp/fbmcp
COPY --from=build /out/runtimes /opt/fbmcp/runtimes
COPY --from=docker_cfg entrypoint.sh /opt/fbmcp/entrypoint.sh
COPY --from=docker_cfg fbmcp.template.json /opt/fbmcp/fbmcp.template.json
RUN chmod +x /opt/fbmcp/fbmcp /opt/fbmcp/entrypoint.sh

RUN mkdir -p /data && chown app:app /data
# The non-root user of the .NET images (uid 1654).
USER app
ENTRYPOINT ["/opt/fbmcp/entrypoint.sh"]
