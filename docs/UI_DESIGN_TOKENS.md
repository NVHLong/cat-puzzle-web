# UI mobile dọc · 720 × 1280

Đơn vị là px logic ở viewport gốc. [Ảnh kiểm định](visual/screens.jpg) · [Theme hiện tại](../assets/ui/cozy_25d_theme.tres). Các giá trị sau là chuẩn đích cho mọi màn, popup và trạng thái nút.

## Màu và bề mặt

| Token | Giá trị | Công dụng |
|---|---|---|
| ink / ink.strong | `#5C403B` / `#352327` | Viền, chữ chính / số nhỏ và chữ trên nền màu |
| surface / wood | `#FFF9EF` / `#E9BA8C` | Thẻ, popup / kệ, biển, dock |
| primary / secondary | `#6EC48F` / `#F2E4D2` | PLAY, NEXT, RESUME / thao tác phụ |
| currency / reward | `#F7B955` / `#D6BDF5` | Cá, sao, giá / vật phẩm, nhãn hiếm |
| danger / disabled | `#FFC0B6` / `#E4DCD5` | Cảnh báo / khóa, kèm icon và chữ |
| shine / shade / scrim | `#FFFDF8` / `#4E3961` / `#2C203B` | Gờ sáng / bóng / nền modal 58% |

Dùng ink.strong trên primary và badge. Đặt chữ trên mảng phẳng, tương phản mục tiêu ≥ 4,5:1. Không truyền thông tin chỉ bằng màu. Giữ một đường sáng trên cùng, không thêm bloom quanh chữ.

| Thành phần | Viền ngoài / đáy | Bo góc | Bóng shade · lệch (x,y), cỡ, alpha |
|---|---|---|---|
| Pill tài nguyên | 2 / 4 | ½ chiều cao | (0,3), 4, 20% |
| Nút thường | 3 / 6 | 20 | (0,4), 6, 22% |
| Tile taskbar / CTA lớn | 3 / 7 | 24 | (0,5), 8, 24% |
| Thẻ / popup | 3 / 8 | 28 / 36 | (0,8), 16, 26% |

Ảnh có viền vẽ sẵn chỉ nhận bóng nếu cần. Khi nhấn, hạ lớp hình 3 px trong 80 ms, giảm đáy còn 3 px, trả về trong 120 ms. Vùng chạm đứng yên. Popup mở 200 ms từ 94% đến 100%, đóng 140 ms. Tắt hiệu ứng thì chuyển ngay.

## Chữ và tương tác

- Ưu tiên Nunito có đủ dấu tiếng Việt, dùng cùng tệp font đã duyệt trên desktop và Web. Semibold cho nội dung, Bold cho nhãn, ExtraBold cho tiêu đề. SystemFont hiện tại chỉ là dự phòng.
- Cỡ tối thiểu ở 720 × 1280 là 24 cho số đếm và nhãn ngắn, 28 cho hướng dẫn và nội dung, 32 cho nút chính và timer, 40 cho tiêu đề popup, 44 cho tiêu đề màn và 52 cho biển Home. Giãn dòng 1,2×. Không thu chữ dưới ngưỡng để nhét bản dịch.
- Lưới 8 px, lề an toàn 24 px cộng inset thiết bị. Khoảng cách tối thiểu 12 px giữa các đích chạm, 24 px giữa nhóm. Vùng chạm tối thiểu 88 × 88, kể cả đóng, Pause, Settings và đầu kéo slider. Icon 48–64 px, số đếm tách khỏi hình chính. Kiểm tra thêm ở 360 × 640 và màn dài.
- Một hành động chính trong mỗi ngữ cảnh. Home ưu tiên PLAY ở giữa 5 nút, sau đó tài nguyên và Settings. Gameplay ưu tiên bàn → nhu cầu mèo → timer và booster → khay. Ẩn taskbar khi chơi. Dùng duy nhất một CatStatusBubble cho mỗi mèo.
- Map làm nổi level tiếp theo. Gacha cho thấy giá và số dư trước khi quay. Shop và Collection phân biệt đang dùng, đã sở hữu và khóa. Popup làm tối nền, chặn thao tác bên dưới, giữ một nút chính. Không che mặt mèo bằng tiêu đề.

## Tách scene theo từng màn · Phase 5

1. **Hub.tscn trước.** Giữ API tín hiệu play_pressed, settings_pressed, tab_selected. ScreenRouter nạp PackedScene. Chuyển lần lượt Room, HomePage, Light, TopBar và BottomNav vào scene. HubOverlay chỉ cập nhật dữ liệu và chuyển tab. Tránh tạo hai bản của cùng control.
2. Tiếp theo GameplayHUD → Gacha → Shop / Cats / Rank / Map → popup. Splash dùng lớp nền kín, CenterContainer toàn màn, ẩn bàn bên dưới. Dùng chung Theme và component, bố cục riêng từng màn.
3. Lưu anchor, offset, pivot, minimum size trong .tscn. Dùng Control độc lập cho phần cần kéo tay, Container cho danh sách tự xếp. Không ghi đè position/size trong _ready(), call_deferred, resize hoặc _process. Chuyển động trên node con tương đối. Chỉ phần hình học bàn cờ được tính từ dữ liệu level.
4. Duyệt từng màn bằng cách kéo một control trong 2D View, lưu, mở lại, chạy, đổi tab và đổi kích thước. So ảnh VI/EN với [mốc Phase 1](UI_VISUAL_AUDIT.md). Đảm bảo vùng chạm, tín hiệu và luồng quay lại còn hoạt động.
