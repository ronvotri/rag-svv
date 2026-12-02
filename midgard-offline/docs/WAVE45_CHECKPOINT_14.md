# W45-14 — fix Object.get arity in native acceptance

W45-13 native run 46832544598 is being preserved until its loader
diagnostics arrive. Independently identified a concrete API error in
W45-12/13 QA harness: three calls to runtime.get("decision", {}) in two
assertions. runtime is a typed Node, and Godot Object.get accepts only
one parameter, unlike Dictionary.get. This is a plausible explanation
for the silent initial scene failure, but is not yet confirmed as the
sole root cause by runtime diagnostics.

Replace with typed _runtime_decision(runtime: Node) helper: null/invalid
node or non-Dictionary property returns empty Dictionary. Keep all
assertions, acceptance gates and real combat checks; also use the helper
for snapshot comparison. Add a targeted regression check for the
known typed Node references. Do not alter odds, save schema, map unlocks,
NPC quests, scheduler flags, or released profiles.

Next native CI verifies actual script load, original combat/restore
regression, visible selector counts and native automatic start/resume.
Do not activate gameplay on real saves until native acceptance passes.
Eira remains deferred. No merge/deploy.
