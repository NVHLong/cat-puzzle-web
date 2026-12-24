# Neo phụ kiện theo frame · v1

**Đặc tả cho Phase 3.** Đường dẫn dự kiến `data/frame_anchors.json`. Phase 2 chỉ định nghĩa hợp đồng. Giữ nguyên [preset](../data/skin_presets.json) và các neo hiệu ứng trong `cat_fx_anchors.json`.

## Khóa và đơn vị

Tra theo `characters[id].views[view].clips[clip].frames[index]`. View là `gameplay`, `home` hoặc `gacha`. Mỗi view dùng metadata của chính nó. Nếu skin thay hình học, dùng bộ neo riêng theo ID artwork, không lấy theo shape. Chỉ dùng chung khi khung hình và mốc giải phẫu trùng nhau.

Ví dụ JSON **trích một frame minh họa**. Các số chưa được căn tay, bản đủ của [to_sleep](../assets/cats/1x2/calico_1x2/to_sleep_meta.json) phải có 11 phần tử.

```json
{
  "version": 1,
  "characters": {
    "calico_1x2": {
      "views": {
        "gameplay": {
          "bindings": {
            "pastel_cafe/0/black_moon_headband": {"anchor":"head","offset":[0,-5],"rotation":0,"scale":[1,1],"z_index":3,"occlusion":"ears"},
            "cozy_pajama/0/calico_sleep_mask": {"anchor":"head","offset":[0,-3],"rotation":0,"scale":[1,1],"z_index":4,"occlusion":"none"}
          },
          "clips": {
            "to_sleep": {
              "frame_size":[320,168],
              "frame_count":11,
              "frames":[
                {
                  "index":0,
                  "head":{"xy":[72,26],"rotation":-2,"scale":[1,1]},
                  "neck":{"xy":[75,101],"rotation":0,"scale":[1,1]},
                  "body":{"xy":[125.5,80],"rotation":0,"scale":[1,1]},
                  "masks":{"ears":"res://art_qa/calico/to_sleep/ears_00.png"},
                  "overrides":{"cozy_pajama/0/calico_sleep_mask":{"offset":[0,-4]}}
                }
              ]
            }
          }
        }
      }
    }
  }
}
```

- `index` bắt đầu từ 0, liên tục đến `frame_count − 1`. Khớp kích thước, số frame và thứ tự metadata. Tọa độ pixel trong frame đã cắt, gốc trái trên, X phải, Y xuống. Loại padding và gốc atlas. Gameplay dùng `idle` 12, `to_sleep` 11, `to_react` 10. Home và Gacha có vòng `idle` 12 nếu có sheet.
- `head` giữa hai chân tai, `neck` giữa cổ dưới cằm, `body` giữa lồng ngực. `xy` là cặp số hữu hạn trong frame. `rotation` tính bằng độ, dương theo chiều kim đồng hồ so với trục ngang frame. `scale` là hai hệ số dương so với kích thước mốc ở idle F00 cùng view.
- Khóa binding = `preset/slot/id`, slot đếm từ 0 để phân biệt phụ kiện trùng tên. `overrides` chỉ thay trường được nêu cho đúng frame, không kế thừa frame trước. `offset` tính bằng px trong hệ trục neo. `rotation` và `scale` của binding là hiệu chỉnh tương đối. Lấy texture, pivot, kích thước cơ sở và bóng từ preset. Với slot đã bám neo, bỏ qua transform vị trí/góc theo trạng thái cũ, tránh cộng hai lần.
- `z_index` nguyên tương đối với thân 0. Lớp sau −2, vòng cổ +2, mũ +3, mặt nạ +4. Bóng ngay dưới món tương ứng. `occlusion` là `none` hoặc khóa trong `masks` của frame. Mặt nạ cùng kích thước frame, alpha 1 che hoàn toàn phụ kiện và bóng, 0 giữ nguyên. Với đồ vòng qua tai, tách phần trước/sau hoặc dùng matte tai. Đường dẫn mẫu chỉ minh họa. Không suy diễn phần cơ thể bị che.

## Đồng bộ bắt buộc

1. CatPiece quyết định một cặp **clip đang hiển thị + frame thực**. IDLE dùng idle, SLEEP và WAKE dùng cùng to_sleep thuận/ngược, hai REACT dùng to_react kể cả giữ đỉnh và đảo chiều, CATNIP dùng frame giữ trong metadata. Không tính lại từ thời gian hoặc chạy đồng hồ riêng cho món bám thân.
2. Trong cùng lượt vẽ, cập nhật atlas, neo, lớp che và bóng. Điểm đặt pivot = `xy + R(rotation_neo) × (scale_neo ⊙ offset)`. Cộng góc neo với góc món và nhân scale theo từng trục (⊙). Trừ `body_center_in_frame` rồi áp cùng phép lật, tỉ lệ fit, xoay và tâm khối như thân. Home/Gacha dùng pivot chân của sheet. Áp biến đổi chung một lần. Giữ phụ kiện cùng VisualRoot để cùng nhận Tween nhún, kéo, thả và nhảy.
3. Tween biểu cảm chỉ điều khiển nhóm chung. Khi clip đổi, đọc neo mới ngay lúc đổi hình, không đợi callback squash 0,09 s. Hủy callback cũ khi đổi trạng thái giữa chừng. Nếu clip và frame giữ nguyên, kết quả cục bộ phải giống nhau dù mode đổi. Không nội suy độc lập giữa hai frame vẽ rời.
4. Băng đô bám chân tai từng frame. Mặt nạ ở trán khi mắt mở, hạ theo các offset đã căn ở các frame mắt khép, thức dậy đi ngược chính quỹ đạo đó. Thiếu frame, mask hoặc binding sai thì báo lỗi QA và từ chối duyệt clip. Đồ cũ chưa khai báo binding vẫn dùng đường hiển thị cũ.

## Cửa duyệt Calico

[Video gốc](visual/accessories.mp4) · [Tọa độ](visual/motion.csv) · [Lượt có Tween](visual/expression.png). Kiểm tra ngang và dọc ở ô 128 px, tua từng frame và phát 30/60 fps.

- 037–041, khoảng 1,27–1,37 s, băng đô không cắt mắt, không xuyên tai. Sai lệch pivot so với mốc đã duyệt ≤ 2 px ở kích thước tham chiếu.
- 074 → 075 và đối chứng 055 → 056 cùng to_sleep F10. Độ nhảy Y cũ 25,35 px phải về 0 trong hệ cục bộ, dung sai làm tròn ≤ 0,5 px. Kiểm tra cả khi hủy Tween và lặp REACT_HOLD.
