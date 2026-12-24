# SafariHTPN

Tweak cho Safari trên iOS đã jailbreak: thanh gắn liền dưới Safari, 2 hàng, mỗi hàng 5 nút tùy chỉnh, chặn phiền, bắt media và trình tải nhiều luồng.

Đang trong giai đoạn thử nghiệm. Cần iOS 14 trở lên (rootful) hoặc iOS 15 trở lên (rootless).

## Lấy file .deb

1. Mở tab **Actions** trên GitHub, chọn lần chạy mới nhất của **Build deb**.
2. Tải `SafariHTPN-rootless` (Dopamine, palera1n rootless) hoặc `SafariHTPN-rootful`.
3. Giải nén, cài file `.deb` bằng Sileo hoặc Filza rồi mở lại Safari.

Tự build khi đã có Theos: `make package THEOS_PACKAGE_SCHEME=rootless`.

## Dùng

- Giữ lên thanh dưới để mở phần tùy chỉnh nút và cài đặt.
- Cuộn xuống thì thanh thu nhỏ, cuộn lên thì mở lại.
- Safari sập 3 lần liên tiếp ngay sau khi mở thì lần mở sau tweak tự tắt.

## Giới hạn hiện tại

- Tab dùng API riêng của Safari, tên method đổi theo iOS. Nếu nút tab báo chưa hỗ trợ, bấm **Copy chẩn đoán** và gửi lại.
- Chưa có: lịch sử, dấu trang, Reader, tab riêng tư, nhóm tab, tiện ích, tải HLS (`.m3u8`).
- Nội dung có DRM không tải được và sẽ không được hỗ trợ.
- Tệp tải mặc định nằm trong thư mục riêng của Safari. Chọn **Nơi lưu tệp tải** trong Cài đặt để tự chuyển vào app Tệp.
- Nút **Tải Safari** mở danh sách tải gốc. Nếu không gọi được trên bản iOS đang dùng thì mở app Tệp.
- Tải tạm ngưng khi iOS dừng Safari ở nền, mở lại Safari để tiếp tục.

## Mã nguồn

| Tệp | Việc |
| --- | --- |
| `Core.m` | Cài đặt, hook, thông báo, chống sập lặp |
| `Web.mm` | Script trong trang, chặn phiền, bắt media |
| `Tabs.m` | Tìm và điều khiển tab |
| `Download.m` | Tải nhiều luồng, tải tiếp |
| `Folder.m` | Nơi lưu trong app Tệp |
| `Actions.m` | Danh sách nút và việc từng nút làm |
| `Dock.m`, `Panels.m` | Giao diện |
