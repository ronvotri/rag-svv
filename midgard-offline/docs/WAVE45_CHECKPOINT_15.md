# W45-15 — isolated Eira research quest rules

W45-13/14 native CI still pending at checkpoint start. Avoid adding any
native dependency or triggering another full native recovery while those
reports are outstanding. Implement the next NPC's isolated rules only.

Eira (Mage, Normal), Payon Cave (pay_dun04): "Thí nghiệm dang dở".
Authored balance decision: 2 independent quest-only crystal pickups
and 2 Horong + 1 Skeleton (stage candidates previously observed).
The crystals are not native inventory materials or monster-drop bags.
Future native adapter must audit exact IDs and actual interactions;
this fixture does not demonstrate their physical placement, combat,
proximity, appearance, joining party or real save I/O.
First meeting 1 heart; only both objective types complete, turn-in
consumes quest crystals and recruits at 2 hearts. Abandon preserves
confirmed progress, no pity. Stale serial, wrong map/species, duplicate
kill/item, corrupt record, existing/legacy pending friend, incomplete
turn-in are rejected. Atomic pure planner preserves native inventory
and selected roster; no ordinary profile writes.

Add regression cases to existing small Godot journal workflow. Eira
module deliberately not included in native installers, journal entries
or scheduler IMPLEMENTED list; native activation remains deferred.
Existing W45-14 gameplay branch unchanged except new isolated module,
fixture runner and workflow. No merge/deploy.
