# Ragnarok: Quái Vật Trỗi Dậy — bàn giao gameplay cho Codex
Ngày 01/12/2026 | Votri Valley | Wave 42 | Ưu tiên bản client Godot gốc

## 1. Mốc tiếp quản (không làm lại từ đầu)
- Repo: https://github.com/ronvotri/rag-svv
- Nhánh nguồn đã PASS: feature/activity-balance-wave42
- Commit gameplay chính xác: `4050cac33e43961011ba8f02c4c5bdbae18c12f6`.
- Nhánh bàn giao: `handoff/codex-wave42-gameplay` (tài liệu + chỉ dẫn AGENTS; gameplay giống commit trên).
- Bản public hiện vẫn là `release/ragnarok-web` tại `bbf5427e86af0f52839dcf32bdc4671605cd6de8`, chậm hơn nhánh gameplay 12 commit tại thời điểm bàn giao. Không lấy public làm nền bỏ mất Wave 42.
- Web: https://rag-svv-web.pages.dev/ ; entry game.html.
- Upstream 0.2.13 (0.2.11 base + đúng một bản cập nhật đã ghim checksum). Godot 4.7.2, GDRE 2.7.4.
- Chủ dự án không hài lòng với tốc độ lặp build và chất lượng gameplay; yêu cầu Codex hoàn thiện trực tiếp. Trạng thái bàn giao không phải bản phát hành cuối. Không có deploy mới trong lượt bàn giao.

## 2. Bằng chứng thực tế đã kiểm tra lại
| Workflow | Kết quả | Phạm vi |
| --- | --- | --- |
| [Web Candidate #31](https://github.com/ronvotri/rag-svv/actions/runs/46559658037) | SUCCESS, exact SHA trên | Full Python (189 + 9), Node (69/69), native gameplay/save 111 mốc, class navigation 29, controller UI 254, export/stage Pages, Chromium cold/warm/offline restart và independent cold cache |
| [Native Raid #5](https://github.com/ronvotri/rag-svv/actions/runs/46559658121) | SUCCESS | Native 111/29/254 mốc; real Baphomet 78.653 s; drop/pickup/reload |
| [Preflight #52](https://github.com/ronvotri/rag-svv/actions/runs/46559658237) | SUCCESS | Ghim nguồn, catalog/contract/fixtures |
| [Isolated Raid #7](https://github.com/ronvotri/rag-svv/actions/runs/46559657977) | SUCCESS | Bộ luật và fixture Godot; không thay thế combat thật |

Candidate #31: Baphomet thắng sau 70.915 giây, HP ban đầu 7,104,240; 3 phase; 9/9 hộ vệ/viện binh bị tiêu diệt; HP người chơi thấp nhất 96.875, tổng HP mất của party quan sát được 1963.6665; không lỗi script. Lượt native #5: 78.653 giây, 9/9, HP player thấp nhất 94.0856, party HP mất 2413.1071. Cả hai dùng autopilot ở tốc độ 1 và hồ sơ QA; không chỉnh HP/damage trong probe combat. Trước tuning đã đo 8.406 và 9.247 giây. Các số mới chứng minh cơ chế hoạt động chứ không chứng minh gameplay vui hoặc boss nào cũng cân bằng.
- Bloody Branch: controlled native drop tại người chơi, game tự thu thập bằng update loop thật. Dead Branch không cộng vé; drop chưa nhặt không cộng; Bloody Branch cộng đúng 1, sống qua encrypted reload, mở picker; helper kiểm thử được xóa trước export. KHÔNG chứng minh xác suất rơi tự nhiên, chống trùng qua mọi crash/resume, hay trải nghiệm trên Save người chơi lâu năm.
- Hủy raid không thưởng/không đổi progress; thắng raid chỉ đổi đúng phần thưởng theo plan; ledger chống replay, encrypted reload, build/đội lưu được bảo toàn. Không kết luận IndexedDB trên thiết bị thật đã kiểm tra.
- UI sáu ảnh sprite boss gốc, gate nút xác nhận, điều hướng tay cầm PASS trong probe. Browser test ở loopback là boot/cache/offline restart, không phải người chơi hoàn tất raid bằng trình duyệt; chưa test thiết bị vật lý.
- Các artifact thuộc Candidate #31: metadata `wave35-candidate-review` ID 15445184348 (hết hạn 2026-12-08 02:39 UTC); package `wave35-0213-pages-CANDIDATE` ID 15446786320 (~624 MB, hết hạn 2026-12-02 02:39:36 UTC, tức 09:39:36 VN). Tại lúc bàn giao cả hai chưa expired. Dùng qua GitHub Actions khi có quyền, không coi artifact tạm là bản publish. Nếu hết hạn, rebuild từ SHA/pin. Chỉ phân phối trong phạm vi quyền hiện có.

## 3. Luật đang có — phải phân biệt với đề xuất
### World Boss
- Sáu boss Baphomet, Osiris, Eddga, Mistress, Maya, Dark Lord. Solo ghép đủ tối đa 4 người/NPC. LAN tối đa 4 slot; host tốn vé, guest không tốn; ưu tiên giữ bạn đã chọn, bổ sung Swordsman/Acolyte khi thiếu chỗ. Native starter template level 80 dành cho nghề không có build lưu; không chép build tạm vào Save.
- Một Bloody Branch nhặt ở Phiêu lưu cấp một lượt săn; hiệu ứng triệu hồi branch gốc vẫn chạy. Dead Branch không cấp lượt. Không nhặt từ Training/Emp/raid/guest-side. Chọn boss hoặc quay lại không mất vé; debit sau callback tải map trước launch. Không tự hoàn vé nếu crash sau debit.
- 70% HP: khiên, cảnh báo 2.5 s, 3 đệ; 35% HP: khiên, 2.5 s, 4 đệ. Hạ hết đệ mới mở khóa đánh tiếp. Phase cuối gọi thêm 2 đệ mỗi 15 s khi đợt trước đã dọn; giới hạn 240 s. Native attacks giữ nguyên. Chữ Cuồng nộ chưa có cơ chế tấn công đặc trưng hoàn chỉnh.
- HP x12 là hệ số thử nghiệm; giáp raid dùng allowance 3% max HP, refill 1.2%/s, 2% damage overflow; đệ có HP tối thiểu 3% max HP boss, allowance 20%, refill 15%/s, overflow 8%. Đây là cân bằng tạm, không yêu cầu giữ tuyệt đối nếu playtest chứng minh nên thay. Đừng tiếp tục bơm HP vô hạn, đóng băng HP theo timer, tự trừ máu người chơi, hay tạo damage giả để ép thời lượng.
- Roster MONSTERS đã xác minh: Baphomet Jr./Wraith; Mummy/Isis/Matyr/Minorous; Bigfoot/Smokie/Wolf; Hornet/Argiope; Andre/Deniro/Piere/Vitata; Evil Druid/Wraith/Ghoul/Khalitzburg. Có đội hình triệu hồi riêng, CHƯA có bộ mechanic độc nhất đã nghiệm thu cho từng boss.
- Thưởng thắng hiện tại: 30.000 Zeny lượt đầu, 15.000 lượt tiếp; ore/enriched và auto-open rương nguyên liệu (70/25/5), deterministic theo token/boss. Trần 5 kết quả được trả/ngày UTC dùng chung sáu boss; host gate trước debit. Không cấp card/equipment chưa xác minh native acquisition.

### Emp
- Native Festival 60 giây. 3 lượt host/solo mỗi ngày VN (+07:00), guest theo giới hạn thưởng cũ. Phá Emperium càng nhiều càng tốt; 10 điểm mỗi mục tiêu, tối đa 100 điểm/trận. Điểm đổi nguyên liệu được lưu.
- Thưởng đầu: 9000 + 2000 * min(số mục tiêu,6) Zeny, 1–6 mỗi loại ore; lượt sau 500 Zeny mỗi mục tiêu, tối đa 10 mục tiêu, 1–3 ore. Đổi 20 điểm lấy 3 Oridecon hoặc 3 Elunium; 60 điểm lấy 1 Enriched. Đây là giá trị thử nghiệm. Xem code coop_rewards.gd, không lấy bảng lịch sử Wave 40 làm luật hiện tại.
- Kết quả có mục tiêu phá, damage, điểm, lượt còn lại. Chưa có nghiệm thu trải nghiệm thực tế: người dùng từng không hiểu mục tiêu, lag/crash, trận kết thúc quá nhanh.

## 4. Backlog ưu tiên cho Codex (các mục chưa nghiệm thu)
P0 — Tái lập và chơi bằng client Godot thật trước. So sánh nhánh public với Wave 42 bằng hai profile sao chép riêng. Ghi nhận cụ thể Emp, boss, HUD, FPS/frame time, lỗi runtime. Dùng Windows/localhost, không chỉ headless. Đọc project recovered có sẵn; kiểm đúng version/hash, giữ bản gốc chỉ đọc. Không sửa prototype JS. Cập nhật helper tái lập cho mỗi sửa native.
P1 — Gameplay raid: tạo bảng test đủ sáu boss, ít nhất 2 tổ hợp nghề/độ mạnh; kiểm AI tấn công hộ vệ, chọn vị trí, hồi máu/hỗ trợ, người chơi né chiêu, cue khiên dễ đọc, final pressure. Mục tiêu đề xuất 90–180s cho đội phù hợp, không phải thắng bắt buộc hoặc tối thiểu bằng timer; current QA 45–245s cho chiến thắng. Trận phải có nguy cơ thua. Đề xuất thiết kế (CHƯA làm): Baphomet telegraph AoE/đòn quét, Osiris lời nguyền, Eddga vùng lửa, Mistress swarm, Maya cụm kiến, Dark Lord đòn phép vùng. Đọc BossBrain/MvpRaid gốc, tận dụng mechanic native trước; không đoán API hay dùng cùng boss chỉ đổi sprite. Nếu thay giáp/HP, đo theo build yếu/mạnh và số người thật.
P2 — Emp: sửa trải nghiệm từ lúc chọn đến kết quả, hướng dẫn ngắn ngay trong trận, mục tiêu/điểm/lượt/đồng hồ 60s rõ ràng, chỗ đứng và marker mục tiêu. Giải thích hệ tính điểm, thưởng/shop, điều kiện tham gia. Repro crash/lag trước khi chỉnh; đo frame time/độ trễ input/thiết bị mobile, xem số quái/FX/GC/native calls, xử lý nguyên nhân. Đừng thay Emp bằng thanh HP mini-game.
P3 — Economy/entry: kiểm Bloody Branch rơi tự nhiên qua gameplay dài đủ để hiểu tỷ lệ, chống credit lặp khi resume/autosave/disconnect; kiểm vé và lượt qua midnight VN, full balance, cancel, failed write và host/guest. Xem xét UX khi nhặt branch vừa summon gốc vừa tích vé (quyết định tạm đang áp dụng); nếu thay luật phải giải thích. Nâng phần thưởng có ý nghĩa nhưng dùng native inventory contract; không tự cấp MVP card/gear vô căn cứ.
P4 — Trải nghiệm tổng thể: Back/Esc và tay cầm tất cả modal; touch/mobile; tránh HUD chồng góc phải Prontera; NPC có thể kết bạn đã yêu cầu ẩn khỏi Prontera (không xóa hệ thống hoặc đội hình); giữ ảnh boss rõ; Discord icon/link https://discord.gg/z36Hb9775K; rà tiếng Anh còn sót, thuật ngữ "Tìm party" thay cho AI/bot trên giao diện, tên item/skill giữ EN. Các mục lịch sử cần tái kiểm trên bản hiện tại, không khẳng định còn lỗi nếu chưa tái lập.
P5 — Playtest và đóng gói: Windows/Godot chạy thật, Web localhost chơi được, nhập bản sao Save cũ, cache/offline restart, LAN 2 máy thật nếu có, controller/touch. Chứng minh gameplay thay đổi bằng clip/ảnh/log có mốc commit và case; không lấy PASS build làm kết luận. Khi lỗi, sửa đúng source rồi chạy test đích trước; gom thay đổi đủ ý nghĩa mới chạy full CI, tránh nhiều lượt recovery/publish chỉ đổi vài dòng.

## 5. Bản đồ code
- `midgard-offline/original-addons/coop_activities.gd`: entry, load map/party, raid session/receipt/HUD, Emp, NPC templates, lifecycle.
- `raid_phase_rules.gd`, `raid_phase_encounter.gd`: phase, shield, add spawn/kill, formation, guard/HP.
- `activity_entry.gd`, `branch_pickup_rules.gd`, `coop_rewards.gd`: ledger entry/atomic Save, identity dedup, reward plan, shop.
- `local_coop.gd`, `boss_card_picker.gd`, `offline_assistant.gd`, `ui_accessibility.gd`: menus, cards, offline UI/co-op.
- `tools/patch-raid-phases.py` (Enemy.hurt), `patch-bloody-branch-pickup.py` (World._collect -> use_branch; ephemeral native-drop QA), `patch-local-coop-activities.py`, `install-original-assistant.py`, `prepare-original-offline.py`, `prepare-upstream-candidate.py`: source-checked repeatable patches. Stats setter guard currently optional and did not match actual native method; do not implement broad rollback or suppress legitimate stats indiscriminately.
- Recovered upstream tham chiếu: `scripts/core/main.gd` (World), `enemy.gd`, `mvp_raid.gd`, `boss_brain.gd`, `festival_run.gd`, `scripts/autoload/game_data.gd`/Save, `scripts/ui/menus.gd`. Mở trực tiếp bản recovered trên máy; không đoán signature hoặc commit code/tài nguyên upstream.
- `review/native-activity-gameplay-qa.gd`, `raid-phase-adapter-qa.py`, `controller-ui-qa.gd`, `local-coop-runtime-qa.gd`, `quick-activity-template-build.gd`, `review/build-local-mvp-web-preview.py`, `review/run-web-export-probe.py`, `review/run-live-web-qa.py`: tests/build chính.
- Đọc AGENTS.md, docs/CLOUD_CONTINUE.md, OFFLINE_WIFI_COOP.md, SAVE_PORTABILITY.md, ORIGINAL_CLIENT.md, WAVE40_BOSS_CARDS.md, WAVE41_ACTIVITY_ENTRY.md, WAVE42_ACTIVITY_BALANCE.md, COOP_REWARDS.md. Phần cũ trong các docs nói unbound/chưa có candidate là lịch sử; mốc #31 ở đây supersede, không đọc như trạng thái hiện tại.

## 6. Quy trình cục bộ và acceptance
- Kiểm `git status` và HEAD trước khi đổi nhánh, không ghi đè thay đổi local chưa commit. `git fetch origin`, `git switch -c codex/gameplay-wave43 origin/handoff/codex-wave42-gameplay` (nếu đã có nhánh thì switch đúng nhánh, không reset/force). Khôi phục nền từ pin 0.2.11 + patch 0.2.13 qua helper hiện hành, không dùng file nền 0.2.0/0.2.5 cũ; verify hash và Godot/GDRE đúng.
- AGENTS ghi các thư mục `midgard-offline/work/recovered/`, `work/recovered-offline/`, `work/tools/`; kiểm thực tế và chuẩn bị thư mục riêng nếu chưa có/đã cũ. Nguồn gốc chỉ đọc. Không lấy path E: lịch sử làm giả định. Pipeline private Linux CI đã thực thi `python midgard-offline/review/run-web-export-probe.py --upstream-candidate`; dùng nó trên Linux/WSL phù hợp, không giả định native Windows chạy nguyên lệnh đó. Trên Windows mở Godot 4.7.2 project local đã chuẩn bị, sử dụng explicit tool paths theo --help của builder. Có thể giữ project dev local để sửa nhanh; sau đó tái lập từ helper và kiểm đúng build.
- Python tests từ repo root: `python -m unittest discover -s midgard-offline/tests -p "test_*.py"`; `python -m unittest discover -s midgard-offline/review -p "test_webrtc_native_installer.py"`. Node: `node --test midgard-offline/tests/*.test.cjs`. Các fixture Godot cần binary đúng phiên bản (SVV_GODOT hoặc --godot; xem helper).
- Native acceptance dùng profile QA, --offline-test/--offline-native-destinations/--native-activity-gameplay-qa/--no-native và sandbox env, không dùng profile thật. Không gọi trực tiếp scene gameplay QA đã bỏ fixture helper để kết luận lỗi: builder tạm chèn helper drop đúng native rồi gỡ trước export.
- LAN probe: `python midgard-offline/tools/run-local-coop-qa.py --godot <binary> --project <prepared-project> --activity adventure` ; repeat festival/world_boss và disconnect. Local sockets cần quyền, không mở server public. Không đưa token hay nội dung private vào log.
- Full candidate hiện trigger branch feature/activity-balance-wave42 và các nhánh lịch sử. Sau khi sửa trên branch Codex, có thể bổ sung trigger đúng nhánh khi cần CI; không bật release tự động từ nhánh dev. Không thay điều kiện test để ép xanh. Giữ candidate report và local reproduction cho đúng SHA.
- Định nghĩa hoàn thành: (a) người chơi thấy rõ mục tiêu/phase, input không kẹt, không crash/lag nghiêm trọng, (b) cả sáu boss có khác biệt gameplay đo được và party phải chiến đấu thật, (c) Emp 60s và điểm/thưởng/lượt rõ, (d) native reward, Save, branch, LAN, UI/controller regressions PASS, (e) chơi bản Web thực tế không chỉ boot. Báo riêng cái đã làm, số liệu, screenshot/clip, cái chưa test, các quyết định thiết kế. Không hứa kết quả chưa kiểm chứng.

## 7. Quy tắc release và bảo toàn Save
- Giữ origin `https://rag-svv-web.pages.dev`, `game.html`, `VotriValley/MidgardSVVMVPPreview`, `profile_offline_test`, IndexedDB/rescue localStorage, format/profile/encryption và backup. Không reset profile. Đừng đổi namespace do có chữ test. Backup/export JSON từ game, chỉ dùng bản sao khi kiểm thử.
- Không bật lại login/EOS/online ranking/cloud save/public server; giữ Wi-Fi WebRTC LAN và NPC.
- Dùng existing repository rights opt-in và môi trường web-production. Không commit secret, raw dump, binary, tài nguyên gốc hay Save. Không upload nội dung ngoài quyền cho phép.
- Không deploy từ nhánh bàn giao. Chủ dự án duyệt gameplay/local build rồi mới publish đúng candidate PASS. Sau release workflow thật SUCCESS, đối chiếu asset-map.json trên trang với đúng commit. Giữ bản rollback đã biết và kiểm Save nâng cấp, không xóa dữ liệu.
- Candidate #31 là checkpoint tốt để quay về, không phải bằng chứng đã phát hành. Không cần cố hoàn thiện thêm feature trong chat Cloud trước khi Codex nhận.
