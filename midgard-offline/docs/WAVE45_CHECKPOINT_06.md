# W45-06 — Native journal integration and next encounter audit

Baseline verified 7e3fbe6: run 46798823986 SUCCESS, 57/57 actual
native acceptance markers across two independent Godot processes,
zero script errors. Real rescue, guest identity/heal, quest kill and
pickup, RunSave.save/resume, restore only outstanding parcels, delivery,
2 hearts and exactly one permanent friendship. QA uses autopilot and
controlled proximity; no manual gameplay or public export.

W45-05 584995b: 24/24 journal fixture checks and 2 patch tests PASS.

This commit installs the W45-05 journal adapter only in the disposable
native runner. Three processes test the actual shared Friends modal:
unmet 0 hearts, partial quest 1 heart and 3 kills/1 bag from disk,
then actual recruited 2-heart profile, invite/remove from native party.
Uses existing portrait atlas, native show_friends entry, Back, Esc and
synthetic controller A/B. Retains all old combat and resume gates.
Rendering and direct blocked actions must not modify save.
No production installer or automatic run lifecycle enabled.

Added a read-only per-stage caption API to the journal with distinct
planned/unmet/available counts. Does not imply Payon NPCs are already
playable. Two more fixture checks. The normal adventure picker itself
is NOT patched yet: a separate bounded source audit of native menus.gd
finds exact method/loop/card and set_stage call contracts, so the next
change will not confuse Training/teleporter with adventure stage IDs.
New native QA also enumerates actual Payon monster candidates and
checks the female Elowen composed asset before building her scenario.
No Elowen encounter, spawn or quest yet. No item IDs guessed.

Remaining: native journal QA results, actual stage selector binding,
run lifecycle/autoresume/abandon/full-party and old quest conflict
handling, general friend appearance and unresolved Wave 44 gates,
Elowen and other 9 NPC encounters, manual visual/controller/mobile QA,
public release. All new results pending at commit except prior baselines.

## Verified W45-06 isolated checks

Commit e072528. Journal run 46801597386 completed SUCCESS: 26/26 Godot
fixture checks and 2 source-anchor tests. Native integration run
46801597057, selector source-audit run 46801597200, and foundation run
46801597044 were still in progress at this observation. Selector audit's
unit test passed. No native journal or picker acceptance asserted yet.
