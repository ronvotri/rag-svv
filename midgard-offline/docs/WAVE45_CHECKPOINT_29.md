# W45-29 — Nao formation and Alden native defense

W45-27 native 46911587333: 277 PASS, 13 prior processes passed,
zero import/runtime script errors. Nao creates real Super Novice
with correct composed appearance on unlocked Prontera; 3 native
rally points. First arrival failed: guest nearest distance 5.2813,
movement 234.96, alive. Do not mark native escort complete.
Maintain player radius 3, provisional guest leash 7 for native
formation; both alive and continuous 2 seconds, same ordered
waypoint. Additional fixture assertions and live telemetry; ring
matches player radius. No guest teleport or input replacement.

W45-28 journal 46912502402: 335/335 including 57 Alden checks.
Evaluated native Orc map (gef_fild14, unlock pay_cave):
orc_baby 18 HP, orc_archer 34, orc_lady 42, ork_warrior 44,
orc_zombie 60. Deterministic lineup is orc_baby / orc_lady /
orc_zombie, no MVP or invented IDs. Implement disposable native
Alden adapter with original BotHero, distinct swordsman look,
native death observers, defense ring and manual wave start after
continuous readiness. Leaving/downing during a live wave fails
the wave, preserves only earlier clears, no reroll/reward enemy
replacement. Suspend stores separate guest and confirmed partial
wave progress; resume regenerates zone around restored player
and spawns missing targets. Two separate Godot process fixtures
test real combat and disk restore. Player placement and autopilot
are QA controls; no forced enemy deaths. Direct Orc fixture does
not prove natural map unlock or manual gameplay.
No production activation, merge or public deployment. CI pending.
