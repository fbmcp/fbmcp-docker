<!-- Copyright (c) 2026 Ioannis Brant-Ioannidis -->
<!-- SPDX-License-Identifier: MIT -->

# Demo licenses

Mounted read-only at `/licenses` in fbmcp-c, fbmcp-w and daph (`docker-compose.yml`).

The `.lic` files here are real demo licenses issued by fbmcp-l (customer "Demo"), for running the stack
from this checkout. They expire on 2027-03-31 (then 14 days of grace). Every image accepts only real
licenses; no build trusts fbmcp-l's test keys.

Each release bundle does not use these files: the release issues its own demo licenses, valid for 90
days (`DEMO_LICENSE_DAYS` in `.github/workflows/ci.yml`; see RELEASING.md).

For a real installation, replace these files with the licenses you were issued (`fbmcp-c.lic`,
`daph.lic`, `fbmcp-w.lic`, `fbme.lic`, `fbmp.lic`, `fbmdr.lic`), or upload fbmcp-c's and daph's in the portal
(Settings → Licenses). To renew the demo licenses: `fbmcp-l issue <product> --kid 2026-01 --customer Demo
--expires <date>` for each product, and copy the files here.

| File | Read by |
|---|---|
| `fbmcp-c.lic`, `daph.lic` | fbmcp-c (`License:Dir`); daph also fetches `/daph.lic` from its own nginx |
| `fbmcp-w.lic`, `fbme.lic`, `fbmp.lic`, `fbmdr.lic` | fbmcp-w (`license.dir` in `/data/fbmcp.json`) |
