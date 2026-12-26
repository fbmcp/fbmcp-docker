# Copyright (c) 2026 Ioannis Brant-Ioannidis
# SPDX-License-Identifier: MIT
#
# Multi-arch Linux build for fbmcp-houses-mcp, the real-estate domain's MCP server over a user's own houses
# (fbmcp-ai/domains/real-estate/mcp/fbmcp-houses-mcp).

FROM mcr.microsoft.com/dotnet/sdk:10.0-noble@sha256:cf3f65c82e25016f002204a1940137934f5a368b4fa7084b6b744b08a4832eff AS build
WORKDIR /src

COPY global.json Directory.Build.props fbmcp-houses-mcp.slnx ./
COPY src/ src/
# The service asks fbmcp-a to check tokens and exchange them: its client library is at /fbmcp-a.
COPY --from=fbmcp_a . /fbmcp-a/
# The project compiles ../../../../../../shared/StartupIntegrity.cs, which is /shared from /src/src/Fbmcp.Houses.
COPY --from=fbmcp_ai_shared . /shared/
RUN dotnet publish src/Fbmcp.Houses -c Release -o /app/publish

FROM mcr.microsoft.com/dotnet/aspnet:10.0-noble@sha256:446dbac5f41166b69462c29c109999b5bfc893993c4fe112cfe4a25e953272c5 AS runtime
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=build /app/publish/ ./

ENV Urls=http://+:5140
EXPOSE 5140
# The non-root user of the .NET images (uid 1654).
USER app
ENTRYPOINT ["dotnet", "Fbmcp.Houses.dll"]
