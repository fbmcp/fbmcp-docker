# Copyright (c) 2026 Ioannis Brant-Ioannidis
# SPDX-License-Identifier: MIT
#
# Multi-arch Linux build for fbmcp-assist, the AI mode backend of daph (fbmcp-ai/assist/fbmcp-assist).

FROM mcr.microsoft.com/dotnet/sdk:10.0-noble@sha256:20ea3ff66cb468380b277c332b64cf816a385e44179a11f43fbd9385de4b0f60 AS build
WORKDIR /src

COPY global.json Directory.Build.* fbmcp-assist.slnx ./
COPY src/ src/
# The service asks fbmcp-a to check tokens and exchange them: its client library is at /fbmcp-a.
COPY --from=fbmcp_a . /fbmcp-a/
# The projects compile ../../../../shared/StartupIntegrity.cs, which is /shared from /src/src/<project>.
COPY --from=fbmcp_ai_shared . /shared/
# The domain packs' assistant texts (fbmcp-ai/domains), compiled in as resources from ../../../../domains, which is
# /domains from /src/src/Fbmcp.Assist.
COPY --from=fbmcp_ai_domains . /domains/
RUN dotnet publish src/Fbmcp.Assist -c Release -o /app/publish

FROM mcr.microsoft.com/dotnet/aspnet:10.0-noble@sha256:446dbac5f41166b69462c29c109999b5bfc893993c4fe112cfe4a25e953272c5 AS runtime
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=build /app/publish/ ./

ENV Urls=http://+:5100
EXPOSE 5100
RUN mkdir -p /app/data && chown app:app /app/data
# The non-root user of the .NET images (uid 1654).
USER app
ENTRYPOINT ["dotnet", "Fbmcp.Assist.dll"]
