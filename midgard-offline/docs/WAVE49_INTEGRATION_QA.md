# W49 — checkpoint tích hợp UI và gameplay

- Nhánh tích hợp: integration/w49-ui-community. Hai nguồn: UI Codex và PR #33 (handoff/w49-community).
- Ứng viên riêng: Godot 4.7.2, nền 0.3.6.1, sequence 243011 / 0.3.6.1-vv49-beta1. Mốc 243010 là bản beta native công khai. Chữ ký manifest Windows 243010 đã kiểm lại.
- Batch 074–075 từ bàn giao giữ nguyên. Phần bổ sung UI Codex nằm ở 078–079. Hai mô tả trùng của kỹ năng dùng cách dịch của 075. Kiểm kê trên 0.3.6.1 phát hiện thêm 169 mục tiếng Anh trong phạm vi kỹ năng mà công cụ quét. Provoke và Sword Mastery đã có bản dịch.

## Kết quả kiểm thử cục bộ

- 217 bài Python, 71 bài Node, 1.257 kiểm tra Sổ tay Godot và 14 tình huống riêng của updater Windows đạt.
- Godot chạy qua các pha NPC với save thử tách biệt. Kiểm marker túi vật phẩm thật, nhặt và dọn marker, làm thất bại nhiệm vụ, thông báo 10 giây, gặp lại Mira, lưu/khôi phục giữa chuyến, 10 ô tim, Sổ tay và điều hướng tay cầm mô phỏng. Mục cửa hàng nhà phát hành đã được kiểm tra ẩn cả khi HUD thử hiện lại.
- Bài UI mobile có 77 kiểm tra qua thao tác cảm ứng mô phỏng, gồm Điện Einherjar, Kafra, Valkyrie, Gray, trang bị, hồ sơ, bộ sưu tập, chọn kỹ năng ba ô và ẩn hai cần ảo khi có tay cầm. Phiên dùng chuột/cảm ứng kiểm tra bằng cửa sổ hiển thị thật của Godot.
- Hai phiên native trên cùng máy kiểm mã 6 số cho Phiêu lưu, Emp và World Boss. Emp ghi thưởng cá nhân và chặn nhận lần hai. Cả hai người trong phiên World Boss thắng, sống và nhận thưởng. Chưa thay cho kiểm tra hai thiết bị thật trên Wi-Fi.
- Save thử từ 0.2.13 của Phiêu lưu được 0.3.6.1 mở lại đúng nhân vật, tổ đội và hồ sơ. Bản ghi lượt chơi cũ được lưu nguyên byte, bản ghi mới được mã hóa. Phạm vi không bao gồm lượt Tháp/Horde đang tạm dừng.
- APK riêng đã xác minh SHA-256 của chứng thư, package com.votrivalley.midgardsvvoffline, versionCode 243011, profile profile_offline và namespace VotriValley/MidgardSVVMVPPreview. Save không chọn theo IP Wi-Fi. Manifest của APK được trình xác minh Godot chấp nhận cùng SHA-256 gói, và trình xác minh từ chối chữ ký đã sửa lẫn sai nền tảng. Chưa cài đè trên Android thật hoặc kiểm thao tác cài từ updater Android.

- Rương Tha Hóa đã chạy thử trên client Godot, gồm chọn Hel/Valhalla và đối chiếu thưởng với nghiệp lực, điều khiển bàn phím/tay cầm mô phỏng/chuột/cảm ứng, và hai mô tả nội tại trong màn nâng kỹ năng.
- Web build riêng đã mở đến Chọn nhân vật trong Edge mobile mô phỏng. Xoay ngang bỏ chặn đúng cách. Cache hoàn tất, mở lại khi chặn mạng vẫn vào Chọn nhân vật. Đo tại máy QA: khởi động 31,5 giây lần đầu và 24,9 giây khi mở offline. Số đo chỉ đại diện phiên thử loopback này. Một lần nâng thật giữa hai Web build W49 trên cùng origin dùng lại 134/143 đoạn PCK (870.488.275 byte), tải 9 đoạn mới và mở offline thành công. Tỷ lệ này áp dụng cho hai bản thử đã đo khi cả hai cùng dùng cache chia đoạn theo nội dung.

## Gói thử riêng

Web đã stage thành thư mục Pages cục bộ. Windows đã đóng gói ZIP với launcher, PCK và thư viện WebRTC, xác minh ZIP, ký manifest và thấy tín hiệu khởi động từ chính game sau khi launcher mở. APK đã ký kèm manifest cục bộ. Các đầu ra nằm trong work/w49-integrated-builds trên ổ dự án E; GitHub chỉ lưu mã nguồn và checkpoint.

Chữ ký và hash của cả hai gói cập nhật 243011 khớp với khóa xác minh đã pin. Đã lấy đủ ZIP Windows 243010 từ GitHub qua các đoạn tải và đối chiếu SHA-256 với manifest ký. Launcher đã cài bản 243010, cài gói ký 243011 vào cùng thư mục thử và khởi động game ở bản mới. Các byte của hồ sơ và save thử được giữ nguyên qua bước cài. Bài này dùng gói đã tải cục bộ vì feed stable chưa hoạt động. Bài migration save cũng đã chạy trên Godot 0.2.13 và 0.3.6.1.

## Điều kiện phát hành

Phiên QA này tách khỏi Web công khai và GitHub Releases. Các feed stable releases/latest/download/updates-windows.json và releases/latest/download/updates-android.json trả HTTP 404 lúc kiểm tra. Bản 243010 đang là pre-release. Sau khi chủ dự án duyệt và thiết bị thật đạt QA, xác minh sequence phát hành, chốt một bộ build, rồi kiểm HTTP 200, manifest ký, hash, tải thực, cập nhật tại chỗ và mở lại save trước khi báo cộng đồng.

Workflow ứng viên W49 tải gói Windows 0.3.2 đã pin từ nhà phát hành, rồi ghép bridge 0.3.1 và patch 0.3.6.1. Gói tải 0.3.2 để chuỗi phiên bản nội bộ của project là 0.3.1. Helper chuẩn hóa đúng trường đó trước khi kiểm SHA-256 toàn bộ PCK. Kết quả tái tạo cục bộ khớp từng byte với PCK đã kiểm thử từ nguồn lưu trữ 0.2.11. Luồng ứng viên chỉ giữ báo cáo QA. Luồng phát hành công khai vẫn cần nghiệm thu trên đúng bộ build và thiết bị thật trước khi đổi pin hoặc bật stable.

Vòng chỉnh UI sau bàn giao dùng chung khung Tủ ngoại hình cho sáu tab, thêm bộ chỉnh ngoại hình và bảng thuộc tính mobile riêng, đưa bản đồ thế giới sang màn riêng và thu gọn HUD khi vào trận. Kiểm bằng khung ngang gọn và 1920×1080. Bài chiến đấu kiểm HUD ẩn trước khi có nhân vật, di chuyển nhân vật thật bằng cảm ứng, vị trí minimap, mở/đóng menu và ẩn cần ảo khi có tay cầm.

Bản chỉnh mobile sau mốc đóng gói giữ hai nút HUD nhỏ Trang bị và Tùy chọn, giữ minimap gốc, thu hai vòng cần ảo và chỉ hiện icon cùng số ô kỹ năng thực tế. Tủ ngoại hình mở Bộ lọc khi bấm, màn chọn bản đồ đặt tên MVP ở bên phải thẻ.

## Lượt kiểm tra sau khi khôi phục cột trái của Tủ ngoại hình

- Godot ở khung ngang 844×390 qua đủ 6 tab. Khối xem trước và chỉnh ngoại hình nằm bên trái, nút Bộ lọc ở bên phải mở và gập bằng cảm ứng. Tên MVP nằm bên phải thẻ màn chơi. Bài HUD kiểm thêm di chuyển bằng cảm ứng, nút Trang bị / Tùy chọn và ẩn cần ảo khi kết nối tay cầm. Tất cả bài runtime này báo 0 lỗi. Có 217 bài Python và 71 bài Node đạt.
- Gói thử riêng cuối ở `E:/Game/RagnarokSVV/work/w49-final-candidate`. PC 243011-57a3e56e953d cài đè qua launcher lên bản ký 243010-37af5ade8127, giữ đúng SHA-256 của hồ sơ và save thử, rồi khởi động được game. ZIP chứa launcher và dữ liệu khởi động đã qua kiểm CRC. Web mở đến Chọn nhân vật khi có mạng và khi ngắt mạng sau khi cache. Thử Edge mobile mô phỏng cũng xác nhận phải xoay ngang mới tương tác được.
- APK 243011 giữ package, chứng thư và profile đã pin. ADB chưa thấy thiết bị nên vẫn thiếu bài cài đè bằng updater Android, mở lại save và co-op Wi-Fi bằng hai thiết bị thật. Hai feed stable vẫn trả 404. Chưa phát hành.
- GitHub Actions run 48796528293 đã qua kiểm công cụ rồi dừng ở nguồn 0.2.11 vì upload chính thức đã chuyển sang 0.3.2. Helper mới dùng SHA-256 của PCK 0.3.2 thực tải và giữ nguyên SHA-256 đầu ra 0.3.6.1 `4739b72f66eb2e2cd995281711e8c9fa14759b7c8f0a61016c160e9de69a9870`. Nếu upload lại đổi, workflow dừng để tránh xuất một nền khác với bản đã QA.

## Cloud tiếp quản 11/12/2026 — giữ ở bản thử

HEAD 66c6dc1 đúng checkpoint; run 48799493141: Android job 150033392668 PASS, Windows job 150033393309 PASS, Web job 150033393132 FAIL đúng marker native_mvp_card_reachable_by_pad. Nền modern Nearq dùng callback SVVCoopActivities.open_boss_menu, không thiết lập shared_mvp_button của 0.2.13. Sửa QA theo route modern: chọn nút World Boss có meta thật bằng pad, mở picker 6 boss thật, kiểm modal focus, lựa chọn/thoát không chạy trận và không trừ Bloody Branch. Giữ QA legacy. Bổ sung chạy regression mobile Codex trong Web gate trên project thật trước export; không sửa layout UI, Save hoặc co-op.

Repo public nên không đưa binary gốc/game lên Actions artifacts công khai. Gói staging dùng draft theo SHA, chỉ upload allowlist; Windows bọc launcher và ký, Android giữ ký gốc, Web stage ZIP serve localhost; verify exact same commit, manifest/signature, SHA, private signed feed, rồi mới đổi draft thành native-client-243011 (vẫn draft/prerelease, make_latest false). Không deploy hay publish. Báo cáo nhỏ mới lưu Actions. Cài đè Windows Cloud dùng profile canary tách biệt, không thay bằng bằng chứng mở save thật. Kiểm lại trên Android vật lý và Wi-Fi hai thiết bị vẫn là điều kiện nghiệm thu. Feed stable chưa đổi; chỉ bật sau khi owner duyệt.

Cloud follow-up: avoid old mobile regression assumptions (the obsolete MapTouch/PauseTouch no longer exist). New isolated W49 touch layout QA checks all six native wardrobe screens and accessories left preview/filter toggling, live compact HUD and retained minimap, controller stick hide/restore. Touch predicate instrumentation is restricted to temporary recovered project; restore byte-identical source before export. No code in production UI changed. Private signed feed probe uses actual Godot updater code on Linux, exact PC/APK bytes, temporary loopback TLS trust and signed test envelopes; only simulated platform path/world guard, no system install claim. Windows runner downloads signed 243010 from GitHub and validates/installs candidate 243011 via launcher in disposable directory; canary unchanged, no actual encrypted-save reopening or physical-device claim. Prior Codex exact save/boot and same-origin Web upgrade evidence remain separately recorded. Browser Cloud QA tests cold/warm/offline on final candidate; actual Web old-origin migration and physical device remain separate acceptance.

Cloud run 48819596181 stopped in reserve after creating draft 478457277; API later confirmed exact SHA, draft=true, prerelease=true and no assets. Avoid immediate stale list after create: use authoritative REST create response and numeric release ID, bounded read-only retry for later jobs. Old empty staging draft left untouched; no tag/public deploy/stable changes. Also distinguish Windows wrapper built locally from private authenticated native export transfer. No native/preview artifact or feed result from this failed run.
