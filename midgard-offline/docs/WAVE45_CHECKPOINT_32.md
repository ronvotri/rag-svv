# W45-32 — Quest guest native steering

W45-31 journal 46928734654: 409/409 PASS. Native 46928734629:
326 PASS markers; 0 import/runtime script errors. Nao managed
suspend/resume and recruitment both PASS. Direct Nao resume failed
second rally: closest guest distance 6.711, hold only 0.386s, alive.
Alden failed first wave because guest distance 12.044 while player
distance 1.593, both alive. Not a player movement or HP failure.
Prior W45-29 Nao direct passed, but current repeat is unstable.

Correct common cause instead of widening completion radii. Add
temporary, identity/run/stage-bound native goal intent with hysteresis:
Nao returns from >3.5 until <=1.8 when living player is at rally;
Alden returns from >6 until <=3 when living player is in defense zone.
Normal native combat resumes on release. Keep original quest gates
(Nao player 3 / guest 7 / continuous 2s; Alden both 12).
Patch existing BotHero goal chain at prior Festival-proven raid_goal
anchor. All guards restricted to isolated QA, ordinary adventure,
marked guest, never player or ordinary party. No teleport, HP edit,
enemy death grant or progress mutation. Clear on pause, phase change,
failure and managed retirement. Anchor drift must fail closed.
Telemetry counts native guard branch executions; fixture tests test
intent metadata, not physics. Actual movement and full native rerun
still pending. Mino journal details integrated but native cargo
objects, drop and suspend/resume adapter deferred to avoid expanding
while shared movement regressions unresolved. No scheduler addition
for Mino/Alden, normal profile activation, merge or deployment.
