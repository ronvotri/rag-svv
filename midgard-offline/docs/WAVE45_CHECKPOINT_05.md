# W45-05 — Sổ tay Bạn bè, 10 tim và bản đồ gặp gỡ

Base: W45-04 7e3fbe6. Native run 46798823986 was still running when
this checkpoint was prepared. Do not claim the full resume or quest
delivery gate passed. Keep the independent native workflow running.

Implemented an authored read-only journal model and real Godot Control
row layout, plus a guarded installer targeting the actual existing
offline_assistant.gd modal in a disposable QA project.

- Eleven established portraits and native class IDs, with unknown-name
  dimmed portraits before meeting, map, rumor, rarity and state.
- Ten visible heart slots and numeric 0–10 counter. Rescued/quest Mira
  shows one heart; existing recruited friends show at least two hearts.
  No new relationship or romance inferred from points.
- Real map assignment counts, distinct "met", "friends", "unmet",
  and currently testable encounter count; planned events clearly marked
  not open. Payon Forest has two profiles, but neither encounter is
  implemented yet. Mira is QA-only, not publicly playable.
- Mira's collected bag and kill progress read directly from quest
  record, not global kills. No new menu-based auto recruitment.
- Existing legitimate unfinished legacy quests may finish by their
  old requirements. Existing recruited friends and older extra class
  IDs retain party selection; full party does not replace anyone.
  Inconsistent or unsupported bond state cannot grant new friendship.
- Reuse authored portrait atlas, the existing Friends entry, Back/Esc
  and existing controller modal path; maintain scroll focus.
- Existing normal installer and production assistant unchanged. The
  journal installer is not invoked by production or W45-04 native run.
  UI is a working authored widget in a separate engine fixture; native
  modal compilation/runtime and manual mobile/controller screenshots
  are pending. Destination selector counters still need integration.
- No changes to actual saves, build identity or public release.

QA: separate read-only workflow validates exact patch anchors against
the original authored assistant, actual Godot rows, select/focus,
narrow layout, read-only state, quest progress and legacy protection.
Next: confirm W45-04 native results; apply journal installer in isolated
native build with explicit flags and test the real modal. Then connect
ordinary adventure lifecycle, save recovery, map selector and the next
NPC encounter. Keep Wave 44 open defects on their own PR.

## Verified isolated journal result

Run 46799479319, commit 584995b: SUCCESS. Two source-anchor tests plus
24/24 Godot 4.7.2 checks, including actual portrait tint, focus, row
selection signal, map hint, heart counter and narrow row width. No
native modal acceptance or export. W45-04 run 46798823986 remained
in progress at this checkpoint. No production release changes.
