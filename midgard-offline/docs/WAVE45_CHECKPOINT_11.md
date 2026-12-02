# W45-11 — encounter scheduler and actual native selector/lifecycle audit

Verified W45-10b journal run 46812917010: 65/65 Godot checks, six Python
tests; isolated snapshot checks succeeded. Native W45-09 run 46812259619
completed: 150 PASS markers, five native processes, no script errors.
Elowen's Forest and Cave native combat, guest appearance, turn-ins, and
persistent chapter transitions passed. Both maps were explicitly direct
QA fixtures and logged native_unlocked=false; no claim of unlocked
ordinary map flow. Runtime SELECTOR marker identified actual visible
res://scripts/ui/world_select.gd; grid={} and previews=[].
W45-10b native resume run 46812916996 is in progress; retain that run.

Add shared authored scheduler: one persisted decision per monotonic
adventure serial, no reroll on reload even on a miss, explicit closed
status after turn-in, only Mira and Elowen available as implemented
adapters, dynamic Elowen map after chapter 1, existing legacy quest and
friend preservation, native class/map/export/unlock/ordinary/offline
guards and no encounter if full or duplicate companion. Reuse existing
rarity bands: Normal base 20%, +1 percentage point per qualified miss,
cap 35%, first Mira guaranteed. Unimplemented profiles cannot consume
rolls. Abandoned runs do not earn pity. Finish is idempotent. Pure plan
does not mutate source profile; atomic QA-only settle methods draw with
Godot RNG. Tests enumerate all 100 rolls and verify replay, stage, roster,
old quest, map-local pity and quest adoption boundaries. Pending CI.

Important: scheduler is not yet wired to ordinary World startup/finish
or the native adapters. The new source audit prioritises the actual
world_select from runtime evidence, captures bounded control and draw
shapes, and inspects main/run_save lifecycle signatures and verified
anchors. Next integrate automatic run serial and scheduler choice,
resume handling and real map cell counters only after audit; don't guess
native lifecycle signatures or write stage unlock flags. Native resume
run remains untouched by this commit; journal and selector workflows
run independently. No public deploy, merge or ordinary save writes.
