# W46-06D — Native acceptance recovery, combat API discovery
## Confirmed outcomes on 8645a37
- Journal QA #5 (47195725325): 907/907 Godot assertions; 12 Python assertions passed.
- Party + story native QA #6 (47195725387): SUCCESS, all four selected processes passed with zero runtime script errors; actual Mira dialogue, choice, award, suspension/restart, replay protection, controlled victory and actual journal. This does not certify natural combat or every NPC.
- Combat support (47195725094): FAIL, outgoing source attribution contract not verified.
- Defensive support (47195725383): FAIL; incoming Player.hurt header count zero. No damage hook is considered installed.
- Recovery (47195725207) and contract audit (47195725423): FAIL before game execution; GitHub draft asset API returned HTTP 403 because job contents permission was read-only.
## Repairs
- Match already-successful private draft build retrieval job permission (contents:write scoped to those two jobs; workflow default read, no publishing or writeback). Keep checksum and disposable project guard.
- Expand read-only combat audit to relevant named methods and actual HP-debit/hit call bodies in allowlisted native scripts; report signatures, counts and parameter-index call shapes only. Multiline headers and nested arguments supported; fixture tests required before recovering PCK.
- Stop re-running known-blocked combat/defense workflows on unrelated rule and probe changes; run on their patch/workflow changes or explicit dispatch.
## Remaining three NPCs — approved direction, not implemented
- Cole: suppress an enemy threatening an ally after an attributed real ranged hit; prefer actual native interrupt rather than inventing stun API.
- Haneul: protect a nearby ally against an approaching enemy using verified native knockback or movement control.
- Kira: distract/redirect an enemy with native threat/target handling; never teleport heroes or fake hit ownership.
Use the audited API to select and validate exact implementations. Do not advertise these as unlocked and do not consume charges until actual effects are verified.
## Release gate
8/11 authored support candidates; none promoted to public. Mino/Nao and Mira heal must pass independent native recovery QA first; Lumi follower gate is not damage mitigation proof. Existing caps and no-romance decision unchanged. No export, merge or deploy.
