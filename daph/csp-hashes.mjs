// Copyright (c) 2026 Ioannis Brant-Ioannidis
// SPDX-License-Identifier: MIT
//
// Prints the CSP source of each inline <script> in the built index.html ('sha256-...'), on one line. The portal's
// Content-Security-Policy allows exactly these inline scripts and no others (entrypoint.sh).
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';

const html = readFileSync(process.argv[2], 'utf8');
const hashes = [...html.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(
  (m) => `'sha256-${createHash('sha256').update(m[1], 'utf8').digest('base64')}'`,
);
process.stdout.write(hashes.join(' '));
