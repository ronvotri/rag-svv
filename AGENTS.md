# RAG-SVV

Repo có ba hướng riêng biệt: Switch (Unity mod tooling), web research, và game mới `midgard-offline/`.

## Midgard offline

### Bàn giao Codex — ưu tiên hiện hành từ 2026-12-01

- W49 Cloud 11/12: tiếp tục đúng `integration/w49-ui-community` nền 0.3.6.1 / 243011; đọc `midgard-offline/docs/WAVE49_INTEGRATION_QA.md`. Chỉ build thử + release nháp, không deploy public hoặc bật stable. Giữ mobile Tủ ngoại hình cột trái, Bộ lọc, HUD ngang và mọi Save/co-op. Sửa QA modern Nearq và kiểm gói ký trên cùng commit.

- W49-03: kiểm kê skill trên PCK 0.2.13 đã pin PASS (380 SKILLS, 121 EVOLUTIONS; 567 prose candidates, 81 thiếu). Batch 074 sửa Provoke theo ảnh; batch 075 xử lý toàn bộ 81 chuỗi (80 Việt hóa, 1 nhãn Plagiarism + số giữ nguyên). QA cuối batch đang chờ. QA #9 W49-01/02 PASS cả hai job. Bàn giao phối hợp Codex tại `midgard-offline/docs/WAVE49_CODEX_HANDOFF.md`, không ghi đè UI/Save/Auto Update, chưa phát hành.

- W49-02: các vật phẩm/mốc nhiệm vụ thật có biển vàng lớn viền tối, vòng sáng nếu chưa có vòng định vị; bảng nhiệm vụ chỉ hướng tương đối theo camera và khoảng cách mục tiêu gần nhất, không hé lộ đáp án câu đố. Biển biến mất khi nhặt/xong/thất bại/đổi map, không đánh dấu loot thường. Chưa sửa minimap gốc. QA cả vòng đời marker và túi Mira rơi thật.

- W49-01: bảng thất bại nhiệm vụ NPC tự ẩn sau 10 giây thực, không xóa tiến độ. Mira bảo đảm gặp lại trên chuyến Prontera hợp lệ cho đến khi kết bạn; NPC đã gặp chưa xong được ưu tiên luân phiên đúng bản đồ, vẫn cần điều kiện pet/tổ đội. Tim HUD và Sổ tay là 10 TextureRect tạo tại runtime, không font/BBCode SVG. QA phải thử thất bại, hết 10s, vào lại map, giữ Save và tim. Xem `midgard-offline/docs/WAVE49_CHECKPOINT_01.md`.

- W48-05: QA #6 PASS trên 9af0ed0 (nút shop native thật ẩn và không hiện lại); chuẩn bị phát hành 243010 / 0.2.13-vv48.2. Kiểm tra deploy và signed packages trước khi báo hoàn tất.

- W48-05: theo yêu cầu chủ dự án, bỏ hẳn nút Cửa hàng online cạnh Nhạc ở Prontera, không dùng nút đó làm Giftcode. Giữ Giftcode màn chọn nhân vật / trình đơn / L3, Tủ ngoại hình và cửa hàng NPC. QA phải xác nhận nút HUD thật đã ẩn và không thể mở lại.

- W48-04: QA #5 PASS, mốc source 73260e1; phát hành dự kiến 243009 (0.2.13-vv48.1). Chỉ báo đã public sau khi CI deploy/signatures xác nhận. Beta không tự bật stable feed. Xem checkpoint W48.

- W48-03: chủ dự án chốt PC và APK mỗi lần khởi động vào toàn màn hình; Android immersive cả khi trở lại ứng dụng, PC cho đổi F11/Tùy chọn trong phiên, không đổi Save. Chỉ áp native, Web vẫn theo nút fullscreen trình duyệt.

- W48-02: hiện Giftcode trực tiếp ở màn chọn nhân vật, giữ menu Prontera/L3, thay lối vào cửa hàng trang phục họa sĩ online; ẩn riêng phần Lưu trên đám mây, không xóa Sao lưu/Nạp Save hoặc Tủ ngoại hình. Dịch đúng tooltip và biển Se busca. 10 mã và thưởng không đổi.

- W48-01: Giftcode cộng đồng miễn phí, 10 mã độc lập lưu biên nhận cùng Zeny/nguyên liệu, mở từ menu Prontera/L3. Không liên quan Donate, không mở khóa nội dung, không đổi namespace Save. Xem `midgard-offline/docs/WAVE48_CHECKPOINT_01.md`; QA trước khi phát hành.

- W47-06: bảng tác vụ nhiệm vụ bạn bè nằm dưới giữa màn hình, E/A (nút dưới) tương tác theo ngữ cảnh, không nuốt điều khiển ngoài tác vụ. Thông báo hoàn thành chỉ tồn tại 4 giây; nạp Save đã hoàn thành không hiện lại. Giữ NPC, tim, Save và quy tắc không Donate. Xem `midgard-offline/docs/WAVE47_CHECKPOINT_06.md` và QA #2 trước khi tiếp tục.

- Quyết định chủ dự án 07/12/2026: phát hành phi thương mại, bỏ tất cả UI Donate/Ủng hộ, thông tin thanh toán và link Ko-fi khỏi game Web/PC/Android. Không đưa lại cửa sổ chuyển khoản W44, không thay bằng hình thức nhận tiền khác. Giữ ghi công, link Discord cộng đồng, Sao lưu và hỗ trợ đồng đội trong gameplay. Bỏ donate không đồng nghĩa có quyền phân phối tài nguyên gốc.

- UI chốt ngày 02/12: xem `midgard-offline/docs/UI_CLEANUP_243003.md`. Bỏ Các kênh/Báo lỗi và HUD chuyển kênh; icon Discord gốc trong trình đơn mở link cộng đồng của chủ dự án. Màn chọn nhân vật gộp Bạn bè vào rail bên trái; Prontera có ba nút nhỏ cùng cỡ Điểm đến/Bạn bè/Sao lưu, canh sát cụm HUD bên phải. Native beta 243003 đã phát hành, giữ app ID/khóa ký/save như 243002. Không khôi phục icon Discord toolbar trùng hoặc giao diện bạn bè online cũ.

- Yêu cầu bổ sung 02/12/2026: APK tải thủ công phải cài đè và tiếp tục đúng save Android. Khóa `com.votrivalley.midgardsvvoffline`, chứng thư ký trong `config/android-signing-public.json`, profile `profile_offline` và namespace save hiện hành. Không thêm hậu tố beta/version vào ID, không đưa IP Wi-Fi vào đường dẫn save, không ép `--offline-test` vào APK. `android_update_identity.py` chặn sai danh tính trước khi xuất. Đã audit APK thật 243002; xem `ANDROID_UPDATE_IDENTITY_243002.json`.

- Wave 43 đã ghép từ `work/wave42-local-gameplay` lên nhánh mặc định `release/ragnarok-web`; đọc `midgard-offline/docs/WAVE43_LOCAL_GAMEPLAY.md` để tiếp tục từ checkpoint, không suy ra hoàn thiện từ commit/build. Chỉ dùng client Godot gốc và profile QA riêng. Người dùng chốt co-op offline bằng mã 6 chữ số trên native, World Boss luôn cần Bloody Branch, và đã yêu cầu tích hợp cập nhật PC/Android: source có updater/launcher ký số, xem `midgard-offline/docs/PLANNED_CLIENT_UPDATES.md` về cách build, khóa ký và giới hạn nghiệm thu Android. Ngày 01/12/2026 chủ dự án đã yêu cầu phát hành Web và đưa quy trình đóng gói PC/Android lên GitHub để tiếp tục trên Cloud. Được deploy Web trong đợt này, giữ save/origin. Native phát hành beta, chưa coi Android đã nghiệm thu thiết bị. Đọc `midgard-offline/docs/GITHUB_RELEASE_GUIDE.md`.

- Chủ dự án yêu cầu chuyển phần hoàn thiện gameplay sang Codex tại máy cục bộ, thay cho vòng sửa thử qua Cloud. Chỉ dẫn cũ ưu tiên Cloud ở dưới là lịch sử, không ghi đè yêu cầu mới.
- Đọc ngay `midgard-offline/docs/CODEX_HANDOFF_WAVE42.md` và `midgard-offline/docs/CODEX_PROMPT_WAVE42.md`. Mốc mã đã kiểm thử: `4050cac33e43961011ba8f02c4c5bdbae18c12f6`, nhánh `feature/activity-balance-wave42`. Nhánh bàn giao tách riêng chỉ thêm tài liệu.
- Tập trung chơi thử client Godot gốc, tìm nguyên nhân và sửa gameplay, không chạy lại nhiều vòng Cloud chỉ để báo PASS. Không lấy `release/ragnarok-web` (bản public cũ) làm nền thay cho Wave 42. Không dùng prototype HTML/JS.
- Lệnh chờ duyệt deploy ở đợt bàn giao trước đã được chủ dự án thay bằng yêu cầu phát hành ngày 01/12/2026. Nhánh mặc định hiện là `release/ragnarok-web`; không lấy `main` cũ làm nền. Mọi thay đổi source gốc phải có helper tái lập, không commit project recovered, tài nguyên gốc, binary, profile hoặc bí mật. Không hạ cổng QA để đạt build xanh.

### Ưu tiên hiện tại: client gốc và sprite Ragnarok

- Nhánh phát hành Web hiện tại là `release/ragnarok-web` với nền 0.2.13 + co-op. Đọc `midgard-offline/docs/CLOUD_CONTINUE.md` khi tiếp quản/nâng nền; kiểm tra trạng thái deploy và asset-map thay vì suy ra trang đã cập nhật từ commit. Giữ origin, `game.html`, custom user dir `VotriValley/MidgardSVVMVPPreview` và profile `profile_offline_test` của bản Web đang dùng. Chỉ ghép lên nhánh phát hành khi muốn publish; các nhánh tính năng không tự deploy.

- Co-op Wi-Fi hiện tại ở `feature/offline-wifi-coop`, dựa trên candidate 0.2.13; đọc `midgard-offline/docs/OFFLINE_WIFI_COOP.md`. Dùng native NetSync qua WebRTC ghép hai chiều, `iceServers: []`, tối đa 4 người kể cả bot; không bật lại EOS/ENet public/World Boss cộng đồng. Extension tải có pin/hash trong build, không commit binary hoặc dùng khóa ký PKMSVV. Probe `run-local-coop-qa.py` phải dùng project riêng dưới `work/`, user folder mới, `--offline-test`; sandbox chặn UDP cần quyền socket cục bộ để kiểm tra kết nối thật. Thưởng Emp/Boss riêng cần kết quả native và biên nhận cùng giao dịch save; giới hạn và trạng thái nghiệm thu trong các tài liệu COOP. Không ghi ngang bản Web công khai khi chỉ push nhánh candidate.

- Người dùng đã xác nhận muốn client gốc đầy đủ, giữ sprite Ragnarok và thêm AI, KHÔNG dùng prototype vẽ pixel riêng làm bản bàn giao. Cửa sổ prototype từng gây nhầm lẫn; không lặp lại khi preview hoặc báo kết quả.
- Project đã khôi phục: `midgard-offline/work/recovered/`; bản đã vá offline: `midgard-offline/work/recovered-offline/`. Các thư mục này bị Git bỏ qua. Mã/tài nguyên gốc không được đưa lên repo công khai.
- Godot đúng phiên bản 4.7.2; GDRE 2.7.4. Các công cụ sẵn trong `work/tools/`. Full sprites/maps được giữ trong project Godot, không thay bằng hình tự vẽ của `engine.js`/`game.js`.
- Helper tự viết: `tools/prepare-original-offline.py`, `tools/localize_original.py`, `tools/install-original-assistant.py`, các helper export original. Khi sửa source riêng, cập nhật helper để có thể tái lập.
- `original-addons/offline_assistant.gd` là overlay tự viết; NPC theo luật phải ghi rõ chưa phải LLM. LLM Qwen cục bộ đã thử CPU nhưng chất lượng chưa đạt, không bật mặc định hoặc ghi hoàn thiện native Android.
- Save offline riêng; test phải dùng `--offline-test` và các tệp test riêng, không dùng `--coop` gốc vì nó có thể reset profile thử nghiệm. Tổ đội bot phải được lưu và khôi phục cả trạng thái.
- Nâng nền 0.2.5: giữ pin ZIP 0.2.0, áp `config/official-update.json` qua `tools/update-original-client.py` TRƯỚC lớp offline/addon. Giữ các thay đổi Cloud Wave 28; xem `docs/UPSTREAM_0_2_5_UPGRADE.md`. Nhập save phải chờ IndexedDB và thay cả rescue localStorage của upstream; xem `docs/SAVE_PORTABILITY.md`.
- Xem `docs/ORIGINAL_CLIENT.md` và `docs/FEATURE_PARITY.md` trước khi tiếp tục. Xác nhận artifact gốc và QA thật; số bản ghi dữ liệu hoặc việc build prototype không chứng minh full tính năng.
- Người dùng ưu tiên tiếp tục bằng ChatGPT web + GitHub, không phụ thuộc Codex desktop. Đọc `midgard-offline/docs/WEB_GITHUB_DEVELOPMENT.md`; workflow `original-client.yml` tự tải client chính thức, kiểm hash, recover và build trong runner. Không bảo người dùng quay về máy này khi chỉ cần sửa bản dịch/addon hoặc build.

### Prototype HTML/JS cũ (hướng phụ)

- Game độc lập tiếng Việt, chơi đơn, chạy trực tiếp bằng `index.html` khi ngắt mạng. Không phụ thuộc client PC, API, tài khoản hoặc server gameplay.
- Giữ runtime buildless: HTML/CSS/JS thường, Canvas tự vẽ. Không thêm CDN, font online hoặc bước tải dependency để chơi.
- `engine.js`: luật chơi thuần JS, dùng được trong Node tests. `game.js`: giao diện, điều khiển, âm thanh và hình vẽ. `style.css`: giao diện responsive.
- Node.js >=20. Từ repo root chạy `node --test midgard-offline/tests/*.test.cjs` và `node midgard-offline/tools/build.mjs`. Không cần npm install.
- ZIP: `midgard-offline/dist/midgard-offline-0.1.0.zip`. Đầu ra được Git bỏ qua. CI `.github/workflows/midgard-offline.yml` cung cấp artifact sau mỗi push/PR thay đổi game.
- Preview tùy chọn: `node midgard-offline/tools/serve.mjs`, URL http://127.0.0.1:8765/. Mở trực tiếp file vẫn phải hoạt động.
- Save có schema version và kiểm tra dữ liệu; thay schema cần migration. Lưu browser + xuất/nhập JSON; không hứa tự đồng bộ thiết bị.
- Không đưa EXE, PCK, bản dump, secret hoặc tài sản game bên thứ ba vào Git. `work/`, `private/`, `imported/` là dữ liệu cục bộ ignored; bản build không đọc chúng.
- Đây là prototype độc lập, chưa phải bản clone hoặc chuyển đổi đầy đủ của Midgard Survivors. Phân biệt phần đã test với phần chỉ dự kiến.
- Có thể làm việc song song bằng agent nếu người dùng yêu cầu; chia quyền sửa file rõ ràng.
