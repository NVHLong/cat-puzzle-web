# Biome, phòng và nhạc · Phase 2

[Level](../data/levels.json) → [biome](../data/biomes.json) → [phòng](../data/stage_themes.json) → [SoundManager](../scripts/SoundManager.gd). Đây là quy tắc tích hợp đích. Chưa thay đổi runtime.

## Ánh xạ gameplay

Dùng `level.map_id` khớp `biomes[].id`. Biome giữ tên, accent và hạt trang trí. Room chọn nền, kệ, ánh sáng, bóng và BGM. Hai biome cuối dùng chung phòng đêm sáng dịu.

| map_id | Biome | LV hiện có | Room | BGM |
|---|---|---|---|---|
| 1 | living_room | 1–2 | sunny_cream | bgm_gameplay_sunny |
| 2 | bakery | 3–4 | cozy_lavender | bgm_gameplay_night |
| 3 | garden | 5–6 | matcha_balcony | bgm_gameplay_sunny |
| 4 | neon_arcade | 7–8 | starry_room | bgm_gameplay_night |
| 5 | space_station | 9–10 | starry_room | bgm_gameplay_night |

**Thứ tự chọn** — phím debug B khi kiểm định → map_id hợp lệ → khoảng level dự phòng khi thiếu hoặc sai map_id. Dự phòng LV1–10 Sunny, 11–20 Lavender, 21–30 Matcha, 31+ Starry. Ghi cảnh báo với ID sai. Debug chỉ có hiệu lực tới khi rời màn chơi hoặc nạp level mới.

Hiện [GameManager](../scripts/GameManager.gd#L119) gọi set_theme_for_level nên 10 màn đều dùng Sunny. Bảng trên theo set_theme_for_map của [BackgroundController](../scripts/BackgroundController.gd#L344). Sau tích hợp chỉ giải quyết room một lần. Không gọi hai bộ chọn nối tiếp. B đổi cả ánh sáng, bóng và nhạc theo phòng thực hiển thị.

| Room | Tường | Kệ | Alpha bóng kệ / mèo | Đèn |
|---|---|---|---|---|
| sunny_cream | #FFFFFF | #FFFFFF | 0,18 / 0,24 | #FFE6A8 |
| cozy_lavender | #EAE3F5 | #E8DFF0 | 0,20 / 0,26 | #F3D8FF |
| matcha_balcony | #E3F0E6 | #EAF0E2 | 0,17 / 0,22 | #E8FFD6 |
| starry_room | #D5DDF5 | #DCE0F0 | 0,22 / 0,28 | #FFE899 |

Giữ L0 sàn, L1 thảm, L2 prop, L3 ánh sáng cộng. Nhuộm một bộ tường/kệ chung bằng modulate. Grid, particle và Victory theo accent, giữ độ đọc của [UI](UI_DESIGN_TOKENS.md). Không lấy nền tối cũ của Neon hoặc Space phủ lên Starry.

## Âm thanh

- Splash sau tương tác, Home, World Map, Shop, Cats, Album, Rank dùng `bgm_hub_cozy`. Gacha và reveal dùng `bgm_gacha_excited`. Gameplay theo bảng. Settings, Pause, Victory và Defeat giữ nhạc màn cha, giảm âm khi mở modal và khôi phục khi đóng.
- Nguồn `raw_assets/audio_src/<id>.mp3` → bản dẫn xuất `assets/audio/bgm/<id>.ogg`, Vorbis stereo 44,1 kHz, 80–96 kbps, loop liền. Chờ thao tác đầu tiên trên web, giữ yêu cầu mới nhất. Crossfade 0,8 s khi đổi ID, không phát lại khi trùng ID.
- SoundManager điều phối phát nhạc. Loại bỏ yêu cầu BGM cạnh tranh từ BiomeVFX khi tích hợp. Năm bgm_id cũ trong biomes.json chưa khớp bốn tệp nguồn. Slider Settings 0–100 lưu riêng BGM và SFX. 0 là mute. SFX bao gồm UI, ducking không ghi đè mức lưu.

## Bản đồ và việc tồn đọng

World Map dựng từ ID thực của levels.json, sắp tăng dần. Chỉ tạo nút, đường nối và vùng chạm cho level tồn tại. Khóa theo save. Hiện có **10 nút, tối đa 30 sao theo dữ liệu**. Ảnh Phase 1 còn 12 nút. Ẩn cả 11–12 lẫn đoạn đường thừa. NEXT dùng ID kế tiếp trong danh sách, hết thì về Map. Báo thiếu vị trí khi số level vượt số điểm chuẩn.

| Mức | Phase dự kiến | Việc cần kiểm tra sau sửa |
|---|---|---|
| P1 | 3 | Calico trượt phụ kiện, Orange/Calico lệch nhận diện. Duyệt [mốc chuyển frame](FRAME_ANCHOR_SCHEMA.md). |
| P1 | 3–5 | [CatPiece.gd:198](../scripts/CatPiece.gd#L198) ưu tiên skin level, [GameManager.gd:147](../scripts/GameManager.gd#L147) tự gán preset. Skin đã trang bị đúng shape phải giữ khi đổi màn. Kiểm tra fallback LV8. |
| P1 | 5 | Splash lệch góc, lộ bàn. Kiểm tra cả khởi động mới và save cũ. |
| P1 | 6–7 | Chuẩn hóa 4 OGG, nối slider, xác nhận đổi nhạc đúng phòng sau B và sau đóng popup. |
| P1 | 7 | Gói local build/web/index.pck chỉ 5.940 byte, thiếu nội dung game trong audit. Export lại và xác nhận load scene, JSON, sheet trên mobile web. Chưa kết luận về demo đã đăng. |
| P2 | 3 | Viền xanh Midnight, tai Cream và đuôi Calico chạm icon xoay. |
| P2 | 4–5 | Đồng bộ nút Map, sao, NEXT. Rà chữ nhỏ, Settings gần đèn, kệ Shop và nhãn Skins theo [ảnh gốc](UI_VISUAL_AUDIT.md). |
