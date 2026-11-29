# Thưởng Emp / World Boss cục bộ

Đây là luật khởi điểm cho bản co-op offline, chưa phải kết luận đã cân bằng qua chơi thử. Addon `original-addons/coop_rewards.gd` chỉ nhận kết quả đã được adapter trận gốc xác minh; không mở dịch vụ nhận thưởng từ dữ liệu khách gửi lên.

| Hoạt động | Lượt đạt đầu tiên trong ngày UTC | 4 lượt đạt tiếp theo | Sau đó |
| --- | --- | --- | --- |
| Emp: hoàn thành 60 giây, phá ít nhất 1 Emperium | 15.000 Zeny + 3 Oridecon + 3 Elunium | Mỗi lượt 1.500 Zeny + 1 Oridecon + 1 Elunium | Vẫn chơi và ghi thành tích; không thêm thưởng |
| World Boss: hạ MVP thật, nhân vật còn sống | 30.000 Zeny + 6 Oridecon + 6 Elunium + 1 Enriched Oridecon + 1 Enriched Elunium | Mỗi lượt 3.000 Zeny + 1 Oridecon + 1 Elunium | Vẫn chơi và ghi thành tích; không thêm thưởng |

Giới hạn World Boss dùng chung cho sáu boss, không nhân sáu lần. Mỗi người thật nhận vào hồ sơ riêng; bot không có ví thưởng và không nhân phần thưởng của chủ phòng. Tổng trần mỗi ngày của cả hai hoạt động là 63.000 Zeny, 17 Oridecon, 17 Elunium và mỗi loại Enriched 1 viên. Không cấp Poring Coin, Legendary Coin, thẻ hiếm hoặc trang bị từ bộ luật này. Rương tuần và bảng hạng cộng đồng của tác giả vẫn là hệ thống riêng.

Các giá trị này ưu tiên một lượt đáng chơi và giới hạn lợi ích cày lặp. Cần đo thời gian hạ từng boss, tiến độ build và hiệu quả tổ đội 1–4 người trước khi kết luận cân bằng. Thưởng này không được áp cho phiêu lưu thông thường, vốn giữ đường thưởng gốc.

## API cho adapter trận thật

- `new_token(unix_time=-1)`: gọi một lần ngay khi bắt đầu trận; giữ nguyên token qua mọi lần mở kết quả / gửi lại xác nhận. Token gồm ngày UTC và nonce ngẫu nhiên, không tạo lại khi nhận thưởng.
- `plan(profile, activity, token, result, utc_day)`: hàm thuần, trả `ok`, bản sao `profile` hoàn chỉnh và `reward`, hoặc `ok=false` cùng `reason`. Không ghi tệp, không sửa đầu vào.
- `settle(save_node, activity, token, result, unix_time=-1)`: kiểm tra hồ sơ offline, khóa nhập save, flush tiến trình đang chờ, rồi ghi ví + vật liệu + thống kê + biên nhận trong cùng lần flush nguyên tử hiện có. Chỉ báo thành công sau flush. Nếu thất bại thì khôi phục dữ liệu trong RAM; có thể thử lại cùng token.

`activity` là `festival` hoặc `world_boss`. Dữ liệu chung: `humans` 1–4 và `bots` 0–3, tổng không quá 4; `cancelled=true` luôn từ chối.

- Festival: `{completed:true, seconds:60.0, checks:1, damage:123.0, humans:2, bots:2}` từ trạng thái `done` và điểm của Festival gốc.
- World Boss: `{victory:true, native_death:true, boss_id:"baphomet", boss_hp:0.0, player_alive:true, humans:2, bots:2}` từ sự kiện chết của đúng boss gốc; không suy ra thắng chỉ vì đóng cửa sổ hoặc về thị trấn.

Sáu boss hợp lệ: Baphomet, Osiris, Eddga, Mistress, Maya, Dark Lord. Bộ luật không tự xác minh mạng hoặc engine: adapter phải xác nhận chủ phòng, trận, người nhận và kết quả gốc trước khi gọi; không nối thẳng vào RPC với dictionary tùy ý từ khách.

## Lưu và chống nhận lặp

Ledger riêng trong `settings.svv_coop_rewards_v1`, không đổi schema hồ sơ gốc. Token được ghi cùng thưởng, tối đa 5 token cho mỗi hoạt động trong mỗi ngày. Chỉ giữ ngày hiện tại và hôm trước; token hết hạn không được thanh toán lại. Trận qua nửa đêm vẫn được nhận vào hạn mức của ngày bắt đầu. Đồng hồ lùi trước ngày đã ghi bị từ chối.

Đây là hạn mức kinh tế cục bộ và chống nhận trùng do lỗi/retry, không phải chống sửa save hay chỉnh đồng hồ của game online. Lưu Web vẫn cần xác minh IndexedDB trên thiết bị; flush thành công của engine chưa chứng minh dữ liệu đã đồng bộ sang thiết bị khác.
