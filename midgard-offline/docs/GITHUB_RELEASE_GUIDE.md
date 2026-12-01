# Tiếp tục và xuất bản Votri Valley từ GitHub

Nhánh hiện hành / mặc định: **release/ragnarok-web**. Client Godot gốc 0.2.13,
Wave 43, Emp/World Boss, bot, Wi-Fi native 6 số và updater PC/Android.
Không dùng prototype hoặc `main` cũ. Repo chỉ chứa addon, bản dịch và công cụ.

Giao diện mới nhất và bằng chứng kiểm tra: `UI_CLEANUP_243003.md`.
Bạn bè ở rail chọn nhân vật dùng bảng NPC; trong Prontera, Điểm đến /
Bạn bè / Sao lưu là ba nút nhỏ canh sát cụm HUD bên phải. Discord của
chủ dự án nằm trong trình đơn gốc; không khôi phục thanh kênh online.

## Chơi và chia sẻ

- Web: https://rag-svv-web.pages.dev/game.html
- PC/Android: https://github.com/ronvotri/rag-svv/releases
- PC tải **VotriValley-PC.zip**, giải nén đầy đủ, mở **VotriValley.exe**.
- Android tải **VotriValley-Android.apk**, chọn cài/cập nhật. Không gỡ bản cũ.
- Các file `windows-game.zip`, `updates-windows.json`, `updates-android.json`
  phục vụ updater; không yêu cầu người chơi tự ghép.

## Khi sửa tính năng bằng Cloud

1. Đọc `AGENTS.md`, `CLOUD_CONTINUE.md`, `WAVE43_LOCAL_GAMEPLAY.md` và hướng dẫn này.
2. Tạo nhánh sửa từ HEAD mới nhất của `release/ragnarok-web`. Giữ code Cloud
   đã có; dùng patch/helper tái lập, không chép project recovered vào Git.
3. Chạy kiểm tra phù hợp, ghép source đã duyệt lên `release/ragnarok-web`.
4. Web tự build/deploy qua **Ragnarok SVV - publish original Web**. Chờ thành công
   và đối chiếu `asset-map.json` trên site với commit, không suy ra đã lên từ push.
5. Muốn xuất PC/Android, dùng workflow dưới đây. Không cần quay lại máy ban đầu.

## Xuất PC và Android ngay trên GitHub

**Cách dùng trực tiếp từ Cloud:** khi muốn xuất bản native mới, tăng `sequence`
và đổi `version` trong `config/client-updates.json`, rồi ghép lên nhánh
`release/ragnarok-web`. GitHub tự chạy build cả hai bản và phát hành **beta**.
Phiên Cloud chỉ cần quyền sửa/ghép GitHub; không cần công cụ dispatch Actions
hoặc máy Windows. Không bấm chạy thêm khi lượt tự động này đang hoạt động.

Nếu muốn chạy thủ công hoặc chỉ lấy artifact:

Mở **Actions → Votri Valley - PC and Android packages → Run workflow**.
Chọn nhánh `release/ragnarok-web` và một chế độ:

| Chế độ | Kết quả |
| --- | --- |
| `artifacts` | Build cả hai bản, giữ file tải trong Actions 30 ngày, không công khai Release |
| `beta` | Build và đưa file lên GitHub Releases dưới nhãn prerelease để chia sẻ |
| `stable` | Chỉ dùng sau khi duyệt bản chơi thử và cài đè: phát hành release thường, bật feed updater |

Trước một bản native mới, tăng `sequence` và đổi `version` trong
`midgard-offline/config/client-updates.json`. `sequence` cũng là Android
versionCode. Không dùng lại số cũ hoặc ghi đè tag/file đã phát hành.
Tag sinh tự động: `native-client-<sequence>`.

Nếu thay đổi giao thức co-op/RPC không tương thích, tăng `Code.PROTOCOL` trong
`original-addons/local_coop_code.gd` có chủ đích; không cho hai client khác giao
thức ghép vào cùng phòng chỉ vì còn chung nhãn nền 0.2.13.

Workflow tái dựng trên Linux, xuất Windows và APK Android release; runner Windows
biên dịch launcher .NET, ký manifest và đóng ZIP PC. Cả hai dùng đúng source
commit của lượt chạy. APK dùng cùng khóa ký dự án đã giữ, không tạo khóa mỗi lần.
Gói PC chia sẻ không có đường dẫn save thử nghiệm tuyệt đối của máy phát triển.

## Nguồn build và khóa ký

- Bản đầu vào 0.2.13 đã được giữ trong **draft** `build-input-0213` chỉ Actions
  được xác thực mới đọc; không publish hoặc xóa draft này. Nó giải quyết nguồn
  chính thức trả HTTP 429, không thay hash/phiên bản để build cho qua.
- `fetch-build-input.py` kiểm size/SHA-256 theo `upstream-0.2.13-update.json`.
  Không chấp nhận tài nguyên khác phiên bản. Công cụ/font/template cũng có hash.
- Secrets đã cấu hình: `SVV_UPDATE_SIGNING_KEY_PEM`, `SVV_ANDROID_KEYSTORE_B64`.
  Khóa ký không có trong Git, artifact hoặc Release. Không đổi khóa vì sẽ làm
  đứt đường cập nhật. Public trust anchor và hash keystore ở `config/`.
- Cloudflare Secrets và biến `RAGNAROK_AUTO_DEPLOY_WEB=true` vẫn dùng như cũ.
- Khi nâng game gốc, cần lấy đầu vào mới, kiểm hash và cập nhật có chủ đích.
  Không dùng lại pin cũ để ghi nhãn phiên bản mới. Không cần máy ban đầu nếu
  nguồn chính thức còn truy cập được và Actions có quyền cần thiết.

## Giữ save và cập nhật

Web giữ origin `https://rag-svv-web.pages.dev`, `game.html`, namespace
`VotriValley/MidgardSVVMVPPreview` và `profile_offline_test`. Không xóa IndexedDB,
rescue localStorage hay dữ liệu người chơi khi đổi cache tài nguyên.

PC giữ namespace/profile hiện hành. Launcher chỉ thay phiên bản ứng dụng, giữ
bản trước để rollback. Android giữ package `com.votrivalley.midgardsvvoffline`,
khóa ký và profile `profile_offline` hiện có; mobile release opt-in bật hoạt động
offline mà không ép chuyển sang profile thử nghiệm. Không gỡ app để cập nhật.

Theo yêu cầu 02/12/2026, danh tính APK được khóa trong
`config/android-signing-public.json`: package ID, chứng thư ký, profile và namespace.
`tools/android_update_identity.py` xác minh trước khi xuất; sai khóa/ID, đổi profile,
đổi đường dẫn hoặc ép cờ QA thì dừng thay vì tạo bản dùng save khác. IP Wi-Fi
không tham gia chọn save. APK tải thủ công vẫn dùng cơ chế cài đè của Android.
Audit APK thật 243002: [kết quả](ANDROID_UPDATE_IDENTITY_243002.json),
[Actions](https://github.com/ronvotri/rag-svv/actions/runs/46701980412).
Đã đối chiếu APK/package/chứng thư và nguồn định tuyến save; chưa có lượt
cài đè vật lý trên điện thoại, nên không suy ra đã nghiệm thu mọi APK cũ.

Bản cũ chưa có updater cần nhận bản có updater một lần. Sau đó stable release
mới sẽ được báo trong game, người chơi chọn tải/cài; Android cần xác nhận hệ thống.
**Beta không tự trở thành stable feed.** Mất mạng vẫn chơi bản đã cài; tải bản mới
mới cần Internet. Save giữa các thiết bị/nền tảng không tự đồng bộ.

## Giới hạn nghiệm thu

Không coi workflow xanh là đã chơi thử đầy đủ. Native PC trước đó đã mở và vào
Prontera/mục cập nhật thật; launcher có kiểm tra chữ ký/rollback. Android chưa có
bằng chứng điện thoại thật. Cài đè với save cũ, cảm ứng, tay cầm và Wi-Fi giữa
hai thiết bị vẫn cần nghiệm thu. Đợt này phát hành native **beta**.

## Đoạn nhắn mở phiên Cloud sau

```text
Tiếp tục Votri Valley tại https://github.com/ronvotri/rag-svv.
Lấy HEAD release/ragnarok-web làm nền, không dùng main cũ/prototype.
Đọc AGENTS.md và midgard-offline/docs/GITHUB_RELEASE_GUIDE.md,
CLOUD_CONTINUE.md, WAVE43_LOCAL_GAMEPLAY.md trước khi sửa.
Giữ sprite, save, offline, bot, co-op Wi-Fi 6 số native và updater hiện tại.
Làm tính năng tôi yêu cầu bằng addon/helper, kiểm tra phù hợp rồi cập nhật GitHub.
Khi tôi yêu cầu xuất file, dùng native-client-release.yml; tăng sequence/version,
build beta để lấy link chia sẻ PC/Android trên Releases. Web dùng workflow publish
và kiểm tra asset-map.json thực tế. Không báo gameplay hoàn thiện chỉ vì build xanh.
```
