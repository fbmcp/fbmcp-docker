# Copyright (c) 2026 Ioannis Brant-Ioannidis
# SPDX-License-Identifier: MIT
#
# Multi-arch Linux build for fbmcp-query, the MCP server beside fbmcp-c (fbmcp-ai/mcp/fbmcp-query).

FROM mcr.microsoft.com/dotnet/sdk:10.0-noble@sha256:8e275ae10c1e25bad09a33afd15ae38a96fb8c7b7183b3a158a35d58e4dd46da AS build
WORKDIR /src

COPY global.json Directory.Build.props fbmcp-query.slnx ./
COPY src/ src/
# The projects compile ../../../../shared/StartupIntegrity.cs, which is /shared from /src/src/<project>.
COPY --from=fbmcp_ai_shared . /shared/
RUN dotnet publish src/Fbmcp.Query -c Release -o /app/publish

FROM mcr.microsoft.com/dotnet/aspnet:10.0-noble@sha256:446dbac5f41166b69462c29c109999b5bfc893993c4fe112cfe4a25e953272c5 AS runtime
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=build /app/publish/ ./

ENV Urls=http://+:5090
EXPOSE 5090
# The non-root user of the .NET images (uid 1654).
USER app
ENTRYPOINT ["dotnet", "Fbmcp.Query.dll"]
