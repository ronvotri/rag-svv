# W45-07 — Complete journal roster and map preparation counters

Base 1084fbb. W45-06 native run 46801597057 failed exactly one marker
in first process: journal_0_actual_eleven_portrait_rows. 50 other checks
passed (including the real initial modal, dim portrait, Payon hint,
Mira quest combat, pickup and suspend), zero script errors. Later
restart/final journal phases were not reached in that run. The previous
W45-04 complete Mira 57/57 baseline remains verified.

Source review: W45-05 roster_ids filtered canonical profiles by
GameData.CLASSES.has(job), although the catalog and atlas have 11 authored
profiles. This can suppress planned NPCs when their native class is absent.
The exact missing IDs were not logged in the failing run; do not infer them.
Fix: all eleven canonical profiles visible regardless of native class
availability. Missing native class disables encounters, invite and legacy
claim; preserve old saved friend/quest data and use explicit job label.
Add missing-class tests and native roster/atlas diagnostics; retain the
strict actual eleven-row gate, not a lower expected count.

Native audit 46801597200 identified show_prep(stage_id: String), the real
ordinary adventure preparation page, with GameData.STAGES[stage_id],
hcol.add_child(lv) and world.set_stage. Inject a noninteractive wrapping
caption after the existing level label using that exact stage key and
existing journal API. No mutation of map selection/unlock/route. Training
uses a separate show_teleporter/_start_training route, and is not patched.
Actual grid/cards in show_server_select's delegated window remain
unidentified; extended bounded PCK-index audit inspects candidate scripts
to locate exact native card hook. Do not claim the initial map grid is
updated until that route is implemented and tested.

Expanded third native process to check actual preparation screens
Prontera/Payon (direct audited menu calls, not unlocking/playing Payon),
correct counts and no Training caption. Test A actually changes selected
friend rather than reselecting the already-selected Mira.
All previous save, recruitment, combat and UI gates retained.

Elowen: prior native stage and composed asset probe still pending because
W45-06 stopped in first process. Design next: hunt together, distinct
from collecting Mira's parcels. Payon Forest first, a follow-up hunt
in Payon Cave after unlocking it. Native monster IDs, target counts,
second-leg eligibility and cross-run guest lifecycle must be verified
before writing objective/loot hooks. Do not enable fake quest or pretend
Elowen is playable. No new asset or arbitrary monster IDs committed.

Only disposable QA installer changed. No Web/PC/Android deploy or normal
save changes. Wave44 and normal adventure auto-activation remain open.

## W45-07 verified isolated result

Commit c44d57f, run 46804371566: SUCCESS, 30/30 Godot fixture checks
and 3 Python source-anchor tests. Added four missing-class portrait/
party/quest safety tests. Native acceptance 46804371595 and extended
selector audit 46804371604 still in progress when recorded; the new
native preparation captions and exact eleven real portrait rows are
not yet runtime verified. No deploy.
