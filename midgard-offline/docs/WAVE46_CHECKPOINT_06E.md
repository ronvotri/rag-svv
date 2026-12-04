# W46-06E — Resolve native combat integration blockers
## Confirmed results
- Combat API audit #2 47239721539 SUCCESS, pinned 0.2.13 recovered source.
- Actual incoming method: Player._take_damage(amount: float, world: World, from: Enemy, ...); one HP debit. Wrapper take_damage has none. World.damage_enemy(e: Enemy, base: float, ...), final e.hurt(amount, push). No explicit typed Player in this signature. World._hitscan_hit, _combo_hits, backstab_hit, charge_attack, hitscan have typed Player+Enemy inputs. World.apply_status(e: Enemy, kind: String, duration: float) and Enemy.set_status(kind: String,duration: float) exist; supported status semantics still need validation.
- Recovery #2 47239721405: input access fixed, runtime failed loading support script due to two bool inference errors (weakened and pet_guard).
- Combat and defense attempts 47239721489/47239721389: fail closed at previous unverified anchors.
## Changes
- Explicit bool types and safe cleanup. Recovery + pet acceptance reruns independently.
- Defense patch matches observed _take_damage with explicit World/Enemy params and unique native HP debit. Incoming suite no longer depends on outgoing hook; Eira's mark in this probe is controlled, not natural attack proof.
- Outgoing patch derives actor from typed native attack call context for exact synchronous damage_enemy on same target; no guessed source IDs, no arbitrary fallback. If no eligible call is found, fails closed. Coverage limited to matching actual call sites, not all player skills. Existing fixture tests extended.
- Combat audit now reports recognized status-key evidence counts only. Cole/Haneul/Kira still pending; do not implement fictitious controls until native status semantics and tests confirmed.
- 8/11 support candidates, native effect acceptance not certified. No merge, deploy, production save, or release.
