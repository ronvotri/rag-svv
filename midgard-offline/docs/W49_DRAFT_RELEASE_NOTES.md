# Ragnarok: Quái Vật Trỗi Dậy — W49 (bản thử riêng)

0.3.6.1-vv49.8 · 243018

- Hotfix: điều khiển cảm ứng không bị ẩn chỉ vì có tay cầm idle; thao tác chạm phục hồi điều khiển, phóng lớn khung xem trước và mở rộng vùng danh sách Tủ ngoại hình. Native boot dùng ảnh chờ Votri Valley đã có trong repo. Các sửa đổi cần qua QA runtime và thiết bị thật.

- Nền Godot 0.3.6.1 đã pin, giữ UI ngang mới: cột trái Tủ ngoại hình, bộ lọc mở/gập, HUD gọn, minimap và điều khiển cảm ứng/tay cầm.
- Cải thiện nhiệm vụ NPC: gặp lại Mira và ưu tiên nhiệm vụ đang chờ, thông báo thất bại 10 giây, 10 icon tim, marker vật phẩm và hướng/khoảng cách.
- Việt hóa mô tả skill, nội tại, tiến hóa và UI; giữ tên skill/item/card tiếng Anh. Chưa tuyên bố đầy đủ 100% bản gốc.
- Giữ Giftcode miễn phí, không khôi phục Donate/cửa hàng online. Giữ save cũ và co-op Wi-Fi mã 6 số.
- Windows ZIP có VotriValley.exe; Android APK giữ package/chứng thư/profile cũ. Không gỡ bản cũ để cài.
- Web preview ZIP chỉ phục vụ localhost riêng; không deploy Web public. Bản nháp không bật stable feed.

**Chưa phát hành:** chỉ chủ dự án duyệt sau kiểm thử. Kiểm thử trên thiết bị Android thật, cài từ updater, mở save và Wi-Fi hai thiết bị thật còn thiếu. Không báo cộng đồng trước khi xác minh feed stable và gói thật sau duyệt.


Beta5: bổ sung Việt hóa Đền Aruna, bàn thờ và nearQ theo ảnh; bỏ hàng Prontera trực tuyến, nối Lydia vào Co-op Wi-Fi và Chơi cùng NPC; tăng chữ ở các màn mobile được chỉ định. CI chạy song song ba nền tảng, đo số byte tải dự kiến theo index của gói thật 243015 → 243016. Chưa nghiệm thu máy thật, không bật stable hoặc deploy Web.


243017 private candidate: retain town touch/Lydia/NPC friendship interaction fixes from 082f8ed; verify signed native update over exact 243016 baseline, Web loopback cache and existing runtime gates. No publish-test job, no stable feed change, no public Web deployment. Physical Android, Wi-Fi, and live save acceptance remain pending.


243018 private candidate: canonical update dialog at character selection, town menu and controller menu; retire obsolete publisher update row and explicitly display stable/beta channel. Refresh mutable GitHub feed redirects on manual check. No stable/public Web change. Require runtime and device acceptance.
