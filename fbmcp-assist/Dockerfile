# Copyright (c) 2026 Ioannis Brant-Ioannidis
# SPDX-License-Identifier: MIT
#
# Multi-arch Linux build for fbmcp-assist, the AI mode backend of daph (fbmcp-ai/assist/fbmcp-assist).

FROM mcr.microsoft.com/dotnet/sdk:10.0-noble AS build
WORKDIR /src

COPY global.json Directory.Build.props fbmcp-assist.slnx ./
COPY src/ src/
RUN dotnet publish src/Fbmcp.Assist -c Release -o /app/publish

FROM mcr.microsoft.com/dotnet/aspnet:10.0-noble AS runtime
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=build /app/publish/ ./

ENV Urls=http://+:5100
EXPOSE 5100
ENTRYPOINT ["dotnet", "Fbmcp.Assist.dll"]
