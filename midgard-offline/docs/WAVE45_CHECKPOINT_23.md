# W45-23 — Nao sequential escort foundation

W45-22 journal 46871530772: 221/221, 7 Python tests, no errors.
Lumi scheduler native run 46871530754 pending at checkpoint start.
W45-21 direct native quest 260 PASS, all thirteen processes.

Nao (novice, Normal) at Prontera Field. Implement pure planning and
spatial/time tracker. Three ordered distinct walkable rally points,
6.5–18 units per leg, both actual living heroes within 3 units of
the same point for 2 uninterrupted active seconds. Reset hold for
distance, pause, downed, invalid delta or wrong guest/run. No kills
or item quota; final safe arrival atomically recruits at 2 hearts.
Preserve reached prefix on abandon/new run, no pity for abandon,
no retained hold or old instance/world position. Route geometry
is a sanity check, NOT native navmesh/path reachability proof.
Future native adapter must verify map walkability, bind real
BotHero identity and sample native positions each active frame.
QA tests use synthetic vectors; do not claim actual walking or
native escort acceptance. Journal shows real saved milestone
details only; Nao remains unimplemented in scheduler.
No normal saves, merge or public deploy.
