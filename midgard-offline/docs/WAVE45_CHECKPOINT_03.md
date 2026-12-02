# W45-03 — Tiếp tế cho Mira, kết bạn chính thức

Previous verified baseline: eec6c95, native QA run 46781614964 SUCCESS.
19 native acceptance markers, no import or runtime script errors, plus 3
source-anchor unit tests. Original map sprite, native rescue kills, real
midrun BotHero, female hair identity, movement, QA save reload all passed.
QA placed player near event and used autopilot, not manual navigation.

This commit builds the next **disposable** slice:
- Mira rescue => 1 heart => temporary companion => personal quest.
- Quest-only three supply bags. Three actual marked native stage enemies
  must die via the verified native callback. Each death creates a visible
  parcel on the field; proximity interaction collects it, not kill alone.
  These are authored quest items, not a guessed existing RO material.
  No regular item/gear/pet, currency, drop rate or material changes.
- Require all three kills AND three collected bags, then interact near
  living Mira. Delivery consumes quest items and atomically appends
  acolyte to the existing friend list and sets 2 hearts. Saved party
  stays unchanged; temporary guest can stay until run ends.
- Companion heal follows existing 17% HP / 9 s support logic, limited to
  actual live guest and nearby living low-HP allies. QA injury fixture
  is deliberate, not a claim about natural combat balance.
- Checkpoints at encounter start, rescue, quest accept, confirmed kill,
  pickup and turn-in. Native encrypted save, stale-state guard, replay
  rejection. Quest-specific record uses fixed 3 unique tokens; no duplicate
  item credit. Atomic recruitment and preservation tested in fixtures.
- Runtime QA remains explicit --offline-test + --friend-encounter-qa.
  No changes to normal installer, public save paths or release. 
- **Not yet** integrated with native suspended-run snapshot/resume,
  persistent run serial lifecycle, recovery after crash between map
  spawn and checkpoint, legacy in-progress recruitment migration,
  full-party runtime coverage, live menu/10-heart display, or other
  NPC encounters. Partial quest reload is not full game restart.
  Existing roster must not be silently replaced by a temporary guest.
- New map parcel visuals are an authored label + small native mesh;
  not manually visually inspected. Numbers/quest name are provisional.
- Dedicated isolated and native QA jobs must pass before promotion.
  Wave 44 reward regression, remaining translations and broad appearance
  hookup remain tracked in its separate PR #32. Do not merge or deploy.

Next: verify native QA results, connect genuine run save/resume and
safe guest reconstruction, then enable a single ordinary adventure
route with Sổ tay Bạn bè and legacy-quest migration, only after gates.

## Verification at 0fa8d2e

- Rules run 46787199575, job 143140115867: SUCCESS. 71/71 authored
  isolated Godot 4.7.2 checks, 2 stage parser tests. Includes 20 new
  supply quest/transaction checks, not native gameplay results.
- Native run 46787199617: three patch tests and pinned-input fetch passed;
  actual native quest acceptance in progress at checkpoint. Do not infer
  successful quest play or save/restart from isolated fixture results.
- Release branch remains untouched. No export or deployment.
