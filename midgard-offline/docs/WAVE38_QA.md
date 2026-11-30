# Wave 38 - 0.2.13 QA routing

Development branch: `feature/coop-ui-wave38`.
Release remains at `dfb9e8446b79136b4e5c9454d4d1a7a1591f800a`.
UI commit: `ac57a6b9b1bf56b13bf03012d488f918c6562427`.

## Findings

Cloud build run 46338585012 used legacy Windows default (pinned base
0.2.0), not the 0.2.13 candidate workflow. Logs: 69/69 JS, 175 Python
tests (173 passed, 2 skipped), encrypted Save fixture 1/1 passed.
The source download failed closed with "Official archive PCK metadata
does not match the pinned local base." No runtime UI acceptance or
package artifact was produced. Do not unpin the upstream source.

## Next gate

Add only Wave 38 to legacy push exclusions and to the existing candidate
and localization preflight branch filters, including the localization-only
step condition. No job commands, acceptance criteria, rights opt-in,
production workflow, upstream pins, save namespace or release ref change.
Require both new workflows to succeed on the exact new head. Do not
publish based on legacy validation alone. Candidate controller QA must
exercise the new room-choice, join and activity screens and Discord
contrast. Shop label patch is not evidence of full store localization.
Physical device, Discord invite and actual player save remain manual QA.
