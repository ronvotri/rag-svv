# Wave 42 — integrate entry progression without losing Wave 40 visual fixes

Production base bbf5427e86af0f52839dcf32bdc4671605cd6de8. Separate staged progression branch 0de0d0c45da4586da43cb2260b8d9d6b559456ef
contained admission ledger, build-time native templates, preliminary 3x raid HP,
Emp points/exchange and chest rewards. Combine both on a new branch; do not
change the existing parallel branch or release. Preserve actual boss cards,
Shop/Party translation and Web Save workflow.

Owner feedback: fight over in ~10 seconds, Emp unclear, no branch admission.
- Host/solo pays one collected Bloody Branch per entered World Boss; selection
  and cancel free. Emp 3/day Vietnam time. Display balances and denial in both
  boss menus, keep boss art browsable, do not disable browsing itself.
- Emp result explains actual destroyed targets, damage, points and entries
  remaining; previous provisional reward tiers retained. Native 60s timer.
- Retain staged 3x HP adjustment, not a calibrated final difficulty. Add real
  15s normal-speed opening QA; fail if player or raid ends early, require real
  HP decrease, log the bounded opening telemetry. No forced damage/survival.
- Native Bloody Branch collection is still UNBOUND. Prior audit #44 found
  main.gd _drop_specials, _drop_item, use_branch; further exact callsite/table
  metadata required to decide native storage vs separate ledger and verify
  pickup. Do not enable candidate publishing or release until real pickup
  tested, not a seeded test balance. A crash after debit is not auto-refunded.
- Candidate workflow deliberately excludes Wave 42 until pickup is wired.
  Run metadata preflight and existing ledger/reward fixtures only. Actual
  graphical/native/browser acceptance still outstanding. No live Save edits,
  production publisher changes or automatic publish.

## Boss phase prototype
- 70% HP: shield, 2.5s warning, 3 native adds. Kill all to remove shield.
- 35% HP: repeat with 4 adds. Final phase adds up to two reinforcements every 15s, no stacking unbounded waves. Keep native attacks and 240s time limit. No forced healing or artificial damage; final "Cuồng nộ" means wave pressure, not unverified attack-stat changes.
- Damage-floor hook only on the active local boss. Unexpected lethal bypass or disappearance of required adds aborts without victory. No adventure loot from adds. Host-only spawn, token-bound banner for guests; LAN actual replication and UI still unverified.
- Summon IDs are provisional aliases. Require exactly one native numeric-HP table and valid themed roster before charging a branch; audit the exact keys and native API in preflight. Pure rules QA covers sequencing, not game combat. Need native pickup, all six rosters, real phase transitions and full native/browser acceptance before enabling the candidate or publishing.
- ×3 HP remains provisional; do not call difficulty balanced until real duration is observed.

## Independent fixture and native phase acceptance
- Separate branch-only CI downloads the pinned public Godot engine, no game archive. It runs authored rules and the actual phase adapter against explicit fixture World/Enemy/table classes, including the exact HP patch, token validation, two shields, seven kills, bounded reinforcements and unexpected despawn. It proves neither upstream IDs nor native combat.
- Add a separate actual Baphomet playtest after prior progress comparison. Native autopilot at normal speed, selected party, real fight timeout, no injected HP or damage. Require native roster resolution for all six, visible shield with native adds, both mandatory waves cleared, no invalid adapter termination or sub-15-second fight, and victory receipt vs defeat without reward. Log duration, HP and real spawn/kill counts. No candidate enabled yet: real Bloody Branch collection is still unresolved, and these new engine checks have not run on the recovered client. 90–180 seconds remains a design target, not a passed assertion.

## Native branch binding attempt after successful independent raid QA
QA Raid #1 completed 44 phase/adapter fixture markers with zero failures, not native combat. Preflight #45 found exactly one use_branch call in World._collect, and the use_branch(kind, by) parameter contract. No branch key was found in the audited material table.
Stage an exact source-checked callsite hook. Preserve the native summon and grant one additional stored raid admission per eligible collected Bloody Branch. This is a provisional balancing choice, not a second drop. Host/local NPC may credit; no guest-side, training, Emp, raid, town or Dead Branch credit. Duplicate references are rejected in the same adventure; same-content distinct pickup objects count independently. No native item fields or saved profiles altered except the additive entry ledger. Native source patch fails closed on unknown signatures, unknown pickup identity, additional callsites, changed summon semantics or actual native material support. Preflight dry-runs the transform on recovered source and reports only contract evidence, no recovered source. Cross-crash/reload duplicate safety, actual collection/reload, native roster and phase combat remain unverified. Candidate/release still disabled until verified. No automatic release.

## Exact native roster binding and private acceptance
Preflight #46 verified MONSTERS as the native spawn table and confirmed every listed themed add ID. Removed unmatched aliases deviruchi and mantis. All expected rows now must pass a numeric HP check; no substitution. Added distinct bounded authored formations (ring, flank, pack, wide ring, paired groups, staggered ring), not fabricated boss-specific attacks. Native phase/attack APIs remain unchanged. QA Raid #2 passed all branch eligibility and duplicate fixtures. Start a branch-only private native acceptance run without retaining or publishing the resulting package; only metadata artifacts. The exact pickup transform is required during install and fails closed; preflight #47 still checks its native source contract. A passing private run does not prove actual adventure pickup or authorize a public deploy. Existing candidate publishing branch and production stay unchanged.

## Native Raid #1 failed; corrective pass
Exact 573f23b run 46450297128: engine import and six native rosters succeeded, Emp and admission succeeded, zero script errors. The 15s opening and unchanged adventure progress checks failed; complete phase playtest was skipped by the earlier failure. Existing bounded report did not identify the reason or changed field, so no exact root cause asserted.
Corrections: preserve selected party, prioritize healer/tank in empty raid slots, equip otherwise unbuilt raid NPCs with their own native starter templates (no saved build writes). Use a dedicated session token independent of mutable native training/festival flags; only legitimate host admission/guest start creates it. Close receipt/town cleanup even after early defeat. Intercept premature native kill of a positive-HP raid boss; reject victory without final-phase proof. Mark raid as not eligible for normal banking and guard only native Save.add_stat during the scoped combat; authored reward transaction remains separate. This is a targeted preventive fix, not evidence of the precise leaked field. Exact void signature required, no blanket rollback. Capture reason, real elapsed time, HP, native state, phase/spawn/kill counts and changed field/stat names in metadata. Keep 15s survival assertion and all original failures fatal; allow the full phase probe to collect evidence even when opening fails. Re-run private native acceptance. Production remains untouched.

## Native Raid #2 preparation failure
Run 46454311550 failed before import (recover/prepare only, zero native gameplay markers, ValueError). Independent rules #4 and preflight #49 succeeded; the earlier native build reached runtime. The newly introduced strict Save.add_stat void-signature hook is a suspected preparation blocker, not a confirmed cause. Make only this speculative preventive guard conditional on the verified void/no-value-return contract; unknown/typed-value methods remain byte-identical. Partial hooks and mandatory Enemy.hurt damage floor still fail closed. Keep the original native Save/progress comparisons and combat assertions unchanged: a missing optional guard must never excuse a mutation. Preflight and native build now record the exact bounded signature contract, guard availability, last authored preparation step and authored traceback frame metadata. No raw recovered source or private exception logs exported. Re-run private native acceptance, not production deployment. All prior gameplay changes retained. Actual pickup/reload and full combat acceptance still outstanding.

## Native Raid #3: real balance correction
Run 46464274038 on f933630 completed actual game combat with both mandatory shields and all seven native adds defeated, verified reward and zero script errors. Two real victories lasted 9.247s and 8.406s, with no observed player HP loss. Earlier unchanged-progress failure was a successful early victory receipt (only zeny, materials, stats.zeny_earned changed), not evidence of save corruption. The native stats setter was not recognized; no broad Save rewrite is justified.
Provisional balancing: boss native HP multiplier 3 -> 12; a local raid-only soft burst-resistance budget (3% initial HP, 1.2% max HP/sec recharge; excess actual damage remains positive at 2%). Weaker damage stays unmodified when allowance is available, no time gate, forced healing, fake enemy hits, or ordinary enemy damage change. Escorts have a minimum spawn HP of 3% boss HP and a separate softer resistance (20% allowance, 15%/sec, 8% overflow). Clear all metadata at end. Original boss attacks and timed final reinforcements remain. Values based on two observed Baphomet fights, not proven balanced across classes or other bosses. Initial full native victory gate is 45–245 real seconds, with actual party HP loss required, all phases/real kills retained; intended play target remains about 90–180s, not a guaranteed duration. Immediate cancellation and actual full victory are separate QA cases. Compare exact award against the pre-battle profile/reward plan, preserve all other progress/builds/roster and verify encrypted reload and replay rejection. Still no release: actual Bloody Branch pickup, meaningful enemy attack pressure and full native/browser acceptance need proof. No additional native damage API guessed.
