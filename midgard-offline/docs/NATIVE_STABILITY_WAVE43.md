# Wave 43 — lỗi vòng đời UI và cache tài nguyên cục bộ

Ngày kiểm tra: 01/12/2026. Nền: nhánh bàn giao Wave 42. Đây là kết quả
kiểm tra cục bộ riêng, không phải nghiệm thu toàn bộ gameplay hoặc bản public.

## Hai lỗi đã tái lập và sửa

`tools/patch-native-stability.py` chỉ vá hai điểm:

- Profile mới chưa có thư mục `user://save_snapshots`: `_snapshots()` trả về
  danh sách rỗng trước khi gọi API liệt kê thư mục. Không tạo/xóa snapshot và
  không đổi tên, định dạng, khóa, nội dung hoặc cơ chế rescue của Save.
- Timer xác nhận nút Prontera sống 3 giây nhưng bắt trực tiếp Button/Label của
  rail. Khi chuyển cảnh giải phóng rail trước timeout, Godot báo hai lỗi
  `Lambda capture ... was freed`, dù callback có `is_instance_valid`.
  Callback mới giữ `WeakRef` và lấy node còn sống khi timer thực sự chạy.
  Thời gian xác nhận vẫn 3 giây, nút và nhãn còn sống vẫn được khôi phục.

`review/run-native-stability-qa.py` trích riêng các phương thức đã xác minh từ
project riêng của người dùng và chạy bằng Godot 4.7.2, profile riêng:

| Ca kiểm tra | Trước | Sau |
| --- | --- | --- |
| Rail bị giải phóng trước timeout | 2 lỗi capture freed | 0 lỗi |
| Rail còn sống đến timeout | Khôi phục nhãn/trạng thái đúng | Khôi phục đúng, 0 lỗi |
| Chưa có thư mục snapshot | 1 lỗi liệt kê thư mục | 0 lỗi, danh sách rỗng |
| Đã có các snapshot | Lọc đúng profile, sắp xếp hai chiều đúng | Không đổi |

Báo cáo runtime: `work/wave43/native-stability-7408c76edb4a/report.json`.
6 bài Python kiểm tra tính lặp lại, guard signature và từ chối patch drift
đã đạt. Fixture timer dùng 0,03 giây để tái lập vòng đời nhanh; patch thật
vẫn dùng 3 giây. Đây chưa phải bằng chứng đã chơi hết mọi đường chuyển cảnh.

## UID cache sau phục hồi

Metadata `.import` của bản đồ vẫn giữ UID gốc, trong khi clone project chỉ
copy payload `.ctex`/`.scn` có thể thiếu `.godot/uid_cache.bin` đã hoàn thành
editor import. Godot sẽ dùng đường dẫn dự phòng nhưng ghi hàng trăm cảnh báo.

`review/run-local-uid-cache-qa.py` tạo fixture riêng của cùng một cached scene
Prontera và 259 texture, không sửa project nguồn. Copy cache UID từ project
có cùng đường dẫn/tài nguyên sau editor import loại được 259/259 cảnh báo;
scene vẫn nạp được, không lỗi. Hai lượt đo xen kẽ sau khi làm nóng cache:

| Lượt | Thiếu UID cache | Có UID cache |
| --- | --- | --- |
| 1 | 802,658 ms; 259 cảnh báo | 535,177 ms; 0 cảnh báo |
| 2 | 846,352 ms; 259 cảnh báo | 460,203 ms; 0 cảnh báo |

Báo cáo: `work/wave43/uid-cache-qa-960f3bbe7c39/report.json`. Đây là thời gian
nạp một scene headless; không suy ra FPS Web/điện thoại. Lượt đầu tiên thiếu
cache mất khoảng 5 giây, nhưng có ảnh hưởng làm nóng cache đĩa, nên không dùng
số đó để kết luận mức tăng tốc. Không chặn log, bỏ lỗi hoặc đăng ký UID chồng
lên UID đã có. Chỉ tái sử dụng cache giữa các project có cùng đường dẫn và
metadata; editor import đầy đủ vẫn là nguồn tạo cache đúng.

## Tái kiểm

```text
python -m unittest discover -s midgard-offline/tests -p test_native_stability_patch.py
python midgard-offline/review/run-native-stability-qa.py --godot <Godot-4.7.2> --reference <private-unpatched-reference>
python midgard-offline/review/run-local-uid-cache-qa.py --godot <Godot-4.7.2> --project <private-project-after-editor-import>
```

Thư mục `work/` và fixture có tài nguyên gốc không được commit. Không có
deploy, thay đổi firewall, gameplay, phần thưởng hoặc Save người chơi trong
nhóm kiểm tra này.
