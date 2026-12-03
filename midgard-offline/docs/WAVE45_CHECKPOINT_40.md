# W45-40 — Cole art resolution and Haneul martial trial rules

W45-38 f556d0a native 47023351954 SUCCESS 469 PASS, 26 processes,
zero import/runtime errors. Managed Riku completed. W45-39 fa74ea5
Journal 47024407506 SUCCESS 587/587. Native 47024407523 473 PASS,
27 processes, zero script errors; cole_suspend failed at native_sprite
before meeting, resume skipped. Mjolnir exported and unlocked;
all previous gameplay groups including managed Riku passed.

Root cause in current source: _first_original_sprite excludes
gunslinger (and taekwon) from supported candidates, returning empty
before composition. Resolve real engine class body and exact
gender-specific sprite for gunslinger/taekwon, same approach used
for super_novice. Do not guess assets or substitute other class.
Audit actual body, weapon, head and selected sprite for remaining
three classes in native loader. Cole diagnostic and required asset
check; actual sprite availability and combat still require CI.
Update stale journal quest-type hints for Riku/Cole/Haneul.

Haneul (taekwon, Rare, Turtle Island/tur_dun02) pure rules:
three reaction drills, stand within 1.5m of a real ring center,
move at least 5m away by strike after 2.5 active simulation seconds,
mentor alive within 10m. Identity-bound one-shot pulse witness
validates ring, run, attempt, player/guest, paused and finite
simulation steps. Failed pulse resets only that attempt; abandon
retains finished drills, clears in-flight pulse. No direct damage
design implemented yet. Then defeat a scoped native ordinary Heater
(verified map HP36) within 12m arena, talk to Haneul to finish.
No regular mob credit or inventory/party mutation. Two hearts
on final report. Journal details and pure fixture tests added.
Native adapter must bind actual nodes, movement, clock and death,
handle suspend without replaying live ring/instance. Timing and
radii authored provisional, accessibility/manual play not tested.
No Haneul scheduler/native activation, no production save change,
merge, deployment. New CI pending.
