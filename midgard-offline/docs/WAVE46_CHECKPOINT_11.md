# W46-11 — Integrated playtest gate, no public deployment
## Verified W46-10
- Native Ultimate #2 47265825004: all 11 job-specific effect markers PASS plus actual process restart / spent charge; compact UI controlled button tests PASS. Not natural combat or final device UI.
- Journal #12 47265824923: 1215/1215; party #12, recovery #8, control #5 passed.
- Bond8 #3 47265824962: guard8 actual HP debit PASS; journey resume and first award / locked map progress saved PASS; second leg blocked by native unlock.
- Combat audit #4 47265824998: Save.clear_stage(id:String), Save.is_stage_cleared(id:String), World.is_stage_unlocked(id:String); native unlock reads cleared stages.
## Changes
Story8 fixture checks locked-map progress and journal, then seeds the declared prerequisite using the observed native Save API in the disposable test profile only. Verify actual unlock, unchanged relationship state and then run normal native stage/Party lifecycle. Not natural unlock progression. No game unlock bypass.
Journal's enabled NPC list now includes Cole and Kira using the same runtime native contracts. Haneul's standalone recruitment still needs managed scheduler integration; keep him locked in the journal when unrecruited.
Added explicit isolated playtest feature opt-in under work only, separate VotriValley/MidgardSVVWave46Playtest user directory. Allowlisted feature flags widen only under that gate; no fixture flags enabled. Native integrated smoke without feature QA flags checks both scheduler/Party lifecycles, ultimate button, save snapshots, controlled victory and journal. Pure patch tests check scope restrictions. Existing QA paths and release settings unchanged.
Next: validate integrated scope, finish map QA; then wire the explicit opt-in into private Web export (no live deploy). Full natural outgoing attack coverage and Haneul managed recruitment remain blockers. No production save, merge or ROM/assets committed.
