# Cat Puzzle

[Chơi thử · Play the WebGL 2 demo](https://nvhlong.github.io/cat-puzzle-web/)

**Tiếng Việt** — Chạm để xoay, kéo mèo lên đệm và lấp đầy bảng. Cat Puzzle là game giải đố màn hình dọc cho điện thoại và máy tính. Tiến độ lưu trong trình duyệt. Khi trình duyệt chặn lưu trữ, tiến độ chỉ tồn tại trong phiên chơi.

**English** — Tap to rotate and drag cats onto the cushion to fill the board. This portrait puzzle game runs on mobile and desktop browsers. Progress is stored locally and lasts only for the session when storage is blocked.

## Nội dung · Features

- 20 màn trong 4 phòng · 20 levels across Sunny Cream, Cozy Lavender, Matcha Balcony and Starry Room.
- Rương mốc 3★ tại màn 5, 10, 15, 20 · Earn three stars on each milestone level to open its chest.
- Skin v2 · 5 mèo × 33 khung hình · 165 gameplay frames with per-frame accessory anchors. Xem thử · Preview `christmas_cozy` and `superhero_squad` in CATS.
- Gacha, Album, Daily Login, Rank · Tiếng Việt / English.

## Chạy và xuất Web · Run and export

Mở `project.godot` bằng Godot 4.7.2 rồi nhấn F5. Để xuất Web, cài export templates 4.7.2.stable và chọn preset Web.

Open `project.godot` in Godot 4.7.2 and press F5. For a release build, install the matching templates and run these commands from the repository root with Godot on PATH.

```sh
godot --headless --path . --import --quit
mkdir -p build/web
godot --headless --path . --export-release "Web" build/web/index.html
python -m http.server 8000 --bind 127.0.0.1 --directory build/web
```

Mở / Open [localhost:8000](http://localhost:8000/). The Web preset uses Compatibility, WebGL 2, a 720 × 1280 canvas and a single thread. Publish the contents of `build/web/` with an empty `.nojekyll` on GitHub Pages.

## Cấu trúc · Project layout

- `scenes/`, `scripts/` — giao diện và logic · UI and game logic
- `data/`, `assets/` — màn chơi, skin, đồ họa và âm thanh · levels, skins, artwork and sound
- `export/web_shell.html` — màn tải và canvas · loading screen and browser layout
- `tools/generate_and_verify_levels.py` — bộ sinh và kiểm tra nghiệm ngoại tuyến · offline generator and solver. Chạy công cụ sẽ ghi lại / Running it rewrites `data/levels.json`.

## Bản quyền · Rights

Dự án portfolio cá nhân. Bảo lưu mọi quyền đối với mã nguồn và tài sản do tác giả sở hữu. Tài nguyên bên thứ ba tuân theo giấy phép riêng.

Personal portfolio project. All rights reserved for original code and assets. Third-party resources retain their respective licenses.
