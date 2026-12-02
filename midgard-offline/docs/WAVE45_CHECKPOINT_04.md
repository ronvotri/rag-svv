# W45-04 — Native suspended-run guest checkpoint

Base: 95da922 on feature/wave45-map-friend-encounters. W45-03 native run
46787199617 failed after 22 PASS markers; native import/runtime script errors
0. Heal, cooldown, rescue, guest identity, early turn-in rejection passed.
Failure: native_supply_enemies_spawned, no error_reason. The W45-02
duplicate interaction probe now invokes the W45-03 general quest action
and may start the supply wave before its intended test. This is a
source-grounded hypothesis, not confirmed until re-run. Correct the probe
to replay join directly, require no earlier start, keep full real kill,
pickup, heal, replay and delivery gates.

New authored QA-only scope:
- RunSave.save writes the tagged temporary guest's existing native
  hero_snapshot/HP/downed/revive state as svv_w45_guest with run serial.
  The normal offline_party snapshot path is unchanged. No guest in
  persistent roster, no automatic friend grant, no new save format/paths.
- After the real RunSave.resume API restores the regular party, a scoped
  adapter validates serial, map/mode, quest status and snapshot record
  and restores one actual BotHero via native add/apply_hero.
- Persistent quest receipts remain authoritative. No old snapshot can
  undo collected bags. Reconstruct only uncollected tokens; killed
  enemies do not return as another quest kill. Fresh heal cooldown.
- Native acceptance now runs TWO separate Godot processes sharing only
  disposable encrypted QA profile and run snapshot. First process must
  pass rescue, healing, native deaths, first pickup, actual RunSave.save.
  Second must resume actual run, reject wrong serial, restore female
  guest/HP/level, restore only remaining bags, deliver, and verify
  exactly one recruitment with the normal roster unchanged.
- No direct setting of quest evidence in the QA; proximity positioning
  and the existing controlled HP injury fixture are test setup.
- Still not production integration: no automatic normal-game resume
  hook or run-serial lifecycle, no interruption before guest joins,
  crash-consistency across two files, old pending quests, full-party
  runtime test or other NPCs. Need those gates before normal activation.
  No full export, deployment, physical playtest, save migration or
  Wave 44 merge. The UI heart/map hints are next after resume gates.

Native result pending at commit. Do not report this checkpoint as
verified until both processes and every existing required marker pass.

## Verified result at 7e3fbe6

Run 46798823986 SUCCESS: 57/57 native markers (37 suspend + 20 restart),
zero import/runtime script errors, 4 source-anchor tests. Both Godot
processes passed real save/restart, restored female guest and HP/level,
remaining two bags, delivery, exactly one recruitment and legacy roster
unchanged. W45-03 supply test ordering correction verified. No manual
playtest, production auto-resume, crash coverage or export claimed.
