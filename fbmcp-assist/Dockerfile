# Copyright (c) 2026 Ioannis Brant-Ioannidis
# SPDX-License-Identifier: MIT
#
# Multi-arch Linux build for fbmcp-assist, the AI mode backend of daph (fbmcp-ai/assist/fbmcp-assist).

FROM mcr.microsoft.com/dotnet/sdk:10.0-noble@sha256:cf3f65c82e25016f002204a1940137934f5a368b4fa7084b6b744b08a4832eff AS build
WORKDIR /src

COPY global.json Directory.Build.props fbmcp-assist.slnx ./
COPY src/ src/
# The projects compile ../../../../shared/StartupIntegrity.cs, which is /shared from /src/src/<project>.
COPY --from=fbmcp_ai_shared . /shared/
RUN dotnet publish src/Fbmcp.Assist -c Release -o /app/publish

FROM mcr.microsoft.com/dotnet/aspnet:10.0-noble@sha256:70aed2775011f119f2f2cca25a498b252db7bd67e6a683fd2b76ac729c21e784 AS runtime
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=build /app/publish/ ./

ENV Urls=http://+:5100
EXPOSE 5100
RUN mkdir -p /app/data && chown app:app /app/data
# The non-root user of the .NET images (uid 1654).
USER app
ENTRYPOINT ["dotnet", "Fbmcp.Assist.dll"]
