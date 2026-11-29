# Wave 37 — Việt hóa bổ sung nền 0.2.13

Mốc: release b027d2b, Publish #23 đang phát hành. Phản hồi người chơi:
NPC và thanh nút vẫn giống bản trước trong khi Publish chưa deploy;
màn hình nâng cấp Kafra còn các chuỗi tiếng Anh. Đợt Wave 36 chỉ sửa UI
và dịch một số nhãn; không chứng minh đầy đủ Việt hóa 0.2.13.

Batch 064 dịch đúng 5 chuỗi nhìn thấy trong ảnh: Secret of the Runes,
Wandering Kafra, Root of Life, hai mô tả nâng cấp. Giữ nguyên các bản dịch
và số liệu phiên bản trước (batch 020); Root of Life mới dùng 250 quái/cấp,
+3 HP mỗi 10 quái sau mốc, 1250 ở cấp tối đa. Các chuỗi bổ sung cho tr()
được giới hạn đúng các khóa UI đã thấy, không sửa dữ liệu nâng cấp.

Đợt rà catalog dùng direct 0.2.11 + patch ghim 0.2.13 của repo, so ID và
English trước/sau để đếm chuỗi mới/đổi còn thiếu. Bảo toàn tên skill,
item, card, pet, chỉ số và tên riêng theo TRANSLATION_POLICY. Chạy
localizer thật trên project tạm và đối chiếu cả 5 mục qua ID gốc;
nếu không khớp catalog thì báo rõ, không tự công nhận runtime.
Chỉ xuất số liệu và danh sách tối đa 24 khóa UI liên quan cần rà tiếp,
không xuất catalog gốc đầy đủ, tài nguyên, Save hay credential.
Các cụm Se busca/Socket Enchant cần đối chiếu ngữ cảnh, không đổi tên
người chơi giả lập hoặc tên riêng chỉ vì chúng không phải tiếng Việt.

Chưa kiểm thử ảnh màn hình nâng cấp runtime. Chưa deploy đợt Việt hóa;
không cắt ngang Publish #23, không quay lại pipeline legacy, không thay
domain hoặc namespace Save. Sau source review, sửa các khóa xác minh
được rồi chạy candidate 0.2.13 và kiểm tra màn hình trong game.

## Đợt hoàn thiện Prontera + UI
Publish #23 b027d2b đã hoàn tất 08:51 UTC ngày 29/11/2026. Sau phản hồi lặp
lại, nhánh feature/town-ui-final-wave37 tiếp nối cả bản release và batch 064.
Không phát hành lại trước khi kiểm thử. Khóa sprite review trên Web; giữ
nhiệm vụ và chiến đấu của NPC. Ẩn tức thời trước queue_free và chặn tương tác
Mira khi tắt. Thanh nút trong town dùng bố cục hai cột ưu tiên bên phải dưới
hàng native; kiểm tra rect trong cùng tọa độ viewport qua canvas transform,
thử một cột nếu chật. QA quét cây scene thật tìm tất cả node bạn bè (không
chỉ registry), kiểm tra va chạm và bounds trong Prontera ở năm kích thước,
kiểm tra lại sau resize. Không coi thử nghiệm kích thước Xvfb là thiết bị
thật. Chạy đồng thời live Web QA đọc manifest #23 và candidate 0.2.13;
chưa kết luận pass cho tới khi log thực tế có kết quả. Rà catalog còn chờ
QA #26 trên nhánh localization, sau đó tiếp tục các khóa thiếu xác minh.

## QA #26 / Candidate #10 / Live #4
QA #26 verified all five batch 064 entries against recovered 0.2.13 IDs.
Catalog: 8585 IDs, 5207 authored Vietnamese entries, 877 protected English,
257 added/changed IDs without translation, 2506 total nonprotected fallback
or identity entries (not all necessarily translatable prose). Batch 065 adds
11 exact reported missing keys for Altair, bonus maps, Fire Wall, Rogue and
Sniper; source recheck pending. Next review bounded prose and short-entry
counts; do not claim whole catalog complete or translate item names blindly.
Candidate #10 failed at import/build (18 script errors). Prior probe hid the
locations; now record sanitized paths/lines and authored error categories,
simplify viewport bounds and typed layout array construction. The exact
compiler root cause is not yet established. Live #4 verified published
b027d2b manifest + all 11 static files and engine menu on cold/warm startup;
offline cache marker was missing. Hold final stream bytes until cache write
and readiness bookkeeping settle, preserve quota/early cancellation behavior.
Browser QA explicitly awaits the marker, not an async predicate. Regression
covers a delayed cache write and cancellation immediately after all bytes.
No release ref or save path changed. Re-run candidate and localization QA.

## QA #27 / Candidate #11 / Live #5 — follow-up
Candidate #11 (1245cb5) completed with zero script errors, native acceptance
required by build-local-mvp-web-preview.py, Web export and isolated Chromium
cold/warm/offline startup. Live #5 confirmed b027d2b only; no new deployment.
Native acceptance is not physical phone/browser combat acceptance. QA #27
verified 11/11 batch 065 entries: 5218 authored, 877 protected, 246 changed/new
IDs missing, 2495 raw nonprotected missing/identity IDs. Raw missing/identity
counts and authored counts overlap for explicit identity translations; do not
sum them as disjoint groups. 158 unique prose candidates, 80 short IDs.
Batch 066 adds all 24 keys reported by QA #27, covering bonus maps, stats,
skill descriptions, account recovery, and NPC/UI text. Preserve skills,
Poise, numeric mechanics, printf arguments and escaped percents. New QA must
verify 065 and 066 against recovered IDs. Export probe now reports authored
native/class/controller acceptance and town marker summaries; removes a
shadowing local re import that could break failure diagnostics. No gameplay
balance, Save, release ref or deployment changes. Physical device review and
runtime localization/screenshots remain pending. Dark Lord HP recipient and
Ninja throw mechanics remain phrased conservatively pending gameplay review.

## QA #28 / Candidate #12 / Live #6 — batch 067
Candidate #12 (effc687) passed import/export (0 script errors), native
activity (44 markers), class navigation (29), controller UI (234), and
isolated browser cold/warm/offline restart. Native town tree checks found
no authored friend visuals, nameplates or fallback buttons; toolbar had
no native control overlaps at 1280x900, 1280x720, 960x540, 640x360, 390x844
and after restoring viewport size. This is not physical-device QA.
Live #6 checked b027d2b, not the new candidate. No deployment.
QA #28: batch 065/066 verified; 5242 authored, 877 protected, 222 new/changed
missing, 2471 raw missing/identity, 134 prose candidates and 80 short IDs.
Batch 067 adds 23 of the 24 reported keys; defer "Those that attack deal
double damage." until its referent is known (do not assume summons).
Keep skill/card names and the exact numeric mechanics and printf arguments,
including %.2f. Account recovery and device-link wording match existing UI
labels; translation of the original crash-report prompt does not enable it.
Next source review returns at most 48 new prose keys and 12 short UI-like
candidates, with separate identity count to avoid overstating localization.
No protected names, gameplay, Save, production pin or release ref modified.

## QA #29 / Candidate #13 / Live #7 — batch 068
QA #29 verified batch 067: 5265 authored (5260 nonidentity), 877 protected,
199 new/changed missing, 2448 raw missing/identity. Candidate #13 native
activity/class/controller acceptance passed; export 0 script errors. Browser
cold start reached class_select and both binaries returned HTTP 200 from SW,
but complete offline-ready marker was absent after the existing timeout.
Do not treat the visible menu or ERR_ABORTED as cache acceptance. Candidate
failed; live #7 still checked only b027d2b. Root cause not established.
Batch 068 adds 53 of 55 distinct reported prose/UI keys, with two deferred:
"Those that attack deal double damage." (unknown referent) and "Simple map"
(unknown UI context). Preserve exact printf, numerals, leaderboard formula,
line breaks and named skills/items. Original online/account/crash-report
text is translated only; no online or telemetry features enabled.
Browser QA now records read-only cache marker/version, expected/present and
missing shell/part counts, and storage quota/usage on boot failure. No retry
masking, weakened acceptance, cache deletion, Save or production changes.
New localization gate verifies batch 065–068 against recovered IDs.

## QA #30 / Candidate #14 / Live #8 — batch 069
QA #30 verified 53/53 batch 068 entries; 5318 authored (5313 nonidentity),
877 protected, 146 new/changed missing, 2395 raw missing/identity, 64 prose
candidates and 74 short IDs. Candidate #14 (6c72eca) passed native QA,
export with zero script errors and all cold/warm/offline browser phases.
The #13 missing marker did not recur, so its root cause remains unknown.
Live #8 checked b027d2b only. No deployment.
Batch 069 adds 44 of 49 exact reported keys: gear/star transfer, music,
map grid option, UI/rooms/trade and Poise. "Simple map" now has a plausible
related floor-grid description; translate conservatively, verify in-game.
Defer one ambiguous combat sentence and four Soul of... equipment-like
names pending exact context, not a declaration that the names are protected.
Report those separately and expose up to 24 other short-label candidates
for classification; keep all unresolved IDs in missing counts. New gate
verifies 065–069. Preserve gameplay mechanics, placeholders and commands.
Candidate browser QA now requires a second independent cold load with exact
cache marker and diagnostic counts. No retry bypass and no extra public
site load. This tests intermittency, does not fix or establish its cause.
No Save, telemetry, gameplay balance, release ref or production changes.

## QA #31 / Candidate #15 / Live #9 — batch 070
QA #31 verified 44/44 batch 069 entries; 5362 authored (5357 nonidentity),
877 protected, 102 new/changed missing, 2351 raw missing/identity. Candidate
#15 (b620289) passed native acceptance, export with zero script errors,
all browser phases and the independent cold profile. Independent profile
had 47/47 PCK parts, 3/3 WASM parts, 11/11 shell files and the exact ready
marker. The earlier intermittent cache failure did not recur; root cause
remains unconfirmed. Browser #9 verified b027d2b only.
Batch 070 adds 36 of 40 reported keys: Altair's Star Transfer dialogue,
trade and account UI, stat labels and short UI messages. Leave Aruna,
Chord!, Cornered! and Fast unresolved until context is known, along with
the prior five deferred keys. Preserve Ymir's Heart, MVP, Valkyrie,
Star Crumbs and printf formatting. Online/cloud messages are translated
original text only; no online, telemetry or account functionality enabled.
Expose up to 64 other short new keys and 16 unclassified new keys so the
next review can cover the remaining queue, plus bounded source IDs for the
nine deferred terms. Do not count unresolved names as translated or as
protected without evidence. Gate verifies 065–070 against recovered IDs.
No gameplay, Save, production pin, release ref or deployment changes.

## QA #32 / Candidate #16 / Live #10 — batch 071 (release scope)
QA #32 verified 36/36 batch 070 entries; 5398 authored (5393 nonidentity),
877 protected, 66 new/changed missing and 2315 raw missing/identity across
all versions. All 65 distinct remaining new keys were reported (one key
shared by multiple IDs). Candidate #16 (de4e33d) passed native acceptance,
export with zero script errors and both independent cold browser profiles,
warm and offline restart. Diagnostic counts: 47/47 PCK, 3/3 WASM, 11/11 shell.
Live #10 verified the published b027d2b only. No deployment.
Batch 071 translates 55 of the 65 distinct remaining new keys, including
room/party UI, Star Transfer labels, gear sales, alerts, half-HP statistics,
Chord!, Cornered! and Fast (source IDs ¡Acorde!, ¡Acorralado!, Rápida).
Keep HP +%d%% as a language-independent numeric stat, not a translation.
Retain Aruna and four Soul of... name-like keys provisionally in English,
without changing the protected list or counting them as translated.
Four context-dependent fragments still require review: Those that attack
deal double damage.; For its %s tier; Type; When one shows up.
Release review reports these separately from other unclassified new IDs.
Do not block release solely on raw fallback counts from older content, but
review unresolved visible UI and actual device/layout behavior; ensure
candidate and existing save regression gates pass on the release commit.
Physical-device lag, Discord invite reachability and screenshot review
remain manual acceptance gaps. No new gameplay features, Save changes,
production pin change, merge or deploy in this batch.

## QA #33 / Candidate #17 / Live #11 — release quota acceptance
QA #33 verified 55/55 batch 071 keys (57 IDs): 5455 authored, 5450
nonidentity, 877 protected, 10 new/changed missing, 2258 raw missing/identity.
All 10 classified: five name-like, one neutral HP label and four ambiguous.
Batch 072 translates Type (Tipo) and For its %s tier (Por su rango %s)
using neutral wording, leaving two context-dependent fragments, five names
and the neutral HP label. Do not claim complete translation. The original
Spanish source IDs confirm the general meaning but not the exact UI scene.
Candidate #17 (5c20407) passed native and export (0 script errors). Browser
reached class_select but failed offline readiness with 44/47 PCK, 3/3 WASM
and 11/11 shell; quota 850158783, usage 779947604 bytes. Remaining capacity
70211179 is less than a 16 MiB chunk plus existing 64 MiB reserve (83886080).
This is consistent with the existing storage reserve, not proof of a corrupt
PCK or a code race. Do not reduce the reserve or delete player data.
Keep production worker unchanged. Use documented Chromium CDP origin quota
override (2 GiB) only in isolated loopback candidate QA, hold the session for
each clean profile and verify effective quota; public QA remains unmodified.
Require actual complete-cache marker, matching version, disconnected restart,
and independent cold profile with all parts/shell present. Separate deterministic
unit test covers insufficient quota, correct online bytes, no false-ready
marker and cache completion after storage is available in a fresh worker.
This changes the test environment, not the storage available to real players.
Real low-quota browsers may still play while connected but cannot rely on an
offline restart until enough cache capacity is available. Physical mobile,
visual UI and Discord access remain manual checks. No merge/deploy/save changes.

## Candidate #19 — final isolated runtime fixture gate
Candidate #19 on 0056ac9 succeeded: 69/69 JS, 172 Python tests with two
skipped and 9/9 additional Python tests (179 passed, two skipped total).
The quota-reserve regression passed. Both isolated Chromium profiles had
effective 2 GiB quota; cold/warm/offline/independent cold passed, all 47 PCK,
3 WASM and 11 shell files present. The real phone quota is not controlled.
The package artifact wave35-0213-pages-CANDIDATE was produced under the
existing rights opt-in. Localization QA #35 still pending at review.
The two skipped runtime fixture tests are specifically encrypted Save
import/rollback and the native activity adapter. Their test suite runs
before Godot provisioning in CI. The export probe now explicitly runs
both fixture modules using the pinned Godot after provisioning, before
recovering the 0.2.13 project. Fail on zero tests, skips or failure; report
only test counts and status. This also gates the existing release rebuild.
No Save code, gameplay, localization dictionary, player data, release
ref, production permission or deploy workflow is modified. The browser
Save tests remain simulated, not actual device IndexedDB tests. Discord
link is configured as requested but actual invite access could not be
verified; do not claim otherwise. Review actual phone performance and
UI after a successful candidate. No public deployment yet.

## Candidate #20 — fix false-negative runtime summary parser
Candidate #20 stopped at isolated_runtime_fixtures: the encrypted Save
fixture subprocess returned 0, but the gate reported zero tests because
the Python raw regexes had doubled backslashes. This was a QA parser bug;
the activity module and Web export were not reached. Correct the parser,
extract it as a pure function and add regression tests using actual
unittest output for pass, skip, failure, zero tests, missing summary and
nonzero exit. All six cases passed locally with the corrected function.
The runtime gate is still fail-closed; no Save, gameplay, translation,
production permission or deployment changes. Localization #35 still
running at review; require final candidate acceptance before publication.

## Batch 073 — owner-approved final two phrases
QA #35 on 0056ac9 passed all prior batches and confirmed eight new
fallback IDs: five name-like strings, one neutral HP display, and two
context-dependent phrases. The owner explicitly approved the two
remaining translations in chat. Batch 073 uses the approved text verbatim
and adds catalog and placeholder acceptance. The six other IDs remain
English by policy/provisional name retention. No complete-translation
claim, gameplay, Save, deployment or production permission changes.
Require updated candidate and source acceptance before release.
