# Hoạt động co-op trên Wi-Fi

`SVVCoopActivities` là lớp điều phối tự viết trên combat gốc. Nó không gọi máy
chủ World Boss, máu cộng đồng, bảng xếp hạng hoặc thưởng chính thức. Ghép máy và
UI phòng do `SVVLocalCoop` quản lý; helper `patch-local-coop-activities.py` chỉ
thêm các hook vào những hàm đã kiểm tra trong client phục hồi riêng.

## Đội hình và build

- Tối đa bốn thành viên, người thật được ưu tiên và bot lấp số chỗ còn lại.
- Chủ phòng chọn một build đã lưu của chính mình; mỗi khách chọn build của
  mình qua hộp chọn gốc. Không sao chép build chủ phòng cho khách.
- Bot dùng build đã lưu cùng nghề nếu có; nếu chưa có, giữ nhân vật bot gốc.
  Vì vậy bot chưa có build không được coi mạnh ngang người chơi đã hoàn thiện.
- Việc chọn build không tiêu hao build. Lượt phiêu lưu đang lưu phải được tiếp
  tục hoặc kết thúc trước. Nếu đội hình/build chủ phòng thay đổi lúc chờ, phải
  chọn lại; hết hai phút thì hủy chọn build.

## Emp

Giữ nguyên đấu trường Comodo, mục tiêu, đồng hồ 60 giây, cơ chế đánh và đồng bộ
Festival của client gốc. Máu Emperium dùng hệ số
`1 + 1,1 × (sức đội quy đổi − 1)`. Mỗi người thật tính 1; mỗi bot tính
`clamp(cấp bot / cấp trung bình người thật, 0,25, 1)`. Hai người cấp 80 kèm hai
bot cấp 1 tương đương sức đội 2,5, tức máu mục tiêu ×2,65 thay vì ×4,3. Bot
ngang cấp người thật vẫn tính đủ 1. Đây là điều chỉnh HP, không tự tăng cấp,
trang bị hoặc sát thương cho bot. Điểm là sát thương thật trong trận; solo và
đội không có cùng lượng máu mục tiêu. Không tạo đối thủ hoặc thứ hạng giả.

Tất cả lối vào Emp thông thường đi qua lớp hoạt động này. Kết quả solo vẫn
giữ kỷ lục cục bộ cũ. Thử lại tạo token trận mới; không nhận lại thưởng bằng
cách mở lại bảng kết quả. Xem [thưởng offline](COOP_REWARDS.md).

## World Boss riêng

Chọn một trong sáu MVP: Baphomet, Osiris, Eddga, Mistress, Maya, Dark Lord. Đây
là trận săn riêng của đội, dùng bản đồ, boss, kỹ năng và cơ chế `MvpRaid` gốc,
không phải tiến độ máu chung của cộng đồng online. Thay phần hệ số máu tổ đội
gốc bằng hệ số sức đội quy đổi ở trên đúng một lần khi boss xuất hiện, trước
đòn đầu tiên; giữ sát thương và cơ chế raid gốc. Không nhân hệ số tổ đội thêm
một lần nữa. Giới hạn giao chiến 240 giây.

Chế độ này chặn loot, Ymir và thành tích của lượt phiêu lưu thông thường để
không trả hai đường thưởng. Chỉ hook hạ gục của combat gốc, boss đúng trận và
HP đã về 0 mới xác nhận thắng. Quái phụ không trả thêm loot. Nhân vật có thể
gục và hồi sinh theo luật co-op gốc; không dùng hồi máu vô hạn của phòng tập.
Kết thúc trận dùng hộp kết quả riêng, bỏ qua việc bán túi đồ, thưởng lượt
phiêu lưu đầu ngày, tạo build và kiểm thành tích của bảng kết quả phiêu lưu.

Chủ phòng xác nhận kết quả cho người tham gia; khách chỉ nhận kết quả từ peer
chủ phòng cho đúng token trận đang chơi. Mỗi máy lưu thưởng riêng vào profile
của mình; thêm bot không nhân tiền. Quy tắc thưởng ban đầu yêu cầu nhân vật
còn sống lúc thắng, và có giới hạn nhận thưởng mỗi ngày UTC.

## Lưu và kiểm chứng

Ví tiền, nguyên liệu và biên nhận thưởng dùng cùng giao dịch lưu. Nếu flush
lỗi, giao diện báo chưa cấp thưởng và thử lại; không bắt đầu hoạt động mới khi
còn biên nhận chờ lưu. Biên nhận chờ trong RAM không phải bảo đảm phục hồi sau
khi đóng chương trình trước khi ghi thành công.
Hộp kết quả hiện rõ số Zeny và từng nguyên liệu đã ghi thành công. Hết giới
hạn thưởng sẽ có thông báo; không hiện số tiền như đã nhận khi giao dịch lỗi.

Nếu chủ phòng ngắt kết nối trong Emp hoặc World Boss, khách dừng hoạt động và
có nút về Prontera; không chuyển sang màn kết quả phiêu lưu hoặc tự tạo chủ
phòng mới. Trận chưa có kết quả xác nhận không cấp thưởng. Thưởng đã xác nhận
vẫn được giữ, kể cả biên nhận đang thử ghi lại khi ổ đĩa lỗi; mất kết nối không
phát thêm thưởng và không hủy giao dịch đã hoàn tất.

`review/local-coop-activity-hooks-qa.py` kiểm tra giới hạn các hàm bị vá,
idempotence, lỗi hook thiếu và thứ tự ghép với bản vá Festival offline trên
nguồn 0.2.11/0.2.13. Kiểm tra đó không chứng minh đã chơi xuyên PC/Web/Android
hay đã cân bằng. Cần kiểm chứng trận thật với nhiều người, nhiều mức build,
bot và kết nối thiết bị thật trước khi chốt cân bằng/phát hành.
