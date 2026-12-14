# Phát hành Ragnarok QVTD: "Build all + public"

Một workflow duy nhất: `.github/workflows/release.yml`, công cụ: `.github/release-tool/release.py`.

## Khi chủ dự án nói "Build all + public"

1. Trên nhánh nguồn: tăng `sequence` và `version` trong `midgard-offline/config/client-updates.json`, commit, push.
2. Trên `release/ragnarok-web`: ghi `.github/release-request.json` rồi push:

```json
{"mode": "build-public", "source": "<SHA đầy đủ 40 ký tự>", "channel": "beta", "web": true}
```

(Hoặc Actions → "Ragnarok QVTD - Build all + public" → Run workflow.)

Workflow tự build Web, Windows, Android song song, chạy QA, kiểm chữ ký, public bộ cài,
cập nhật feed, deploy Web, kiểm lại link/feed thật và ghi báo cáo ở trang run.
Web lỗi không chặn Windows/Android. Sau khi lỗi, sửa rồi dùng **Re-run failed jobs**.
Muốn có thêm ghi chú phát hành: thêm `.github/release-notes/<sequence>.md`.

Chế độ khác: `build-only` (thử toàn bộ build, không public, tự xóa draft tạm);
`publish-draft` + `draft_release_id` (public draft đã build, không build lại).

## Beta và stable

- **beta**: GitHub prerelease + feed `test-channel`. Chỉ người bật "Nhận bản beta" trong game nhận được.
- **stable**: release "latest" + feed `releases/latest`. Mọi người chơi nhận được.

Chỉ quảng bá stable khi chủ dự án nói rõ. Không build lại: gửi `publish-draft` với ID của release beta:

```json
{"mode": "publish-draft", "source": "<SHA>", "draft_release_id": 123, "channel": "stable", "stable_approval": 243018, "web": false}
```

## Không được đổi

Package ID, khóa ký APK/updater, namespace Save, tên tệp asset (manifest đã ký và delta trỏ theo tên).
Tên hiển thị đổi bằng label của asset. Không đưa lại Donate. Chưa thử máy Android thật thì ghi rõ.

## Giới hạn hiện tại

- Bản publisher mới (khác 0.3.6.1) cần cập nhật `tools/prepare-w49-publisher.py` trước.
- Workflow cũ (original-web-publish, native-client-release, w49-web-beta5-publish) đã tắt tự chạy.
