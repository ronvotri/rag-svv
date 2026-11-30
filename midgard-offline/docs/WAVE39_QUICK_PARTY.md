# Wave 39 — Tìm party nhanh offline

Base: 6ed662a9699537580e955ee39f51cf8868b15c7f. Live Wave 38 publish succeeded on run 46352259980.
Owner report: Emp and World Boss cannot be entered; select activity and
automatically add random NPC allies instead of requiring a premade party.

- Emp opens the real native Comodo Festival directly; World Boss opens a
  dedicated MVP picker, then the original isolated raid.
- Solo activity fills three NPC slots, prioritizing already selected allies
  and randomly filling vacancies from valid base professions.
- Select the highest-level existing saved build of the current class for
  quick entry. If absent, create an ephemeral native training snapshot
  at the native minimum build level with native automatic legal choices.
  Do not append or modify the player's saved builds, class unlocks or
  selected party. Scope the temporary lookup to Festival launch/result.
- Preserve the suspended-adventure guard, existing reward ledger, timers,
  original combat, and LAN build invitation contract. LAN no-build pairing
  is not changed in this wave. No guaranteed victory or balance claim.
- QA now requires fresh no-build Emp and World Boss entry with actual
  four native heroes, no persisted temporary build, abort without rewards,
  and the prior real Festival combat/record/reload tests.
- All changes are on a development branch; no production publish until
  candidate and localization gates succeed and release is approved.

## Runtime follow-up

Candidate run 46356497381 failed in native build after static/Save QA passed.
Sanitized diagnostics pointed at coop_activities.gd:189 and native main.gd:3337.
The exact engine error text was not retained. Replace the mixed-type roster
ternary with explicit clear/assign on the typed array, and preserve only
quick-party PASS/FAIL markers plus allowlisted diagnostic categories/locations.
Candidate runtime must still pass; do not infer success from this correction.
