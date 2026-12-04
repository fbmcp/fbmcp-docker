<!-- Copyright (c) 2026 Ioannis Brant-Ioannidis -->
<!-- SPDX-License-Identifier: MIT -->

# Releasing fbmcp

Every fbmcp repository releases the same way. This file describes that convention, and how
fbmcp-docker turns the component releases into one release of the whole solution.

## 1. The rule

- A release starts only when a tag `vX.Y.Z` is pushed. Branch pushes and pull requests run nothing.
- The tag must equal the project version. If it does not, nothing is built.
- Every test runs first. A release is created only when all of them pass.
- The release is a GitHub release with every package attached, and one checksum file.

## 2. The workflows

Each repository has the same two files in `.github/workflows/`:

| File | Starts on | What it does |
|---|---|---|
| `release.yml` | a pushed tag `vX.Y.Z` | Three jobs: `version`, `ci`, `publish`. |
| `ci.yml` | only when `release.yml` calls it | Builds and tests everything, then uploads the packages as `dist-*` artifacts. |

The three jobs of `release.yml`:

1. `version` checks that the tag equals the project version.
2. `ci` runs `ci.yml` with the version, so the packages carry it in their names.
3. `publish` downloads every `dist-*` artifact, checks the names, writes the checksums, and creates the release.

Where each repository keeps its version:

| Repository | Version source |
|---|---|
| fbme, fbmp, fbmdr | `project(... VERSION X.Y.Z)` in `CMakeLists.txt` |
| fbmcp-c, fbmcp-w, fbmcp-l | `<Version>` in `Directory.Build.props` |
| fbmcp-ai | `<Version>` in every `mcp/*/Directory.Build.props` and `assist/*/Directory.Build.props` (all must be equal) |
| daph | `version` in `package.json` |
| fbmcp-docker | `version` in `components.json` |

## 3. Names

Every file in a release follows one pattern. `X.Y.Z` is the version without the `v`.

| Kind | Name | Example |
|---|---|---|
| A package for one platform | `<component>-X.Y.Z-<platform>.tar.gz` (`.zip` for Windows) | `fbme-2.0.0-linux-arm64.tar.gz` |
| A file for every platform | `<component>-X.Y.Z-<name>.<ext>` | `fbmcp-c-2.0.0-operator.openapi.json` |
| The checksums | `<repository>-X.Y.Z-SHA256SUMS.txt` | `fbmcp-c-2.0.0-SHA256SUMS.txt` |

`<platform>` is always one of these:

| Platform | Meaning | .NET runtime id |
|---|---|---|
| `linux-x64` | Linux, x86-64 | `linux-x64` |
| `linux-arm64` | Linux, ARM64 | `linux-arm64` |
| `macos-arm64` | macOS, Apple Silicon | `osx-arm64` |
| `macos-x64` | macOS, Intel | `osx-x64` |
| `windows-x64` | Windows, x86-64 | `win-x64` |

Each archive holds one folder with the same name as the archive, for example
`fbme-2.0.0-linux-arm64/`. The `publish` job refuses any file whose name does not contain `-X.Y.Z-`.

## 4. What each repository releases

| Repository | Files | Platforms |
|---|---|---|
| fbme | `fbme-X.Y.Z-<platform>` (static and shared library, headers, CMake package) | linux-x64, linux-arm64, macos-arm64, windows-x64 |
| fbmp | `fbmp-X.Y.Z-<platform>` (same, PCRE2 linked in) | linux-x64, linux-arm64, macos-arm64, windows-x64 |
| fbmdr | `fbmdr-X.Y.Z-<platform>` (libraries, headers, `fbmdr-cli`) | linux-x64, linux-arm64, macos-arm64, macos-x64, windows-x64 |
| fbmcp-w | `fbmcp-w-X.Y.Z-<platform>` (NativeAOT `fbmcp` with the three libraries, schemas, examples) | linux-x64, linux-arm64, macos-arm64, windows-x64 (may be missing, see `fbmcp-w/docs/features/deployment.md`) |
| fbmcp-c | `fbmcp-c-X.Y.Z-<platform>` (self-contained API); `fbmcp-c-X.Y.Z-{operator,agent,ingest}.openapi.json` | linux-x64, linux-arm64, windows-x64 |
| daph | `daph-X.Y.Z-web.tar.gz` (the built portal, for any web server) | any |
| fbmcp-ai | `fbmcp-query-…`, `fbmcp-assist-…`, `fbme-mcp-…`, `fbmp-mcp-…`, `fbmdr-mcp-…`, `fbmcp-w-mcp-X.Y.Z-<platform>` (self-contained) | linux-x64, linux-arm64, macos-arm64, windows-x64 (the MCP servers' Windows build may be missing) |
| fbmcp-l | `fbmcp-l-X.Y.Z-<platform>` (the license CLI, with the public key material) | linux-x64, linux-arm64, macos-arm64, windows-x64 |
| fbmcp-docker | see section 5 | linux-x64, linux-arm64 |

No build trusts fbmcp-l's test keys, tests included. Tests that need a usable license read real ones from GitHub secrets. fbmcp-l issues them (customer "fbmcp CI", `fbmcp-l/<product>/issued/fbmcp-ci.lic`).

| Secret | Repositories |
|---|---|
| `FBME_LICENSE` | fbme, fbmcp-w, fbmcp-ai |
| `FBMP_LICENSE` | fbmp, fbmcp-w, fbmcp-ai |
| `FBMDR_LICENSE` | fbmdr, fbmcp-w, fbmcp-ai |
| `FBMCP_W_LICENSE` | fbmcp-w, fbmcp-ai |
| `FBMCP_C_LICENSE`, `DAPH_LICENSE` | fbmcp-c |

## 5. The solution release (fbmcp-docker)

`components.json` names the release tag of every repository that makes up one fbmcp version.
The fbmcp-docker release builds from exactly those tags and holds:

| File | What it is |
|---|---|
| `fbmcp-docker-X.Y.Z-compose.tar.gz` | The bundle: `docker-compose.yml` that runs the release images, `.env.example`, `README.md` (install guide), `CONFIGURATION.md`, the Keycloak realm and sign-in theme, `licenses/` with demo licenses for all six products (customer "Demo", issued by the release, valid 90 days), and empty `brand/` and `input/` folders. |
| `fbmcp-docker-images-X.Y.Z-linux-x64.tar.gz`, `…-linux-arm64.tar.gz` | Every image of the stack (the five fbmcp images, PostgreSQL, Keycloak), for installs without registry access: `docker load -i <file>`. |
| `fbmcp-docker-X.Y.Z-configuration.md` | Every setting of every component ([CONFIGURATION.md](CONFIGURATION.md)). |
| Every file of every component release | Copied from the releases named in `components.json`, so this one release is the full download. |
| `fbmcp-docker-X.Y.Z-SHA256SUMS.txt` | The checksums of all of the above. |

The images are also pushed to the registry in `components.json` (`ghcr.io/fbmcp`), one tag `X.Y.Z` per
image for `linux/amd64` and `linux/arm64`: `fbmcp-c`, `daph`, `fbmcp-query`, `fbmcp-assist`, `fbmcp-w`.

## 6. How to release

1. Release the libraries first, then what is built on them. Each step needs the tags of the step before:
   1. fbme, fbmp, fbmdr
   2. fbmcp-w (pins fbme, fbmp, fbmdr in `.github/dependencies.env`)
   3. fbmcp-ai (pins fbme, fbmp, fbmdr, fbmcp-w in `.github/dependencies.env`), fbmcp-c, daph, fbmcp-l
   4. fbmcp-docker
2. In each repository: set the version (section 2), update `.github/dependencies.env` if it has one, commit, then
   `git tag vX.Y.Z && git push origin vX.Y.Z`.
3. In fbmcp-docker: set `version` and the component tags in `components.json`, commit, tag and push.

A failed release leaves no release behind. Fix the cause, then move the tag to the fixed commit
(`git tag -f vX.Y.Z && git push -f origin vX.Y.Z`), or release the next patch version.

## 7. Repository settings

- `FBMCP_REPOS_TOKEN` (secret, in fbmcp-w, fbmcp-ai and fbmcp-docker): a token that can read the other
  fbmcp repositories and their releases. Only needed while those repositories are private.
- The `release` environment (in fbmcp-docker) holds the private signing keys the release uses to issue
  the bundle's demo licenses: `FBMCP_C_SIGNING_KEY`, `DAPH_SIGNING_KEY`, `FBMCP_W_SIGNING_KEY`,
  `FBME_SIGNING_KEY`, `FBMP_SIGNING_KEY` and `FBMDR_SIGNING_KEY`. Each one is the whole content of
  `fbmcp-l/<product>/keys/private/<kid>.key.json`. Only the `bundle` job of `ci.yml` can read them.
  Limit the environment to tags `v*` (Settings > Environments > release > Deployment branches and tags),
  and when the keys rotate, update the secrets and release fbmcp-l with the new public keys first: the
  release checks each demo license against the public keys of the fbmcp-l tag in `components.json`.
  Anyone who can change fbmcp-docker's workflows and push a `v*` tag can read these keys, so give write
  access to fbmcp-docker only to people you would trust with them.
- fbmcp-docker pushes to `ghcr.io/fbmcp` with its own `GITHUB_TOKEN`. The organization must allow it to
  create packages, and the packages must be public (or the users signed in to `ghcr.io`) to be pulled.
