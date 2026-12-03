# W45-41 — Haneul native training ring and sparring

W45-40 bdc1dfb Journal 47033457932 SUCCESS 643/643 (56 Haneul).
Native 47033457911 was still in progress when first inspected.
Keep Cole unverified until actual native result.

Haneul native adapter uses actual Taekwon appearance from engine
class body and real BotHero. Direct disposable QA on Turtle Island
only. Native point finder selects training center; two rings show
start radius 1.5m and warning radius 5m. Button arms one bound
pulse, ring turns red with active-simulation 2.5-second countdown.
Paused tree freezes timer. Guest navigation leash near training
center. At pulse end actual player position determines pass/retry;
missed practice pulse does not artificially modify HP. Three
completed drills unlock actual tagged native Heater in 12m arena.
Native combat callback validates exact instance/owner/run, alive
heroes and arena distances, report to mentor unlocks friendship
at 2 hearts. Abort invalid pulse/spar safely, preserve milestones.
Separate RunSave record holds progress/guest HP/level; restart
discards only unfinished live pulse after exact snapshot check
and refreshes disk snapshot, regenerates ring at restored player.
Two-file profile/snapshot refresh is not atomic; fails closed.
Tests: 5 pure snapshot/cancel checks; two native processes for
missed pulse, successful dodge, pause, active pulse save, restart
cancellation, two remaining dodges, real combat and recruitment.
QA positions player at native point-finder locations; no guest
teleport, forced death or fabricated objective progress. Manual
movement, accessibility and final art not proven. No scheduler
activation, normal profile writes, merge or Web deployment.
