# Wave 37 — Việt hóa bổ sung nền 0.2.13

Mốc: release b027d2b, Publish #23 đang phát hành. Phản hồi người chơi:
NPC và thanh nút vẫn giống bản trước trong khi Publish chưa deploy;
màn hình nâng cấp Kafra còn các chuỗi tiếng Anh. Đợt Wave 36 chỉ sửa UI
và dịch một số nhãn; không chứng minh đầy đủ Việt hóa 0.2.13.

Batch 064 dịch đúng 5 chuỗi nhìn thấy trong ảnh: Secret of the Runes,
Wandering Kafra, Root of Life, hai mô tả nâng cấp. Giữ nguyên các bản dịch
và số liệu phiên bản trước (batch 020); Root of Life mới dùng 250 quái/cấp,
+3 HP mỗi 10 quái sau mốc, 1250 ở cấp tối đa. Các chuỗi bổ sung cho tr()
được giới hạn đúng các khóa UI đã thấy, không sửa dữ liệu nâng cấp.

Đợt rà catalog dùng direct 0.2.11 + patch ghim 0.2.13 của repo, so ID và
English trước/sau để đếm chuỗi mới/đổi còn thiếu. Bảo toàn tên skill,
item, card, pet, chỉ số và tên riêng theo TRANSLATION_POLICY. Chạy
localizer thật trên project tạm và đối chiếu cả 5 mục qua ID gốc;
nếu không khớp catalog thì báo rõ, không tự công nhận runtime.
Chỉ xuất số liệu và danh sách tối đa 24 khóa UI liên quan cần rà tiếp,
không xuất catalog gốc đầy đủ, tài nguyên, Save hay credential.
Các cụm Se busca/Socket Enchant cần đối chiếu ngữ cảnh, không đổi tên
người chơi giả lập hoặc tên riêng chỉ vì chúng không phải tiếng Việt.

Chưa kiểm thử ảnh màn hình nâng cấp runtime. Chưa deploy đợt Việt hóa;
không cắt ngang Publish #23, không quay lại pipeline legacy, không thay
domain hoặc namespace Save. Sau source review, sửa các khóa xác minh
được rồi chạy candidate 0.2.13 và kiểm tra màn hình trong game.
