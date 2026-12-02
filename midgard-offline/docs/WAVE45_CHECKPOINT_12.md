# W45-12 — actual world selector and native lifecycle integration (isolated QA)

Verified W45-10 native run 46812916996: 165 PASS markers, six processes.
Elowen real first kill, native suspend, restart, same guest HP/level/identity,
only two remaining targets, turn-in and Cave completed. Direct map fixtures
logged native_unlocked=false; no ordinary unlock claim. W45-11 journal
46813725937 passed 96/96; foundation 46813725985 and selector audit
46813726101 passed. Runtime evidence confirms world_select.gd actual picker.
Audit confirms _map_card(sid), map-code label, stage button; native World
start_run running=true, _end_run(victory) running=false, enter_town running=false,
and RunSave.resume start_run anchor.

Implement an isolated QA runtime attached to World only with
--offline-test --friend-encounter-qa --friend-schedule-qa and test profile.
After native start and opening pauses, validate ordinary/exported/unlocked
map, exclude online, training, festival, tower, raid, morroc and showcase,
compute real native roster, allocate monotonic serial and persist choice.
Mira/Elowen adapters adopt the persisted active run rather than reroll.
Existing direct slice tests remain unchanged. Native RunSave snapshots
include the schedule even if no encounter, no guest, or no kills.
Resume matches stored decision; refuses mismatches/old unscheduled snapshots
or a newer guest checkpoint without matching hero snapshot. Town departure
preserves matching suspended run; fresh adventure closes abandoned prior
run without pity; native end passes victory and ordinary eligibility.
No normal profile activation. This does not yet prove automatic Elowen
on legitimately unlocked Payon, nor manual controller interactions,
victory-based pity in a real native battle, or every suspend edge case.

Fix actual world selector by extending existing map-code label with compact
counter, not increasing card row count or changing stage route/locks.
Native QA must see actual visible Prontera counter and verify real factory
for locked Payon (not claim visible locked region traversal).
Add two separate native processes on a third isolated disk profile:
ordinary first Prontera start, guaranteed Mira without manual adapter call,
suspend before meeting, native resume with same decision, abandon by
discard/town, start again with next serial. Keep previous 165 checks.
Python source tests and native acceptance pending. No deploy/merge.
