# Cat Puzzle · Phase 1 — Visual Audit

**Checkpoint `0f7780c`** trên master, 710 file gồm 610 file mới được theo dõi. Không thay đổi gameplay hay asset nguồn. [Bảng lỗi P0/P1/P2](UI_VISUAL_AUDIT.md) · [12 ảnh tổng hợp](visual/screens.jpg) · [Video phụ kiện](visual/accessories.mp4).

## Phạm vi đã chạy

- Godot 4.7.2.stable.official.ed1daf0bf, Windows, OpenGL Compatibility, Intel Iris Xe, viewport 720 × 1280, bước thời gian cố định 30 fps. [Log](visual/runtime.txt).
- QA trên bản sao có thư mục lưu riêng. Trình điều khiển ngoài repo nạp Main.tscn, gọi điều hướng và tín hiệu hiện có. Chụp PNG trực tiếp sau khi Godot vẽ xong. Victory dùng auto_solve của LV1. LV8 mở trực tiếp để xem khay đông mèo.
- Phụ kiện được ghi riêng bằng CatPiece trong Godot. Kết quả không xác nhận thao tác cảm ứng, hiệu năng thiết bị hay bản WebGL. Không chạy xuất bản, không kiểm thử âm thanh.

## Kiến trúc giữ lại

Main kết nối GameManager, BackgroundController, BiomeVFX và ScreenRouter. Bốn autoload là SaveManager, AnalyticsManager, SoundManager và LevelData. Gameplay đọc JSON, UI chủ yếu dựng bằng GDScript.

| Tài liệu | Phạm vi |
|---|---|
| [Nhân vật](CHARACTER_ASSET_AUDIT.md) | 249 frame, nhận diện và viền xanh |
| [Chuyển động](ANIMATION_SYSTEM_AUDIT.md) | Phụ kiện, frame chuyển trạng thái |
| [Level](LEVEL_SYSTEM_AUDIT.md) | Dữ liệu và luật hiện hành |
| [Màn hình](UI_VISUAL_AUDIT.md) | Ảnh gốc và danh sách lỗi |
| [Đề xuất](PROPOSED_REDESIGN_PLAN.md) | Thứ tự xử lý sau khi duyệt |
