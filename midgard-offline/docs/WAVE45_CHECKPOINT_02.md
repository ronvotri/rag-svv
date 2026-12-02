# Wave 45 — W45-02, Mira native rescue slice

Base: 029cd26 on feature/wave45-map-friend-encounters, release 52807bc
unchanged. W45-01 passed 51/51 isolated engine rules, 2 parser tests and
23 stage records source audit (run 46724830697). This checkpoint starts
the real native map encounter, but does not enable it in production.

- QA-only CanvasLayer shows a native composed Mira sprite and location hint
  on Prontera Field, uses the native map point finder, requires proximity
  to interact, spawns three source-verified native map monsters, and counts
  actual native death callbacks, not disappearance/elapsed time.
- Successful rescue moves the 10-heart state to met (1 heart); only a
  second interaction after rescue attempts to add a real temporary BotHero.
  Full party: no displacement; if class already present, no duplicate.
- Scoped temporary native Player.setup appearance patch uses the same
  female Mira hair/cloth identity as the original town portrait.
- Actual recruitment is NOT granted. The guest has quest state (1 heart);
  item delivery and later recruitment objectives are not yet wired.
- Existing friend roster and normal save keys remain unchanged; the native
  QA fixture verifies a new relationship key using encrypted QA Save.
  No production save adapter, run-resume integration or NPC heal acceptance
  yet. Existing native run snapshots include all heroes; future work must
  distinguish transient guest from persistent party and restore it correctly
  before enabling this in normal runs.
- Native test positions the player near the real event as a controlled
  fixture and then uses actual combat/autopilot. It never sets enemy HP,
  calls die(), simulates victory or claims manual navigation.
- The installer is dedicated to the disposable QA runner. No autoload,
  normal installer modification, release, APK identity change or Web deploy.
- Wave 44 still has open reward/identity/translation issues; no merge of
  unverified Wave 44. Native rescue work starts from release plus W45-01.

Acceptance: actual composed female sprite, stage/mode guard, three native
enemies and death callbacks, real midrun bot registration, movement, no
permanent recruitment before personal quest, legacy roster unchanged and
QA save reload. Native integration and visual screenshots are not verified
until the dedicated run returns evidence. If its source anchor or runtime
gate fails, correct the exact mismatch; do not bypass the gate.

Next: confirm rescue/guest, then native healing + item/kill quest objectives,
safe run save/resume + full-party and repeated encounter tests; connect
native UI and staged activation only after these gates and Wave 44.
