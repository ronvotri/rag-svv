# W49-Next — Hotfix mobile từ kiểm thử của chủ dự án (12/12/2026)

## Checkpoint và phạm vi

- Repo: ronvotri/rag-svv; nhánh tích hợp: integration/w49-ui-community.
- Bộ W49 đã QA Cloud: c05a9d8a40386dfd9ff19b075bc1ea73466b5c1b, 0.3.6.1-vv49-beta1 / 243011, Actions 48837120505, release nháp ID 478638749. Giữ bộ gói này làm baseline, không sửa đè binary hoặc đổi feed stable.
- Đọc AGENTS.md, midgard-offline/docs/WAVE49_INTEGRATION_QA.md. Kiểm HEAD và giữ thay đổi mới hơn. Chỉ dùng project Godot 4.7.2 nền 0.3.6.1 đã pin; không dựng prototype.
- Chủ dự án báo 5 ảnh mobile: Prontera không có joystick/điều hướng và không đi được; màn chờ hiện lại keyart nhân vật tóc trắng gốc; Phụ kiện preview quá nhỏ, lưới bị cắt giữa màn, chữ Ngoại hình đã lưu xuống từng ký tự; Danh hiệu/Hiệu ứng dừng nửa trên trong khi phần dưới trắng. Ảnh tham chiếu người dùng nằm trong phiên ChatGPT; các mô tả ở đây là tiêu chí tái hiện, không phải chứng cứ đã sửa.
- Chưa kiểm trực tiếp project Godot recovered hoặc thiết bị thật trong phiên Cloud này. Các nhận xét source dưới đây là phát hiện từ helper, không kết luận nguyên nhân runtime đã được xác minh.

## 1. Touch ở Prontera và gameplay

Đọc scripts/core/mouse_walk.gd thực tế sau patch, scripts/core/main.gd, scripts/ui/menus.gd, các control tương tác trong hub và cả các layer của HUD.
Helper hiện có: midgard-offline/tools/patch-mobile-input.py, patch-mobile-combat-hud.py (controller_visibility, sticks), patch-mobile-general-ui.py, patch-mobile-hub.py.

- Kiểm MouseWalk.touch(), _stick_shown(), _talking(), _grabs_stick(), _svv_sticks_available(), trạng thái HUD/menu và Input.get_connected_joypads() trên Android thật và mobile Web. Không coi có một tay cầm liệt kê bởi OS là bằng chứng người chơi đang điều khiển bằng tay cầm; phân biệt input thực và chạm thật. Nếu đang dùng cảm ứng, không được chặn vùng di chuyển chỉ vì có pad ảo/thiết bị idle. Chuyển sang gamepad thực thì ẩn hai cần theo yêu cầu cũ; chạm để chuyển lại hoặc ngắt kết nối phải khôi phục ngay, không để vector bị kẹt.
- Hiện rõ cần di chuyển và các nút tương tác/điều hướng cần thiết khi ở Prontera; khi đang nói chuyện/menu thì chặn di chuyển đúng ngữ cảnh, đóng menu trả điều khiển. Giữ chế độ stick cố định/tự do và hoán đổi bên nếu đang hỗ trợ, không chiếm thao tác UI.
- Test bằng InputEventScreenTouch + InputEventScreenDrag trên player thật: vào Prontera không pad, chạm/kéo cần, tọa độ nhân vật thay đổi, nhả/cancel hết input; di chuyển đến NPC, tương tác; mở/đóng menu, vào trận, về thành, resume app. Test cả pad thật, ngắt pad, chạm lại khi pad vẫn kết nối, desktop bàn phím/pad. Không chỉ gọi _svv_sync_joypads([]) rồi assert boolean.
- Bài midgard-offline/review/w49-mobile-layout-qa.gd hiện kiểm stick ở cuối trong combat, không có gate di chuyển tại hub. Bổ sung gate mới trên scene thật, không sửa predicate sản xuất chỉ để QA xanh. Tách mô phỏng khỏi nghiệm thu máy thật.

## 2. Trả lại đúng ảnh chờ Votri Valley

- Dùng asset đã lưu trong repo: midgard-offline/original-addons/svv_home_background.jpg (1.237.117 bytes tại checkpoint). Đối chiếu thumbnail với ảnh chủ dự án đã duyệt; không sinh ảnh mới hoặc dùng keyart gốc.
- Source hiện tại midgard-offline/tools/install-start-background.py ghi rõ chỉ ảnh splash Web, không copy ảnh vào project native; test_start_background.py còn assert file assets/svv/svv_home_background.jpg không tồn tại. Web wrapper prepare-original-web-deploy.py đã dùng startup_cover(), replace_startup_splash() và URL có hash. Giữ logic đó.
- Xác định bằng screenshot/tracing xem ảnh tóc trắng xuất hiện ở boot_splash hay màn loading in-game (show_loading/texture gốc). Sửa đúng cả hai pha nếu chúng hiện keyart sai. Cấu hình boot splash native và đưa asset vào export khi cần; Godot boot splash nếu cần PNG thì convert từ đúng JPEG gốc, không crop tùy tiện. Thay texture của màn loading thực, giữ tiến độ/thông báo, tỉ lệ, không thay ảnh màn chọn nhân vật. Không copy đè resource gốc mù quáng. Cả Android/PC/Web phải nhất quán ở pha chờ đã chỉ định.
- Cập nhật test_start_background.py đúng contract mới, tiếp tục bảo vệ navigation arrow, không xóa bài test class_select. QA ảnh runtime trước vào game và đổi màn, xác minh resource/hash của art và ảnh thực tế. Không dùng màu trắng/màn đen thay cho ảnh.

## 3. Tủ ngoại hình mobile tận dụng chiều cao

Đọc midgard-offline/tools/patch-mobile-wardrobe-destinations.py (wardrobe, _closet_tabs, _svv_closet_show, look_preview) và menus.gd/look_preview.gd recovered sau patch.

- Helper hiện có min-height 185/190 cho Danh hiệu/Hiệu ứng, outer WardrobeTouchScroll có SIZE_EXPAND_FILL nhưng content chỉ set cờ ngang. Cần xem container hierarchy/rect thực để bỏ chiều cao giới hạn thừa, đảm bảo VBox/HBox/ScrollContainer đúng flags và chỉ một chủ cuộn dọc cho mỗi vùng. Không sửa bằng kéo scale toàn cửa sổ.
- Cả 6 tab Phụ kiện/Bộ đồ/Hào quang/Tên/Danh hiệu/Hiệu ứng: header và footer Đóng cố định; body dùng toàn bộ vùng còn lại giữa header và footer (chừa margin hợp lý). Danh hiệu/Hiệu ứng list tự dãn đến sát footer, vuốt đến mục cuối. Không để scroll lồng nhau bắt touch sai.
- Phụ kiện: giữ cột trái preview/đổi ngoại hình, preview hiện stage 102x80 nên tăng khoảng 1.4–1.6 lần theo chiều cao thực tế (gợi ý 140x120 logical, điều chỉnh responsive); kiểm hình sprite thật lớn hơn, không chỉ đổi khung. Cột trái các option vẫn cuộn đến hết, không che nút. Cột phải grid tận dụng chiều cao, Đã có/Bộ lọc ở đầu, gập/mở không làm vỡ layout.
- Khu Ngoại hình đã lưu: sửa note/empty state bị xuống từng ký tự. Cho label chiếm ngang hoặc full row; bố trí 0/8, tên, Lưu, Lưu ngoại hình theo build, giữ đủ 8 preset. Có thể dùng vùng riêng thu gọn/expand nếu cần, nhưng phải thao tác được. Đừng xóa tính năng hoặc ghi đè outfit Save.
- Giữ desktop layout cũ. Không đổi danh hiệu/phần thưởng/điều kiện unlock trong đợt UI này.
- Test runtime ở 844x390, 1280x720, 1920x1080 và tỉ lệ ảnh 20:9 (~1850x832); test viewport logic/scale thực trên Android. Đo global rect của list đang thấy, không chỉ cửa sổ nằm trong viewport. Với list dài, cạnh dưới viewport list phải gần footer (sai số tối đa khoảng 12 logical px nếu không có vùng chức năng khác); kiểm mục cuối truy cập bằng drag. Cột trái không tràn, preview thực lớn hơn, nhãn không wrap từng ký tự, nút không chồng, filter gập/mở, cả 6 tab dùng được touch và pad. Chụp ảnh QA các tab như 3–5, so trước/sau. Giữ test cột trái hiện có.

## 4. Build và cập nhật

- Tái hiện rồi sửa trên helper được version control; không commit recovered project, tài sản gốc, Save, binary hay secret. Chạy tests Python/Node, Godot import/parse và runtime QA thật. Không giảm gate hiện có. Giữ UI Codex ngoài phạm vi lỗi, toàn bộ Save/party/Giftcode, không Donate.
- Vì 243011 đã có người cài thử, nếu thay bytes bản native thì tăng sequence lên 243012 (đề xuất 0.3.6.1-vv49-beta2), kiểm tất cả config/workflow/signing/verification/release tag phụ thuộc 243011, không sửa đè gói cũ hoặc dùng cùng sequence cho bytes khác. Rà docs và tests về sequence, chọn cùng commit cho PC/Android/Web.
- Android giữ com.votrivalley.midgardsvvoffline, versionCode tăng, chứng thư cũ, profile_offline, namespace VotriValley/MidgardSVVMVPPreview. Windows giữ launcher/feed key, thư mục Save. Web giữ origin rag-svv-web.pages.dev, game.html, profile Web và cache content-addressed.
- Build riêng trước; QA install-over Windows/Android từ đúng 243011 lên bản mới, mở Save, kiểm feed ký/hash và co-op Wi-Fi hai thiết bị thật. Web upgrade cùng origin và offline cache. Sau nghiệm thu/owner duyệt mới deploy Web public, phát hành stable, xác minh cả hai feed HTTP 200 và tải/cài đúng gói thực. Không báo phát hành nếu chưa đạt.
- Bàn giao: commit, link CI, ảnh runtime trước/sau, kết quả từng gate, link gói riêng và phần còn thiếu. Không ghi PASS cho các bước chưa chạy.

**Trạng thái khi tạo tài liệu:** chỉ khảo sát source và ghi yêu cầu/giả thuyết kỹ thuật. Chưa sửa runtime, chưa build hotfix, chưa phát hành. Tài liệu ở root để không tự kích hoạt workflow W49 nặng chỉ vì cập nhật checklist.
