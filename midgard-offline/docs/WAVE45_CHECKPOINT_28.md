# W45-28 — Alden defense rules

W45-27 native 46911587333 remained in progress at start. W45-26
journal 278/278, foundation success. Nao native escort still not
certified; do not promote the new alias or activate scheduler yet.

Implement Alden (swordsman/Orc Village) pure rules and spatial tracker.
Derive deterministic scout, raider, commander roles from actual
ordinary stage spawns: lowest, median and highest valid HP. Exclude
dummy, invalid HP, non-map monsters, mini/MVP. Require at least 3
different eligible IDs and map unlock pay_cave. Last enemy role is
a commander in quest terminology, not a new native boss or a buff.
No invented IDs or actual MVP HP changes. Runtime lineup still needs
confirmation from evaluated native metadata. Preserve durable lineup,
fail closed if its species change. Three waves of 2/3/3 enemies.
Require living player and guest within 12 units of a native defense
point; 2 seconds continuous readiness per wave; only actual scoped
quest death evidence counts. Reject replay/wrong wave/serial/species,
missing enemy identity, despawn, out-of-zone or downed guest. Complete
each wave atomically, final wave recruits at 2 hearts. Abandon discards
partial current-wave kills, retains fully cleared waves, no pity.
Suspend can retain verified partial progress; native RunSave adapter
not implemented. Journal shows actual wave progress, scheduler disabled.
Fixture tests use deliberately synthetic monster IDs, not a native
combat claim. Future adapter must track real enemy IDs, continuously
enforce zone and retirement on leaving/downing, restore only missing
targets, and preserve regular rewards/roster. No normal saves, merge
or Web deployment.
