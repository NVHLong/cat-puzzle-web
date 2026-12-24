# Phase 4 · 10 màn đầu

**10/10 màn có nghiệm và thắng trong Godot 4.7.2.** So với `phase3-approved-calico` (`616cfe7`). [Ảnh 10 màn](visual/phase4/levels.png) · [Map và Victory](visual/phase4/progression.png) · [Log Godot](visual/phase4/runtime.txt)

## Trước → sau

Điểm do solver tính từ số mèo chờ, khả năng xoay, đặc tính và số nước bắt buộc. Điểm không tính thời gian. Cột giây dùng 0 cho màn không giới hạn. Trước đây cả 10 màn đều dùng Sunny Cream.

| LV | Điểm | Số nghiệm | Giây | Phòng mới | Trọng tâm |
|---:|---:|---:|---:|---|---|
| 1 | 4,2 → 4,2 | 1 → 1 | 0 → 0 | Sunny Cream | Giữ hướng dẫn xoay và phủ ô nắng. |
| 2 | 8,2 → 6,2 | 2 → 1 | 0 → 0 | Sunny Cream | Khóa Mochi, còn 3 mèo. Học kề bể cá và phủ đệm. |
| 3 | 7,2 → 7,2 | 2 → 3 | 0 → 0 | Cozy Lavender | Xoay chữ L, mỗi mèo có tối đa một nhu cầu. |
| 4 | 11,2 → 11,2 | 1 → 2 | 0 → 0 | Cozy Lavender | Một mèo cần cả nắng và bể cá. Thêm cuộn len. |
| 5 | 16,2 → 17,0 | 1 → 1 | 0 → 0 | Matcha Balcony | Đặt cặp buddy kề nhau, giảm gợi ý vị trí. |
| 6 | 19,2 → 17,7 | 2 → 2 | 0 → 0 | Matcha Balcony | Hai mèo shy tránh một mèo loud cố định. |
| 7 | 23,2 → 21,0 | 1 → 3 | 0 → 0 | Starry Room | Phối hợp buddy và shy trên các mèo riêng. |
| 8 | 25,7 → 24,2 | 2 → 2 | 120 → 150 | Starry Room | Lần đầu tính giờ, 7 mèo chờ, một mèo shy. |
| 9 | 31,2 → 22,2 | 7 → 8 | 0 → 0 | Starry Room | Nghỉ giữa hai màn khó, làm quen bàn 5×5 với 2 mèo khóa. |
| 10 | 26,7 → 26,5 | 1 → 1 | 180 → 120 | Starry Room | Khóa mèo loud ở mép, cặp buddy cùng shy, nghiệm duy nhất. |

Giữ kích thước bàn, ID, hình khối, luật và số lượt không giới hạn. Cố định `start_rot` cho mèo chờ xoay được để mỗi lần thử có cùng độ khó ban đầu. Lời giải mẫu cần 3 lần xoay ở LV8 và 4 ở LV10. Mốc 150/120 giây là đề xuất cần thử với người chơi.

## Kiểm chứng

- Đã đồng bộ khai báo `LEVELS` trong [trình sinh](../tools/generate_levels.py) và [JSON](../data/levels.json). Chạy lại `validate_level` và `analyze_level_difficulty` lấy trực tiếp từ `616cfe7` trên JSON mới. Mỗi lời giải khớp biên, vật cản, độ phủ, nhu cầu và đặc tính. Bỏ riêng buddy hoặc shy trong bản thử LV10 đều làm số nghiệm tăng từ 1 lên 2.
- Godot Compatibility 720 × 1280, save QA riêng, **0 ERROR / 0 WARNING**. Xoay và thả từng mèo theo lời giải qua `_handle_drop_piece`, không dùng booster. Đã thử hết giờ LV8 và LV10 bằng cách hạ thời gian còn lại. Chưa đo thời gian chơi thực tế hoặc thử trên thiết bị mobile. Log còn các dòng `ART TODO` về hình thay thế của một số skin.
- Map 1–5 lần lượt dùng Sunny, Lavender, Matcha, Starry, Starry. Đã kiểm tra sàn, thảm, tường, kệ, bóng mèo, phím B và chuyển màn khi đang đổi phòng. Nhạc theo phòng thuộc giai đoạn âm thanh sau.
- World Map có 10 nút, tối đa 30 sao. NEXT theo thứ tự ID, LV10 về Map. Đã kiểm tra tải lại save và thử danh sách thiếu ID 4 trong bộ nhớ. Bộ tọa độ hiện có 10 vị trí, cần bổ sung vị trí khi thêm màn.

Giữ nguyên 15 sheet WebP, `skin_presets.json` và `frame_anchors.json`. Dừng chờ duyệt Phase 4.
