# Copyright (c) 2026 Ioannis Brant-Ioannidis
# SPDX-License-Identifier: MIT
#
# Multi-arch Linux build for fbmcp-admin, the MCP server that configures the portal (fbmcp-ai/mcp/fbmcp-admin).

FROM mcr.microsoft.com/dotnet/sdk:10.0-noble AS build
WORKDIR /src

COPY global.json Directory.Build.props fbmcp-admin.slnx ./
COPY src/ src/
RUN dotnet publish src/Fbmcp.Admin -c Release -o /app/publish

FROM mcr.microsoft.com/dotnet/aspnet:10.0-noble AS runtime
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=build /app/publish/ ./

ENV Urls=http://+:5110
EXPOSE 5110
ENTRYPOINT ["dotnet", "Fbmcp.Admin.dll"]
