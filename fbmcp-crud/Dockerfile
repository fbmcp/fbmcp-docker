# Copyright (c) 2026 Ioannis Brant-Ioannidis
# SPDX-License-Identifier: MIT
#
# Multi-arch Linux build for one fbmcp-crud API (linux/amd64 and linux/arm64). The build context is the fbmcp-crud
# repository; VERTICAL is its folder (real-estate, hotels, schools) and PROJECT the API project in it.

FROM mcr.microsoft.com/dotnet/sdk:10.0-noble@sha256:cf3f65c82e25016f002204a1940137934f5a368b4fa7084b6b744b08a4832eff AS build
ARG VERTICAL=real-estate
ARG PROJECT=Fbmcp.Crud.RealEstate.Api
WORKDIR /src

COPY global.json Directory.Build.props ./
COPY shared/ shared/
COPY ${VERTICAL}/src/ ${VERTICAL}/src/
# The APIs reference fbmcp-a's client library: the projects expect it at /fbmcp-a.
COPY --from=fbmcp_a . /fbmcp-a/
RUN dotnet publish ${VERTICAL}/src/${PROJECT} -c Release -o /app/publish

FROM mcr.microsoft.com/dotnet/aspnet:10.0-noble@sha256:446dbac5f41166b69462c29c109999b5bfc893993c4fe112cfe4a25e953272c5 AS runtime
ARG PROJECT=Fbmcp.Crud.RealEstate.Api
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=build /app/publish/ ./
ENV APP_DLL=${PROJECT}.dll
ENV ASPNETCORE_URLS=http://+:5130
EXPOSE 5130
# A new volume takes the owner of the folder it is mounted on: without this folder it belongs to root, and the app
# cannot save its encryption keys.
RUN install -d -o app -g app -m 700 /keys
# The non-root user of the .NET images (uid 1654).
USER app
ENTRYPOINT ["sh", "-c", "exec dotnet \"$APP_DLL\""]
