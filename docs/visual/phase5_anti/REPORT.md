# Phase 5 (Antigravity) — Midnight Despill & Web Export Fix

## 1. Khử viền xanh (`green fringe`) cho Midnight (`white_1x3`)
- **Script:** `tools/despill_midnight.py`
- **Backup gốc:** `raw_assets/backup_white_1x3/{idle,to_sleep,to_react}_sheet.webp` (giữ nguyên bản gốc chưa chỉnh sửa).
- **Quy trình áp dụng** (theo `docs/CHARACTER_VISUAL_STANDARD.md`):
  - Xử lý trên RGB chưa nhân alpha ở dải biên ngoài lõi co 2 px từ mặt nạ `A >= 128`, bảo vệ tuyệt đối vùng lõi, mắt cyan và 100% kênh Alpha (`alpha_diff_px = 0`).
  - Kéo sắc xanh dư dọc pháp tuyến về màu viền đặc gần nhất, xuất WebP lossless cho 3 sheet `assets/cats/1x3/white_1x3/{idle,to_sleep,to_react}_sheet.webp` để tránh YUV 4:2:0 tái tạo viền xanh.
- **Kết quả đo lại sau đóng WebP (33 frames):**
  - Trung vị pixel nghi viền xanh (`(G - max(R,B)) * A/255 >= 12`): **`66.0 -> 0.0` px (giảm `100.0%`**, vượt mục tiêu `>= 90%`).
  - Đỉnh cao nhất (`to_sleep` F02): **`194 -> 0` px**.
  - Tổng trên cả 33 frames: **`2,954 -> 0` px (giảm `100.0%`)**.
  - Ảnh kiểm duyệt `1×` & `6×` trên `#FFF8EA` và `#241E33`: [`midnight_despill_qa.png`](midnight_despill_qa.png)
  - Bảng số đo chi tiết 33 frame: [`midnight_despill_metrics.csv`](midnight_despill_metrics.csv)

## 2. Sửa lỗi `build/web/index.pck` rỗng (`5,940 byte`)
- **Nguyên nhân:** `export_presets.cfg` trước đây để trống `include_filter` và `exclude_filter`, đồng thời bản export cũ chạy khi `.godot/` cache chưa import đầy đủ nên `index.pck` rỗng (`5,940 byte`).
- **Đã sửa trong `export_presets.cfg`:**
  - `include_filter="*.json"` (đảm bảo toàn bộ `data/*.json` và `*_meta.json` luôn đóng gói vào PCK).
  - `exclude_filter="raw_assets/*,docs/*,tools/*,build/*"` (loại tài nguyên nguồn/tài liệu/script tool khỏi gói Web).
- **Kết quả kiểm thử `--export-release "Web" build/web/index.html`:**
  - `build/web/index.pck`: **`5,940` bytes -> `23,709,936` bytes (`22.61 MB`)**, đóng gói đầy đủ scenes, scripts (`.gdc`), shaders, `data/*.json`, `assets/cats/`, `assets/ui/`, và `assets/audio/` (4 BGM + 10 SFX mới).
  - Kiểm chứng `godot --headless --quit-after 90`: **`0 ERROR / 0 WARNING`**.

## 3. Khử viền xanh (`green fringe`) cho Calico (`calico_1x2`) & Orange (`orange_l3`) + Cập nhật `sheet_plus/*`
- **`export_presets.cfg`:** cập nhật `exclude_filter="raw_assets/*,docs/*,tools/*,build/*,sheet_plus/*"` để không đóng gói nhầm UI sheet nguồn.
- **Script:** `tools/despill_cats.py`
- **Backup gốc:** `raw_assets/backup_calico_orange/{calico_1x2,orange_l3}/` (không commit lên Git).
- **Kết quả đo lại sau đóng WebP lossless (`alpha_diff_px = 0` trên cả 6 sheet):**
  - **`calico_1x2` (33 frames):** trung vị **`11.0 -> 0.0` px (-100.0%)**, đỉnh **`33 -> 0` px** (`to_sleep F05`), tổng **`420 -> 0` px (-100.0%)**.
  - **`orange_l3` (33 frames):** trung vị **`4.0 -> 0.0` px (-100.0%)**, đỉnh **`14 -> 0` px** (`to_sleep F02`), tổng **`135 -> 0` px (-100.0%)**.
  - Ảnh QA `1×` & `6×` trên `#FFF8EA` và `#241E33`: [`calico_orange_despill_qa.png`](calico_orange_despill_qa.png)
  - Bảng số đo chi tiết 66 frame: [`calico_orange_despill_metrics.csv`](calico_orange_despill_metrics.csv)
