# Phase 5 · Batch 1 · Splash và Hub

[Splash](visual/phase5/batch1/splash.png) · [Hub](visual/phase5/batch1/hub.png) · [Log QA](visual/phase5/batch1/runtime.txt)

## Chỉnh trong Godot 2D

- Mở [Hub.tscn](../scenes/Hub.tscn). Kéo trực tiếp `TopBar`, `HomePage/TitleSign`, `HomePage/RugGroup`, từng mèo trong `RugGroup/Cats` hoặc các nút trong `BottomNav`. Kéo node cha của mèo để bóng đi theo. Lớp `Light` khóa chọn trên canvas, chỉnh được từ Scene Tree.
- [TitleSign.tscn](../scenes/ui/TitleSign.tscn) dùng chung cho hai màn. Chỉnh nội dung biển tại đây và đặt vị trí riêng trên từng màn. [Splash.tscn](../scenes/Splash.tscn) căn giữa `Center/Composition`. Kéo các node con trong nhóm này.
- [Theme UI](../assets/ui/cozy_25d_theme.tres) dùng Nunito 600, số đếm 800 và chữ đậm 900. [Nguồn Google Fonts](https://github.com/google/fonts/tree/main/ofl/nunito) · [Giấy phép OFL](../assets/fonts/OFL.txt). Font được đóng gói trong game.

## Kiểm chứng

Godot 4.7.2 Compatibility trên Windows, bản sao và save QA riêng. Nhập từ cache trống, chạy 720 × 1280 và 360 × 640 đều có **0 ERROR / 0 WARNING**. Tâm Splash là (360, 640) ở độ phân giải gốc. Đã thử VI/EN, save mới vào LV1, save qua hướng dẫn vào Hub, 5 mèo chuyển frame, 5 nút, Settings, bỏ qua quay Gacha, cập nhật vé và ẩn taskbar khi chơi.

Đã dùng PackedScene và ResourceSaver mô phỏng chỉnh vị trí, kích thước, lưu và mở lại bản thử. Biển, Calico, ô Xu Cá và Shop giữ chỉnh sửa qua các tab và khi đổi chiều cao 1280 → 1600 → 1280. Chưa kéo tay bằng chuột trong Editor hay thử trên điện thoại thật.

Chạm lại tab đang mở để về Home. Mã Gacha cũ được tách ra để giữ hoạt động của tab. GameplayHUD và bố cục riêng của các tab khác chờ đợt sau.
