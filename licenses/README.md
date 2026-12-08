<!-- Copyright (c) 2026 Ioannis Brant-Ioannidis -->
<!-- SPDX-License-Identifier: MIT -->

# Licenses

Put the licenses you were issued here, one file per product. No license ships with fbmcp-docker. This folder is
mounted read-only at `/licenses` in fbmcp-c, fbmcp-w and daph (`docker-compose.yml`). Every image accepts only
real licenses.

| File | Read by |
|---|---|
| `fbmcp-c.lic`, `daph.lic` | fbmcp-c (`License:Dir`); daph also fetches `/daph.lic` from its own nginx |
| `fbmcp-w.lic`, `fbme.lic`, `fbmp.lic`, `fbmdr.lic` | fbmcp-w (`license.dir` in `/data/fbmcp.json`) |

fbmcp-c's and daph's licenses can also be uploaded in the portal (Settings > Licenses).

Without a usable fbmcp-c license, fbmcp-c's `/health/ready` answers 503 and the services that wait for it do not
start. The `.lic` files are ignored by git (`.gitignore`), so a customer's licenses are never committed.
