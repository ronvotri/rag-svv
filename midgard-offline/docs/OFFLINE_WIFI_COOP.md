# Co-op Wi-Fi — Phiêu lưu, Emp và World Boss riêng

Nhánh phát triển: `feature/offline-wifi-coop`, dựa trên candidate 0.2.13 của
`feature/wave35-native-upstream-0213`. Giữ nguyên save và phần việc Cloud ở
nhánh nền. Đây là bản đang kiểm thử, chưa tự thay bản Web công khai.

## Chơi cùng bạn

Mở **Bạn bè → Co-op cùng Wi-Fi**, hoặc **L3 → Co-op cùng Wi-Fi** bằng tay cầm.
Hai thiết bị phải có cùng bản game và cùng mạng nội bộ.

1. Chủ phòng chọn **Tạo phòng → Mời một bạn** rồi gửi mã hoặc tệp `.txt`.
2. Bạn chọn **Nhận lời mời**, tạo phản hồi và gửi lại cho chủ phòng.
3. Chủ phòng chọn **Nhận phản hồi**. Giữ cả hai game mở đến khi hiện đủ đội.
4. Lặp lại với lời mời riêng cho người tiếp theo, tối đa bốn người kể cả chủ phòng.
5. Chủ phòng chọn Phiêu lưu, Emp hoặc một trong sáu World Boss riêng.

Lời mời hết hạn sau hai phút, phản hồi chỉ dùng một lần. Đây là ghép hai chiều
bằng mã/tệp, chưa có quét QR hoặc tự dò phòng. Cách ghép dựa trên thiết kế
Wi-Fi của PKMSVV; gameplay giữ đồng bộ chủ phòng và combat gốc của game này.
Bot nhường chỗ cho người thật để tổng đội không vượt quá bốn; lựa chọn bot
đã lưu vẫn được giữ để dùng lại sau đó.

Emp/Boss cũng chơi được với đội AI khi chưa tạo phòng. Mỗi người dùng build
của chính mình, được lưu từ lượt phiêu lưu đã kết thúc ở cấp yêu cầu của game
gốc; không sao chép build chủ phòng sang khách. Hết lượt đang lưu trước khi
vào hoạt động khác. Không nhập save trong phòng hoặc khi còn thưởng chờ ghi.

## Luật hoạt động

- Phiêu lưu giữ tiến trình và thưởng theo đường co-op gốc.
- Emp chạy đủ 60 giây; cần phá ít nhất một Emperium mới nhận thưởng.
- World Boss là raid riêng của tổ đội, tối đa 240 giây; dùng boss, bản đồ,
  kỹ năng và cơ chế gốc, không dùng máu chung cộng đồng/bảng hạng/rương tuần.
- Hai hoạt động có thưởng offline riêng và biên nhận chống nhận lặp. Xem
  [số thưởng và hạn mức](COOP_REWARDS.md).
- Máu mục tiêu tính theo sức đội: người thật trọng số 1; bot thấp cấp có trọng
  số thấp hơn. Ví dụ hai người cấp 80 và hai bot cấp 1 có hệ số HP 2,65 thay
  vì 4,3. Không thay sát thương boss hoặc tạo trang bị cho bot. Xem
  [adapter hoạt động và giới hạn](COOP_ACTIVITIES.md).

Save của mỗi người ở thiết bị của người đó. Co-op không tự chuyển save giữa
máy. Chủ phòng cần giữ game mở; chưa có chuyển chủ phòng hay tiếp tục trận
sau khi mất chủ phòng. Khi rời trận chưa thắng sẽ không nhận thưởng thắng.
Đã kiểm tra ngắt chủ phòng trong Emp bằng hai tiến trình: khách thoát trận,
không nhận thưởng nhầm, không kẹt pause và quay lại Prontera được.

## PC, Web và Android

Web dùng WebRTC sẵn trong Godot/trình duyệt. PC và Android dùng extension MIT
chính thức được tải và kiểm SHA-256 khi build; giữ toàn bộ giấy phép trong
gói build, không đưa binary vào Git. Android cần quyền INTERNET để mở socket
Wi-Fi; không có STUN/TURN, tài khoản hay máy chủ phòng bắt buộc.

Web phải tải/cache đủ tài nguyên trước khi mất Internet. Mạng khách hoặc
Wi-Fi bật cô lập thiết bị có thể chặn kết nối; giữ ứng dụng ở tiền cảnh.
Đã kiểm tra hai tiến trình Godot trên cùng PC; chưa nghiệm thu kết nối Web ↔
APK ↔ PC trên các thiết bị thật, hiệu năng điện thoại hoặc tay cầm vật lý.

## Kiểm chứng tái lập

```text
python tools/run-coop-rules-qa.py --godot <godot>
python tools/run-local-coop-qa.py --project <private-prepared> --godot <godot> --activity adventure
python tools/run-local-coop-qa.py --project <private-prepared> --godot <godot> --activity festival
python tools/run-local-coop-qa.py --project <private-prepared> --godot <godot> --activity world_boss
```

Chạy từ `midgard-offline/`; project riêng đã qua prepare/install và import.
Các probe tạo thư mục user riêng và chỉ dùng `--offline-test`, không đụng save
người chơi. Cần cho phép UDP cục bộ để kiểm tra RTC; môi trường chặn UDP sẽ
không ghép được. Kiểm tra thực tế đã qua phiêu lưu, Emp và trận Baphomet với
hai người thật và hai bot, bao gồm build riêng, ghi thưởng, reload hồ sơ mã
hóa và từ chối nhận lại. Đây chưa phải kiểm chứng cân bằng toàn bộ sáu boss,
mọi build và mọi cỡ đội.

Workflow **Wave 35 - 0.2.13 Web candidate** tự dựng lại từ nguồn chính thức,
chạy probe co-op rồi mới export Web. Tiếp tục phát triển trên Cloud bằng
nhánh này; không chạy pipeline legacy nền 0.2.0 để build candidate mới.
