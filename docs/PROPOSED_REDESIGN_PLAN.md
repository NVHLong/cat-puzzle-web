# Đề xuất sau Phase 1 · Chờ duyệt

| Giai đoạn | Trọng tâm | Độ phức tạp |
|---|---|---|
| 2 | Khóa mẫu mặt, hướng mảng lông, màu sọc, mắt, tai và độ dày nét. Xác định tiêu chí chuyển động, quy tắc che khuất, chữ và kích thước UI dọc. | Vừa |
| 3 | Calico duy nhất. Một skin toàn thân, một món đội đầu, một món đơn giản. So 57 frame, hai hướng và mốc ngủ/thức. Ưu tiên neo theo frame và skin toàn thân. Chỉ rig khi có lợi ích rõ. | Rất cao |
| 4 | Duyệt đường cong độ khó, xác minh nghiệm và playtest trước khi thay level. | Cao |
| 5 | Xử lý Splash, tách từng màn sang scene chỉnh tay, bắt đầu từ Hub. Rà Gacha, Collection và slider Settings. | Cao |
| 6 | Thống nhất 5 biome với 4 phòng. Dùng lại kệ và controller. | Vừa |
| 7 | Kiểm tra bản export mới, JSON, save, cảm ứng, tải asset và hiệu năng mobile. | Cao |

**Các phụ thuộc đã ghi nhận.** CatPiece.gd:198 ưu tiên skin của level, GameManager.gd:147 tự phân phối preset. Cần thống nhất quyền chọn trước khi nhân rộng. Giữ 5 ID, 15 sheet WebP, tọa độ preset, AccessoryPlacer và BackgroundController. Chuẩn hóa 4 BGM OGG cho SoundManager và xác minh gói Web local 5.940 byte ở đợt tích hợp được duyệt.

Phase 1 dừng ở kiểm định. Chưa sửa các mục trên.
