Ragnarok: Quái Vật Trỗi Dậy — 0.2.13-vv48.2 · Build 243010 (beta PC/Android).

- Bỏ hẳn nút Cửa hàng online cạnh Nhạc trong Prontera theo yêu cầu chủ dự án; không thay bằng nút Giftcode. Chặn nút hiện trở lại và ngắt hành động mở cửa hàng cũ.
- Giữ Giftcode tại màn chọn nhân vật, Trình đơn và L3; giữ nguyên 10 mã, thưởng, Save, Tủ ngoại hình và cửa hàng NPC.
- Giữ cấu hình fullscreen và updater của 243009. PC/Android beta chỉ chuyển stable sau nghiệm thu; không đổi ID/khóa ký/namespace.
- QA #6: kiểm tra nút cửa hàng native thật, thử show lại, kiểm tra Giftcode và Save, cấu hình fullscreen, Việt hóa đều PASS. Chưa nghiệm thu Web đã deploy hoặc thiết bị vật lý của build 243010.

## Bản trước

Ragnarok: Quái Vật Trỗi Dậy — 0.2.13-vv48.1 · Build 243009 (beta PC/Android).

- Giftcode miễn phí: 10 mã, mỗi mã nhận một lần trên mỗi Save; Zeny và nguyên liệu nâng cấp. Nhập tại màn chọn nhân vật, menu Prontera hoặc L3. Hỗ trợ bàn phím tay cầm, gõ và dán mã. Không có Donate.
- Ẩn phần lưu đám mây/liên kết tài khoản online, thay lối vào shop trang phục họa sĩ online bằng Giftcode; giữ Sao lưu/Nạp Save, Tủ ngoại hình và cửa hàng NPC.
- Sửa tooltip Trình đơn và biển tuyển dụng còn tiếng Tây Ban Nha.
- PC và APK mặc định fullscreen khi khởi động; PC chuyển chế độ bằng F11/Tùy chọn, Android khôi phục fullscreen khi trở lại. Web không ép fullscreen.
- QA nhánh #5: 42 test Việt hóa, 2 test cấu hình native, toàn bộ logic Giftcode và hai phase candidate Godot PASS. Chưa nghiệm thu trên thiết bị vật lý, toàn bộ cửa hàng thực tế và trình duyệt public cần kiểm tra sau deploy. Giữ nguyên namespace, ID và khóa ký, không gỡ APK cũ; native beta chưa bật feed stable.

## Bản trước

Ragnarok: Quái Vật Trỗi Dậy — 0.2.13-vv47.2, PC và Android (bản chia sẻ công khai để nghiệm thu).

- W47-06: đưa bảng nhiệm vụ 11 NPC xuống dưới giữa màn hình; E bàn phím / A (nút dưới) tay cầm để tương tác khi đủ điều kiện, vẫn hỗ trợ chạm và chuột. Thông báo kết bạn/chương hoàn thành tự ẩn sau 4 giây, không phát lại khi nạp Save đã hoàn tất; giữ đồng đội và số tim.
- Bỏ toàn bộ mục kêu gọi ủng hộ/chuyển khoản, Ko-fi và nút dẫn tới chức năng quyên góp; giữ ghi công tác giả, Discord cộng đồng và Sao lưu. Không thay đổi điểm tình bạn hay Save.
- Bản vá W47: Sổ tay giữ portrait vuông và nút Trở lại rõ chữ; NPC dùng ngoại hình và tên riêng trong đội; thông báo Nao tự ẩn sau 4 giây. Web mobile có nút phục hồi toàn màn hình sau khi chuyển ứng dụng.
- Cập nhật hệ thống Bạn bè W46: 11 hồ sơ, gặp và làm nhiệm vụ theo bản đồ, 10 tim, sự kiện riêng, hỗ trợ theo nghề, kỷ vật và phối hợp ở mốc cao. Tình bạn trước; chưa có romance.
- World Boss nhiều phase, gọi quái, nhận thưởng khi thắng và còn sống; co-op native cùng Wi-Fi hỗ trợ mã phòng 6 số.
- PC: tải VotriValley-PC.zip, giải nén đầy đủ, mở VotriValley.exe (không mở trực tiếp Game.exe).
- Android: tải VotriValley-Android.apk, cài đè; giữ nguyên package, chứng thư và profile của bản trước. Không gỡ bản cũ. Nếu báo sai chữ ký, dừng và báo lỗi.
- Tùy chọn → Trò chơi → Cập nhật game. Khi có stable release ký hợp lệ và sequence cao hơn, game thông báo; người chơi chọn tải/cài. Android cần xác nhận hệ thống, không cài âm thầm. Bản beta vẫn có updater nhưng không là feed stable.
- Chơi đơn và co-op Wi-Fi offline; tải cập nhật cần Internet. Web: https://rag-svv-web.pages.dev/

Kiểm tra tự động trên native runtime cách ly và audit chữ ký là điều kiện đóng gói. Chưa nghiệm thu cài đè thực tế trên PC/điện thoại của người chơi, cảm ứng, tay cầm và Wi-Fi hai thiết bị. Sao lưu trong game trước khi nâng phiên bản; Save không tự đồng bộ giữa Web, PC và Android. Sau khi chủ dự án nghiệm thu, có thể promote đúng release đã ký sang stable, không cần build lại. Không thay app ID, khóa ký hay thư mục save.

File windows-game.zip và updates-*.json dành cho updater, người chơi chỉ tải gói PC hoặc APK.
