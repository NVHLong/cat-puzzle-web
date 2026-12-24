# Chuẩn nhân vật · Phase 2

[Đối chiếu ba màn](visual/identity.png) · [Kiểm định gốc](CHARACTER_ASSET_AUDIT.md) · [Neo phụ kiện](FRAME_ANCHOR_SCHEMA.md)

Dùng `display_name` dưới đây trên Home, Gameplay, Gacha, Collection và popup. Giữ ID khi đọc level, lưu game và tra asset. Thay ngoại hình không đổi ô chiếm, pivot logic, va chạm hay hướng xoay hợp lệ.

| ID gốc | display_name | Shape | Dấu hiệu phải đọc được ở kích thước khay |
|---|---|---|---|
| [cream_1x1](visual/frames/cream_1x1.png) | Cream | 1×1 | Kem bơ, mí rũ nâu, má tròn, hai chân sát nhau, đuôi cuộn. |
| [calico_1x2](visual/frames/calico_1x2.png) | Calico | 1×2 | Mặt chia ba màu, mắt tròn viền kem, đuôi khoang. |
| [white_1x3](visual/frames/white_1x3.png) | Midnight | 1×3 | Lông chàm, mắt vòng cyan, mõm nhỏ, tai tam giác. |
| [black_2x2](visual/frames/black_2x2.png) | Silver | 2×2 | Xám bạc, sọc đậm, bụng sáng, mắt cười, đệm chân hồng. |
| [orange_l3](visual/frames/orange_l3.png) | Orange | L-3 | Cam san hô, sọc mật ong, mắt mở lớn, nét mặt dễ giật mình. |

## Khóa mỹ thuật cho Calico và Orange

Đích 2.5D theo tinh thần *Clash of Critters* dùng khối tròn, nét sạch, shading mềm trên hình 2D. Lấy Gameplay `idle` F00 làm mẫu nhận diện. Các con số dưới đây là **đích sản xuất bản mới**, không phải yêu cầu sửa sheet cũ.

- Đo trên tư thế trung tính. H là bề ngang hai má, bỏ tai và râu. B là bề ngang thân gồm đầu theo trục ngang của dáng Gameplay gốc, bỏ đuôi, chân vươn và phụ kiện. Khi đổi sang ngồi/đứng, so H với bề ngang lồng ngực cùng góc nhìn thay vì ép dáng về hình ô.
- Chuẩn hóa H = 120 px khi duyệt. Viền ngoài `#5C403B` 4 px, nét trong 2 px, đầu nét tròn. Tỉ lệ thuận với H, giữ tối thiểu 1 px khi thu nhỏ. Ánh sáng trên trái, một bậc bóng dưới cằm và chân, điểm sáng nhỏ, không phủ tint phòng lên màu nhận diện.

| Thuộc tính | Calico | Orange |
|---|---|---|
| H/B khi nằm theo mẫu Gameplay | 0,55 ± 0,03 | 0,44 ± 0,03 |
| H / ngang ngực khi ngồi hoặc đứng | 1,15 ± 0,08 | 1,10 ± 0,08 |
| Mắt mở, đo ở mặt chính diện | Tròn màu mận, đường kính 0,23 H, hai tâm cách 0,44 H, vành kem | Tròn mở lớn, đường kính 0,25 H, hai tâm cách 0,42 H, vành kem, miệng chữ O khi hoảng |
| Mảng mặt | **Bên phải của mèo** (trái ảnh chính diện) xám từ tai xuống quanh mắt. Bên kia cam. Dải kem giữa trán nối mõm. | Ba vạch vàng ngắn từ đỉnh trán, vệt vàng ở má, mõm nhỏ. Không thêm mặt nạ kem lớn. |
| Thân và đuôi | Lưng có mảng cam gần vai, đốm xám giữa lưng và ở hông. Đuôi khoang cam/xám, chóp xám. | Sọc vàng cong theo sườn và đùi, khoang vàng đuôi. Không đổi thành sọc nâu khi sang Home. |
| Màu phẳng sRGB | Kem `#FBF4E6`, cam `#EF9C50`, xám `#595463`, bóng `#D7B4AA` | Nền `#FA7963`, sọc `#F8C363`, bóng `#DB574C`, lòng miệng `#872D43` |

Mắt chung `#422C38`, vành `#FFF6E6`, mũi `#E9898F`. Chớp, ngủ và phản ứng được đổi độ mở, giữ vị trí gốc theo đầu. Theo dõi mảng lông trên cùng bên cơ thể khi đổi góc. Nếu lật sprite lúc chơi, lật đồng bộ toàn bộ lớp và hoàn tác phép lật khi đối chiếu. Duyệt vòng lặp lẫn chuyển clip ở cỡ thật. Gacha hiện chỉ có Cream và Calico, ba nhân vật còn lại chờ mẫu.

## Despill · ưu tiên Midnight

1. Xử lý trên bản dẫn xuất từ nguồn, giữ nguyên 15 WebP gốc. Xem [mẫu 6×](visual/fringe.png) và [mốc ban đầu](visual/fringe.csv). Midnight có trung vị 154 pixel nghi xanh/frame, đỉnh 194 ở `to_sleep` F02.
2. Tách alpha trước khi hiệu chỉnh RGB. Với alpha 8 bit, lấy dải biên ngoài phần lõi co 2 px từ mặt nạ A ≥ 128. Chỉ xét pixel có A > 0 và `(G − max(R,B)) × A/255 ≥ 12`. Loại mắt cyan, phản sáng và phụ kiện khỏi vùng sửa.
3. Trên RGB chưa nhân alpha, kéo sắc xanh dư về màu viền đặc gần nhất dọc pháp tuyến. Giữ độ sáng, alpha và chi tiết râu. Dùng cùng ngưỡng cho cả clip, không co silhouette. Kiểm tra lại sau đóng atlas và sau import Godot.
4. Duyệt cả 33 frame trên `#FFF8EA` và `#241E33` ở 1× và 6×. Đích Midnight giảm ≥ 90% trung vị so với mốc gốc, không còn đường xanh liên tục ở 1×, không nhấp nháy, alpha và mắt giữ nguyên. Số đo chỉ hỗ trợ kiểm tra bằng mắt.
