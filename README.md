# SafariHTPN

Tweak cho Safari trên iOS đã jailbreak: thanh gắn liền dưới Safari, 1 đến 3 hàng, mỗi hàng 5 đến 8 nút tùy chỉnh, chặn phiền, bắt media và trình tải nhiều luồng.

Đang trong giai đoạn thử nghiệm. Chỉ hỗ trợ jailbreak rootless, iOS 15 trở lên.

## Lấy file .deb

1. Mở nhánh [`builds`](../../tree/builds), tải file `.deb` mới nhất (không nén zip).
2. Cài bằng Sileo hoặc Filza rồi mở lại Safari.

Tự build khi đã có Theos: `make package`.

## Dùng

- Giữ lên thanh dưới để mở phần tùy chỉnh nút và cài đặt.
- Vuốt ngang trên ô địa chỉ để đổi tab, vuốt lên để mở lưới tab, giữ nút **+** hoặc **Tab mới** để mở lại tab vừa đóng.
- Cài đặt có trong app **Cài đặt > SafariHTPN** và trong Safari.
- Từ 2 tab trở lên thì có dải tab phía trên.
- Cuộn xuống thì thanh thu nhỏ, cuộn lên thì mở lại.
- Safari sập 3 lần liên tiếp ngay sau khi mở thì lần mở sau tweak tự tắt.

## Giới hạn hiện tại

- Tab dùng API riêng của Safari, tên method đổi theo iOS. Nếu nút tab báo chưa hỗ trợ, bấm **Copy chẩn đoán** và gửi lại.
- Chưa có: nhóm tab, tiện ích, tải HLS (`.m3u8`).
- Nút **Dịch** mở trang qua Google Dịch, địa chỉ trang được gửi cho Google.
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
| `Layout.m` | Ẩn thanh gốc, chừa chỗ cho thanh mới |
| `Prefs/` | Trang trong app Cài đặt |
| `Overlay.m` | Nhập địa chỉ trên thanh, chỉnh nút tại chỗ |
| `Folder.m` | Nơi lưu trong app Tệp |
| `Actions.m` | Danh sách nút và việc từng nút làm |
| `Dock.m`, `Panels.m` | Giao diện |
