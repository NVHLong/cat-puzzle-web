# Chuyển động và phụ kiện

[Video Godot 7,70 s](visual/accessories.mp4) · [14 mốc Calico](visual/calico.png) · [Tọa độ](visual/motion.csv) · [Đối chứng có Tween](visual/expression.png)

**Cách đọc.** 231 frame ở 30 fps, chỉ số bắt đầu từ 0. Phần trên là Calico gốc và ba preset pastel_cafe, cozy_pajama, starry_pajama. Phần dưới dùng cozy_pajama cho cả 5 shape, Calico xoay dọc. Tên trạng thái và F trên video theo Calico đối chứng. Chữ và thanh tiến độ được thêm sau khi ghi.

- Dùng CatPiece hiện có để phát lần lượt IDLE, SLEEP, WAKE, REACT_TRANSIENT, REACT_HOLD, CATNIP và IDLE. Đây là cảnh kiểm định riêng, không phải một lượt chơi. Khung tham chiếu Calico ngang có ô 128 px.
- Mèo sử dụng AtlasTexture và 3 clip idle, to_sleep, to_react. WAKE phát ngược. Phụ kiện có transform theo trạng thái, chưa bám từng frame. Trong CSV, cap là băng đô, mask là mặt nạ. Tọa độ tính trong VisualRoot, không phải pixel màn hình sau Tween.

| Mốc video | Quan sát |
|---|---|
| 037 → 038 · 1,27 s | Calico nâng đầu. Băng đô cắt qua mép mắt và đồ trang trí đè vùng tai. Mặt nạ hạ ngay khi mắt còn mở. Nơ nằm sát chân trước. |
| 038 → 041 | Đầu hạ, băng đô trở lại trán dù điểm neo cục bộ giữ nguyên. |
| 074 → 075 · 2,50 s | Cùng to_sleep F10, tâm mặt nạ đổi từ (83,49 · 58,44) sang (80,39 · 33,09). Bật lên 25,35 px theo trục Y. |
| 102–106 và 138–143 | Tai Cream cụp, tai trái ảnh lộ bên ngoài mũ. Cần so lại vùng cắt tai. Chưa thấy lỗi xuyên tai liên tục ở Silver, Orange và Midnight trong mẫu. |

**Đối chứng** chạy lại bằng set_expression_state với Tween thật. Ảnh 015 và 017 tái hiện băng đô lệch. 055 và 056 tái hiện mặt nạ nhảy khi cùng F10. Có chồng hình vùng tai, chưa đủ bằng chứng để kết luận xuyên tai trên mọi preset. Chưa kiểm tra mọi góc, thao tác kéo hoặc toàn bộ 21 phụ kiện.
