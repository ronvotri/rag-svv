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

## W48-03 — native startup fullscreen (owner request)

Android already exported with screen/immersive_mode=true. Windows launcher had no fullscreen startup argument and the native build did not impose it. Both now require Window mode 3 in the native export project; Android verifies immersive preset and reasserts mode on application resume/focus. Windows launcher adds --fullscreen before user flags, and the native-only autoload reasserts once after startup, offers F11 and an Options/Game toggle without changing Save. Web project and browser fullscreen are untouched. Native package verification requires configuration proof; Python tests check native-only scope, preserving profile/dimensions and idempotency. This is configuration/source acceptance, not actual device visual verification. No changes to the ten gift codes or rewards.

## QA #4 correction — 09/12

Run 48058713619: pure rules COMPLETE errors=0, totals 66000/17/17/2/2 and 10 claims; native import failed at the two giftcode SVG preload sites in ui_accessibility.gd (other failures cascaded). Use generated ImageTexture, shared by selector, town and artist replacement; no new import dependency. Run 48058713552 localization unit tests failed because global observed-ID additions polluted isolated dictionaries; scope those additions to the real project catalog, add targeted regression. W48 workflow runs localization + native fullscreen config tests before native integration. No release or save changes; no weaker assertions. Native errors now include bounded diagnostics for authored giftcode/accessibility/fullscreen scripts.

## Nghiệm thu nhánh và phát hành 243009

Source 73260e1e6fa9da3005c85269dba239af32972586. Workflow 48144168903, job 147753506116: success. 42 localization tests, 2 native configuration tests PASS; GIFTCODE_QA COMPLETE errors=0 and ten receipts, totals 66000/17/17/2/2; all 11 W48 markers PASS, both candidate phases returncode 0, import_script_errors=0, runtime_script_errors=0, failed_phases=[]. Artist replacement and exact Spanish strings tested as targeted fixtures; full native storefront click path and physical fullscreen not yet accepted. Legacy workflow 48144168833 fails obsolete upstream PCK pin; retained current release workflows use independently hash-pinned input. No gate bypass. Advance version to 0.2.13-vv48.1 sequence 243009, trigger Web and native beta release from default branch. Verify deploy and signed assets before claiming public. All codes/rewards unchanged, no Save migration or identity change. Do not promote stable until owner acceptance.

## W48-05 — remove the online Shop HUD box entirely

Owner screenshot of 243009 showed the original Shop label beside Music after its callback/tooltip had been replaced; owner explicitly requested removing the box instead of renaming it. Retire actual native town HUD store controls (hide, remove focus, disable, disconnect pressed, visibility guard), retain separate Giftcode on selector/town menu/L3. No automatic redirect from retired storefront, no impact to wardrobe or NPC shops. New mandatory candidate tests must identify a real retired native town shop, prove it is hidden and inert, and prove it remains hidden on show(). Replace previous artist-button rename fixture with hide fixture. No change to code catalogue, rewards, save, version, release branch or updater until QA. Full native UI and actual deployment still require acceptance.

### W48-05 QA #6 acceptance and release 243010

Source 9af0ed0c94209f8c514e712506a142423f26c55a. Workflow 48343685051 job 148444797778 completed success on 2026-12-09. Verified w48_native_town_shop_hidden, w48_native_town_shop_stays_hidden, w48_artist_button_hidden, all giftcode and cloud/locale checks. 42 localization and 2 native config tests passed, GIFTCODE_QA COMPLETE errors=0, both candidate phases returncode=0, import/runtime script errors=0, failed_phases=[], 41/18 markers. Retain every release gate. Advance sequence to 243010 version 0.2.13-vv48.2 with no runtime source changes after this QA. Trigger existing Web/native beta pipelines, verify actual production deploy and signed release before declaring public. Stable promotion remains subject to playtest/install-over acceptance; no changes to codes, rewards or save identity.
