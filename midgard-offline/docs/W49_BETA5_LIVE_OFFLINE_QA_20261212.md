# W49 beta5 — Live Web offline QA (2026-12-12)

## Scope and result

- Published origin: https://rag-svv-web.pages.dev/
- Published release SHA: `2ee82f866b34ec203e949afe68a607bfa4e90846`.
- Read-only QA SHA: `5aeaf7a0a140464c16ac697d43e71beed085f541`.
- [Actions run 48980252481](https://github.com/ronvotri/rag-svv/actions/runs/48980252481): both matrix jobs completed successfully.
- Prior [run 48979462880](https://github.com/ronvotri/rag-svv/actions/runs/48979462880) stopped at HTTP manifest validation; neither profile reached browser quota testing. The old validator incorrectly required sequential URL ordinals for content-defined PCK chunks. The QA-only fix accepts consistent indexed or zero-ordinal PCK paths, with exact digest/name matching and rejection of mixed/invalid paths.

## Direct evidence

| Check | Natural quota | Isolated 2 GiB |
|---|---|---|
| Exact manifest and worker SHA | PASS | PASS |
| Static files verified, no mismatches | 11 | 11 |
| Cold root to class select | 73.6 s | 67.6 s |
| Warm direct entry to class select | 39.0 s | 31.6 s |
| Complete offline-ready marker for release SHA | PASS | PASS |
| Network disconnected independently verified | PASS | PASS |
| Offline restart to class select | 38.9 s | 32.1 s |
| Page errors | 0 | 0 |

Published manifest contains 146 PCK parts (945,582,272 bytes) and 3 WASM parts (39,514,754 bytes), totaling 985,097,026 bytes (~939.46 MiB). The 2 GiB profile explicitly reports active override; original quota for that profile was 1,026,415,941 bytes. Natural profile did not request an override. The completion evidence is the engine menu, offline marker, SW responses and disconnected restart; Playwright binary requestfinished was false and net::ERR_ABORTED was logged for the streamed binary requests in each boot phase. This is not evidence that every browser will have sufficient storage, nor a separate byte-by-byte audit of all served chunks.

## Boundary and next work

This closes the isolated desktop Chromium live startup/offline restart gate for the pinned beta5 release, not every release or gameplay gate. No physical Android/iOS/browser hardware, player save migration, full gameplay session, or real-world storage pressure was tested by this run. Do not claim these passed. Do not clear a player's browser storage to troubleshoot. Keep the live origin, save namespace, native packages, signing and feeds unchanged. No deployment or rebuild was performed for this diagnostic. Preserve separate artifacts for both profiles on the run. This note is on the QA branch only; no release merge or promotion.
