# W45-30 — Mino cargo foundation without interrupting native CI

W45-29 journal 46916233519: 338/338, 7 Python tests, success.
Nao formation tests confirm player radius 3, guest leash 7.
Native 46916233713 pending behind native 46912502364 at checkpoint
start. Do not replace the pending native run by triggering another
native workflow. Keep changes restricted to pure Mino rules and
journal fixture; no change to installed native journal/adapter.

Mino, merchant/Normal, Orc Village, "Chuyến hàng thất lạc".
Find three distinct scattered crates 8–28 units from a fixed
wagon, at least 7 units apart. Geometry sanity checks only, no
claim of native navigability. Carry one at a time. Pickup within
2.5 units, return to wagon within 3; living actual Mino within
7 of the interaction site. Verified object/run/token scope,
one carry token, no normal inventory grant or consumption.
Returning a crate is independent of pickup and commits delivery
atomically. Being downed resets the carried token with no credit;
abandon retains only delivered crates, no pity. Same-run serialized
carry supported by pure rules; native marker/cargo visuals, drop
placement and RunSave are future work. Final delivery recruits at
2 hearts, no roster auto-equip. Preserve legacy pending quests.
Tests exercise spatial/evidence gates, stale/replay, drop/recovery,
carry capacity, durable delivery, completion and save integrity.
Journal detail function authored, not wired to native UI.
No scheduler enablement, normal save writes, merge or deployment.
