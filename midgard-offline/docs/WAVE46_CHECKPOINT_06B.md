# W46-06B — Defensive support candidate
W46-04 extended Native QA #2 (47191707256): SUCCESS, real journal after profile reload. W46-06A isolated journal 868/868; native support/story pending at authoring.
- Added Alden (35% damage reduction on a hit >=15% max HP, within 5m), Riku (70% damage reduction for a dangerous hit, within 6m, not guaranteed survival), Eira (mark a monster she damaged for 6s, next attack on a living party member reduced by 25%).
- Eira temporarily uses enemy-specific attack weakening instead of a guessed AoE slow API. Riku uses damage mitigation rather than modifying native dodge probability. No permanent stats, no direct HP restoration after death.
- Same 60-point/recruited NPC/ordinary offline QA guard, 2 charges and 30s cooldown per NPC, saved charge ledger. One incoming effect per hit, priority Riku > Alden > Eira. No self-assist for defender. Weak marks not persisted; charges are.
- Strict Python candidate patch only on unique Player.hurt with explicit Enemy parameter and unique simple final HP debit. Reports counts, rejects drift; current recovered API not yet verified. No claim native hook installed until CI passes.
- Rule fixtures and authored patch tests, dedicated native defense workflow. Controlled native helper calls are not natural combat verification. If incoming contract fails, inspect safe metadata and adapt exact native path rather than weakening checks.
- Five NPCs now have candidate support rules; remaining six unimplemented. Production and Web unchanged.
