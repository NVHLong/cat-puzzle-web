# Level và gameplay

- [levels.json](../data/levels.json) chứa 10 màn, 5 biome, bàn 3×2 đến 5×5. [LevelData](../scripts/LevelData.gd) quản lý 5 shape và phép xoay.
- [GameManager](../scripts/GameManager.gd) kiểm tra biên, ô chiếm và vật cản. Thắng khi mọi mèo đã đặt và thỏa điều kiện. Nhu cầu sàn dùng phủ ô, vật cản và buddy dùng kề cạnh, shy tránh loud. Mèo khóa được coi là thỏa mãn. Catnip có thể bỏ qua nhu cầu.
- LV8 và LV10 giới hạn 120 và 180 giây. Cả 10 màn không giới hạn lượt. Phase 0 đã đối chiếu 10 lời giải lưu sẵn. Phase 1 không chạy lại trình sinh level.
- [LV1](visual/screens/04-gameplay.png) có chỉ dẫn xoay, [Victory](visual/screens/10-victory.png) được kích hoạt qua auto_solve. [LV8](visual/screens/11-gameplay-lv8.png) có 7 mèo chờ trên 2 hàng, một mèo khóa. Chưa đánh giá độ khó bằng người chơi.
- [Bản đồ](visual/screens/03-world-map.png) vẽ 12 nút dù chỉ có 10 level. Cả 10 màn tự chọn Sunny Cream theo ngưỡng 11/21/31 của BackgroundController. Giữ nguyên dữ liệu, luật và solver cho đến khi duyệt Phase 4.
