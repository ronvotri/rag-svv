# W46-06A — Đồng đội ăn ý (6 tim)
W46-05 journal QA #2 (47192346611): 854/854 PASS. Native story and extended journal acceptance pending.
## Implemented candidate (isolated QA only)
- Mira: extend existing 17% heal to 30% max HP for nearby living ally <=35% HP; 8m range; no second heal system, no revive.
- Elowen: observe actual attributed native hit; label a living enemy for 8s; player's next hit against that enemy +20% damage. No direct enemy HP writes, no permanent stats. Strict recovered damage_enemy/Enemy.hurt source/amount anchors; fail closed if not matched. Controlled fixture tests native hook helper, not natural combat.
- 60 points, actual recruited NPC in starting and live roster, two charges per NPC per run, 30s gameplay cooldown. Charge ledger committed before applying effect; after resume preserve charge cap and restart cooldown conservatively. Mark discarded on resume. No LAN, raid, training, guest or real profile.
- Journal preview of two effects, explicit QA. Tests for threshold, actual roster, independent charges, cap and JSON roundtrip, new run, heal/math, malformed ledger. Native CI scoped separately from story regression.
## Proposed next roles, not implemented
Alden: absorb part of a hit using a verified incoming-damage hook; Eira: brief area control; Riku: rescue by evasion; Mino: temporary supply support; Nao: assist recovery; Cole: interrupt threatening target; Haneul: protective knockback; Kira: feint/redirect threat; Lumi: pet-linked protection. Verify exact native APIs before choosing magnitude or implementing. No same universal ATK/HP buff. 8/10 hearts remain planned.
No merge, release, Web deploy, real save activation. CI pending at authoring; damage source anchor not verified on recovered 0.2.13 until native run.
