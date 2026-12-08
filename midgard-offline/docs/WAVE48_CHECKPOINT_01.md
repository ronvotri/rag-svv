# W48-01 — Giftcode miễn phí

Base release 243008 (ce36f45). Owner asked 2026-12-08 for Pokémon Chuyển Sinh-style Giftcode and ten community codes, then Web/PC/Android build.

- Reference: PKMSVV feature/giftcode-qa-20261208 at 4768398ab825005f6433cf1b8e4fc8fe94f8cec6, local transaction, normalized hashed codes, receipt per reward group. Ragnarok phase 1 uses a bundled ten-entry catalogue; no remote signed catalogue, personal profile-bound codes or date expiry yet.
- Prontera native menu Giftcode, and L3 controller menu; line entry, paste and optional in-game controller character keypad. Only out of battle, no active/pending co-op or import. No payment or donation eligibility. No code grants quests, friendship, cards, boss admissions, points, Poring/Legendary coins or other progression rewards.
- Canonical native zeny/materials/stats + settings.svv_giftcode_claims_v1 receipt in one encrypted atomic flush; fail closed on malformed ledger, caps or failed Save. Legacy saves have no receipt ledger and are accepted. Independent codes each claim once. Plaintext welcome code in isolated QA, other nine digests only. Total 66,000 Zeny + 17 Oridecon + 17 Elunium + 2 Enriched Oridecon + 2 Enriched Elunium, balance provisional. No expiry.
- Offline receipt is not online anti-cheat. Restoring an older external backup or running independent copies can replay old codes; current explicit Save import semantics unchanged. Keep namespace, signing identity and no-donation policy.
- Require pure rules QA (all ten, malformed/duplicate/overflow, failed flush) and actual Godot candidate integration (menu, keypad, encrypted Save reload, duplicate/invalid). Both existing Web and native release gates require new markers. No publish until branch QA succeeds. Device keyboard/touch/controller and concurrent Web tabs require separate acceptance.

## QA #1 correction

Run 48006243237 stopped before invoking Godot rules: runner referenced sys.executable without importing sys. Restore the missing import; retain all QA gates. Independently recalculated all ten SHA-256 hashes against the exact codes supplied to the owner and Sheet; all match. No reward or code changes.

## W48-02 — screenshot feedback 08/12

Public remains 243008. QA #2 48032605154 passed duplicate/cap/retry but failed aggregate preservation. Independently verified all ten code SHA-256 digests and sums; no code or reward change. Normalize class comparison through same JSON roundtrip and log totals. Add Giftcode on class selector toolbar and retain town/L3; redirect identified artist storefront and hide its legacy dialog; preserve wardrobe and in-game shops. Hide only exact cloud heading and three-row card; keep local backup/import. Translate exact Spanish tooltip and Se busca sign. Require new candidate markers for class entry, actual Options heading and targeted shop/translation fixtures; actual storefront native click and physical devices not yet verified.
