# Nhận diện và viền xanh

[Đối chiếu ba màn](visual/identity.png) dùng frame 00, chuẩn hóa kích thước để so sánh. Contact sheet dưới đây đọc trái sang phải, bắt đầu từ 00, bỏ ô đệm theo metadata. Gameplay có 5 mèo × 33 frame = 165 frame. Home có 60 và Gacha có 24. Tổng 249 frame từ 22 sheet.

| Contact sheet | Frame | Nhận diện qua các tư thế |
|---|---:|---|
| [Cream](visual/frames/cream_1x1.png) | 57 | Mắt rũ và màu kem nhất quán. Gacha thân mảnh, viền mỏng, thêm râu. |
| [Calico](visual/frames/calico_1x2.png) | 57 | Mảng sẫm ở bên trái ảnh Gameplay chuyển sang phải ở Home và Gacha. Gacha thêm ánh mắt và má hồng. Cần chốt hướng mảng lông theo giải phẫu. |
| [Midnight](visual/frames/white_1x3.png) | 45 | Giữ mắt xanh và lông chàm. Gameplay mắt dạng vòng, Home có phản sáng và râu. |
| [Silver](visual/frames/black_2x2.png) | 45 | Duy trì sọc, bụng sáng, chân hồng và mắt cười. Home có nét mảnh hơn. |
| [Orange](visual/frames/orange_l3.png) | 45 | Khác biệt lớn nhất. Sọc vàng, mắt hoảng và viền đỏ ở Gameplay đổi thành sọc nâu, mắt nâu và mõm kem ở Home. |

Gacha chỉ có hai sheet động cạnh máy. Chưa có căn cứ so sánh chuyển động Gacha của Midnight, Silver và Orange. ID cũ được giữ nguyên.

## Viền xanh · 165 frame Gameplay

[Ảnh nền sáng và tối, phóng 6×](visual/fringe.png) · [Số đo từng frame](visual/fringe.csv). Đối chiếu WebP gốc trên nền #FFF8EA và #241E33. Đếm pixel gần biên alpha có (G − max(R,B)) × alpha/255 ≥ 12, biên xác định bằng co mặt nạ alpha ≥ 128 với cửa sổ 5×5. Đây là chỉ báo để chọn vùng soi, có thể tính cả màu lông tự nhiên. Không dùng để kết luận số pixel lỗi sau shader.

| Mèo | Frame có tín hiệu / 33 | Pixel trung vị / tối đa | Quan sát |
|---|---:|---:|---|
| Midnight | 33 | 154 / 194 | Rõ nhất, đoạn viền xanh dài ở cạnh dưới thân, dễ nhận ra khi phóng to trên cả hai nền. |
| Calico | 32 | 11 / 33 | Đoạn ngắn dưới bụng, gần đuôi. |
| Orange | 24 | 4 / 14 | Mảnh ở cạnh hông, dễ thấy hơn trên nền sáng. |
| Cream | 18 | 1 / 9 | Lác đác trên lưng, khó thấy ở kích thước chơi. |
| Silver | 18 | 1 / 6 | Rất nhẹ, khó tách khỏi tông lông xanh xám. |
