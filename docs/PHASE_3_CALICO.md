# Phase 3 · Calico 1×2

**Chờ duyệt mỹ thuật.** Nhánh `phase3/calico-frame-anchors` tách từ `9ca6842`. Chỉ áp dụng cho Calico trong Gameplay. Đã so từng byte của 15 sheet WebP và `skin_presets.json` với checkpoint gốc.

[Video trước](visual/accessories.mp4) · [Video mới](visual/phase3/accessories.mp4) · [So sánh 5 thời điểm](visual/phase3/comparison.png) · [33 frame ngang và dọc](visual/phase3/calico.png) · [Bảng đo từng mẫu](visual/phase3/deviation.csv)

## Kết quả ở ô 128 px

| Phép đo (px) | Trước | Sau | Giới hạn |
|---|---:|---:|---:|
| Băng đô, sai lệch lớn nhất ở 037–041 | 20,428 | 0,384 | 2 |
| Băng đô, sai lệch lớn nhất khi quét 33 frame | 20,428 | 1,025 | 2 |
| Mặt nạ, sai lệch lớn nhất khi quét 33 frame | 45,261 | 0,646 | 2 |
| Băng đô, độ nhảy Y ở 074 → 075 | 3,092 | 0,000 | 0,5 |
| Mặt nạ, độ nhảy Y ở 074 → 075 | 25,348 | 0,000 | 0,5 |
| Mặt nạ, độ nhảy Y ở 055 → 056 của lượt Tween | 25,3479 | 0,0001 | 0,5 |

- **Độ nhảy** đo trực tiếp khi thân giữ nguyên `to_sleep` F10. Ở 074 → 075, Y cũ đi từ 58,436 xuống 33,088. Y mới giữ 63,975. 055 → 056 thuộc lượt Tween riêng, không phải mốc 055 → 056 của MP4.
- **Sai lệch** là khoảng cách Euclid từ pivot đến mốc căn tay đề xuất trên từng ảnh 320 × 168. Cùng một mốc cho cả hai phiên bản. Quy đổi bằng `(xy − [125.5,80]) × (128 × 0.92 × 1.05 / 132) + [128,64]`. Các cột `target_source_*` lưu mốc cần duyệt. Phase 2 chưa có bộ điểm chuẩn độc lập. Kết quả ≤ 2 px phụ thuộc vào việc duyệt các mốc này.
- **Quan sát** ở 1,27–1,37 s, hai đầu băng đô nằm trước chân tai, phía trên mắt. Mặt nạ vẫn ở trán khi mắt mở, hạ dần sau khi mắt khép rồi đi ngược lúc thức. Ba món đều đặt phía trước với `occlusion: none`. Chưa hỗ trợ phụ kiện cần lớp che riêng sau tai.

## Hành vi và phạm vi

- [Dữ liệu v1](../data/frame_anchors.json) gồm 12 idle, 11 to_sleep, 10 to_react. CatPiece lấy đúng frame atlas, áp neo và bóng trong cùng lượt vẽ. Tween chung điều khiển nhún, hủy callback cũ khi đổi biểu cảm. AccessoryPlacer tiếp tục xem preset gốc.
- [CATS → SKINS → CALICO](visual/phase3/equipment.png) lưu lựa chọn vào `equipped_presets.calico_1x2`. Auto giữ phân bổ preset cũ, Default bỏ phụ kiện. Skin 1×2 đã sở hữu và đúng hình được ưu tiên hơn skin trong level. Save mặc định đã trang bị Calico nên cả ba khối 1×2 ở level 8 có thể trông giống nhau. ID khối, vị trí và điều kiện thắng giữ nguyên.
- Đã thử tải save thiếu trường mới, chọn từng mục qua tín hiệu giao diện, tải lại và mở level 8 với cả 5 lựa chọn. Dùng bản sao riêng và save QA. Chưa thử thao tác cảm ứng trên thiết bị hay bản Web.

## Đối chứng

[Log Godot 4.7.2](visual/phase3/runtime.txt) · [Tọa độ video gốc](visual/motion.csv) · [Tọa độ video mới](visual/phase3/motion.csv) · [Preset cũ 30 fps](visual/phase3/baseline30.csv) · [30 fps](visual/phase3/test30.csv) · [60 fps](visual/phase3/test60.csv)

- Compatibility, 720 × 1280, 0 ERROR / 0 WARNING trong các lượt cuối. Hai thông báo ART TODO về `mochi_1x1` và `orange_l3` nằm ngoài phạm vi. MP4 H.264 dài 7,70 s, trùng mode, clip và frame với cả 231 mẫu của Phase 1.
- CSV kiểm tra gồm 231 mẫu chuyển mode, 100 mẫu Tween ở 30 fps và 33 mẫu quét tĩnh. Ở 60 fps hai phần đầu tăng gấp đôi. Mẫu Tween chuyển ngủ ở 15, thức ở 56 và ngắt nhanh ở 76 → 77 theo mốc 30 fps. Đã kiểm tra REACT_HOLD, CATNIP, góc 0°/90°, lớp bóng và cả nơ. Quy đổi pivot từ tọa độ toàn cục về hệ thân. Độ lệch lớn nhất khi gặp lại cùng clip/frame dưới 0,00025 px.
- Lượt đối chứng Tween và quét tắt neo mới để dùng preset cũ. Lần kiểm tra độ phủ đầu tiên phát hiện video chỉ hiện 32 frame khác nhau. `forward_to_idle` đổi ngay sang idle trong lượt xử lý F09 của to_react. Đã ép hiển thị riêng từng frame trong bản QA để kiểm đủ 33, giữ nguyên nhịp phát của game.
