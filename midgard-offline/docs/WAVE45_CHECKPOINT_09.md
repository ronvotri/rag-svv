# W45-09 — Elowen two-map hunt prototype and native map counter

Base 26d5c4e. W45-08 all four workflow runs succeeded:
46809273615 (125 PASS markers, zero errors in all three native processes),
46809273608 (34/34 journal fixture and four Python tests),
46809273605 (selector geometry), 46809273643 (foundation).
Controller target list contained all 11 rows and actual A/B/D-pad passed.

Native spawn contract: payon/pay_fild07 unlocks after prontera; normal spawns
bigfoot, poporing, smokie, spore, wolf. Elder Willow was a stage reference,
not an ordinary spawn; replace proposed Elder Willow objective with Spore.
pay_cave/pay_dun04 unlocks after payon; ordinary spawns bon_gun, horong,
munak, skel_archer, skel_soldier, skeleton, sohee, zombie.

Implemented authored two-leg state model and QA-only native adapter. Provisional
balance: two Wolf + one Spore; two Skeleton + one Zombie. A successful encounter
and conversation recruits a temporary native Archer BotHero (same composed
female identity), quest kills use exact unique owned native enemies, not
global stats, despawn, fake damage or timer victories. First turn-in stays
at one heart; second turn-in at two hearts atomically adds archer to legacy
friends without touching saved party. Confirmed kills persist across attempts;
wrong map/serial/monster and stale/replayed transactions rejected. Save uses
the isolated existing flush path. Add Godot fixture tests and two separate
native processes with their own disk profile, direct map startup and no
forced HP or stage-clear edits. Direct map probes intentionally do not verify
normal unlock progression. Guest mid-run snapshot support and random automatic
normal adventure activation are still NOT implemented; released profile
remains untouched. Existing Mira snapshot guard continues to reject Archer
guest snapshots until a dedicated resume adapter exists.

Selector: audited ro_server_select.gd _draw row geometry; add compact
"Bạn N/M" when title + counter fits without covering native right info.
Preserve the original draw when too narrow. Add a full wrapping counter to
stage_preview.gd show_stage. Native QA emits actual visible script paths,
drawn counter metadata and preview labels; source compilation alone does
not establish the ordinary map screen uses these scripts. If ordinary route
does not show counters, further integration is needed, not a PASS claim.
No deployment/merge/normal save changes. New CI pending.
