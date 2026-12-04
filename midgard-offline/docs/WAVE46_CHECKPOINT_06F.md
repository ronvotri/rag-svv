# W46-06F — Final three 6-heart support candidates
## Verified before this commit
Journal QA #6 (47251530473): 907/907, zero errors; Python 7+3+3 tests passed. Native recovery, outgoing, defense, status audit and party regression from 39b3522 still running at authoring.
## Added
- Cole: Hỏa lực yểm trợ, ranged hit on an ordinary monster near a wounded ally (<=50% HP), stun candidate 1.5s.
- Haneul: Mở đường, melee hit when an ally is crowded by >=2 enemies, slow candidate 2.5s. No fake push or teleport; this differs from previously proposed knockback.
- Kira: Nghi binh, hit near an ally <=40% HP and surrounded by >=3 enemies, blind candidate 3s. No invented aggro redirection.
- All use the existing 60-point, verified-party, two-charge/30s saved ledger. One status candidate at a time per target. Ordinary monsters only; no boss, MVP, dummy or online/special mode. 
- Native gate examines observed World.apply_status and Enemy.set_status, requires exact literal evidence and declared status-related fields written in setter. Missing contract fails closed. Readback after the native call must differ; a rejected native effect can consume a reserved charge in QA, never promoted to production without further validation. Controlled hit evidence tests native status readback only, not natural attack, movement, interrupt or hit-rate behavior.
- Eleven authored candidates now have journal previews; the three control previews explicitly say not unlocked pending native verification. All remain QA-only. Native outgoing attribution, incoming and recovery still require successful CI. Control6 dedicated suite independent of those hooks.
- No changes to production save, merge, export or public Web.
