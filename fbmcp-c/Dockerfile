# Copyright (c) 2026 Ioannis Brant-Ioannidis
# SPDX-License-Identifier: MIT
#
# Multi-arch Linux build for fbmcp-c (linux/amd64 and linux/arm64).
#
# The workflow sandbox runs fbmcp-w, so the image carries fbmcp-w's binary and natives in /app/fbmcp-w. They come
# from the fbmcp-w image of the same build: the build context `fbmcp_w` (compose: service:fbmcp-w; by hand:
# --build-context fbmcp_w=docker-image://ghcr.io/fbmcp/fbmcp-w:<version>).

FROM mcr.microsoft.com/dotnet/sdk:10.0-noble@sha256:cf3f65c82e25016f002204a1940137934f5a368b4fa7084b6b744b08a4832eff AS build
WORKDIR /src

COPY global.json Directory.Build.props fbmcp-c.slnx ./
COPY src/ src/
# Fbmcp.Api references fbmcp-a's client library: the project expects it at /fbmcp-a.
COPY --from=fbmcp_a . /fbmcp-a/
RUN dotnet publish src/Fbmcp.Api -c Release -o /app/publish

FROM mcr.microsoft.com/dotnet/aspnet:10.0-noble@sha256:446dbac5f41166b69462c29c109999b5bfc893993c4fe112cfe4a25e953272c5 AS runtime
# libcurl4t64 is for fbmcp-w (fbmdr's reporters link it); the sandbox never runs a reporter, but the library loads.
# The sandbox reads no sources, so fbmq's database clients are not installed: fbmcp-w loads fbmq only for a source.
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates libzstd1 libcurl4t64 && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=build /app/publish/ ./
COPY --from=fbmcp_w /opt/fbmcp/fbmcp /app/fbmcp-w/fbmcp
COPY --from=fbmcp_w /opt/fbmcp/runtimes /app/fbmcp-w/runtimes
# The sandbox's instance config: only the licenses, from the folder mounted at /licenses (fbmcp-w.lic, fbme.lic,
# fbmp.lic, fbmdr.lic). Each run gets its own working folder from fbmcp-c.
RUN printf '{"instanceId":"fbmcp-c-sandbox","license":{"dir":"/licenses"}}\n' > /app/fbmcp-w/fbmcp.json \
    && /app/fbmcp-w/fbmcp version
ENV Sandbox__FbmcpWPath=fbmcp-w/fbmcp

ENV ASPNETCORE_URLS=http://+:5080
EXPOSE 5080
# A new volume takes the owner of the folder it is mounted on: without this folder it belongs to root, and the app
# cannot save its encryption keys.
RUN install -d -o app -g app -m 700 /keys
# The non-root user of the .NET images (uid 1654).
USER app
ENTRYPOINT ["dotnet", "Fbmcp.Api.dll"]
