# Wave 40 — Emp direct entry and adventure MVP progression

Base 5ac9f859a4af257ebc8c8ee731f29f023e407c34; production publish 46379696919 succeeded. Player reported
crash/freeze in the training screen when opening Emp and excessively short
World Boss combat. Previous browser acceptance exercised startup/cache only.

Changes:
- Remove runtime training/auto-level generation of the temporary build.
  Generate immutable native snapshots for all GameData.CLASSES in an isolated
  disposable build profile. Export just the template catalog, not the profile
  or generator scene. Keep the strongest current-class saved build preferred.
  Missing/invalid template fails with guidance instead of starting training.
- Require a real death of the same MVP during ordinary adventure to unlock
  the corresponding World Boss. Only observe an exact native raid identity or
  enemy ID; no training/Festival/local raid/guest-side kill unlocks it. Store
  flags in an additive settings key. No historical kill inference/migration:
  an old save without evidence needs to defeat that MVP again. For Wi-Fi the
  host unlocks entry; guest-side progress synchronization is out of scope.
- Increase native raid HP by 3x once after the existing weighted party
  adjustment. Keep native damage, mechanics, 240-second cap and rewards.
  This is a provisional difficulty setting, not a measured balance result.
- QA covers direct entry at 1x with auto_pick off, never visiting training,
  4 native heroes, retained progress, individual lock persistence, rejection
  before unlock and native boss HP factor. Unlock eligibility in QA is a
  seeded isolated fixture; a full ordinary-adventure kill/unlock remains
  a required additional playtest. Real Web gameplay still needs player QA.
- No changes to production branch, save namespace, source pins or rights.
