# Logo

Hoa anh đào năm cánh, nút phát ở nhụy: học tiếng Nhật bằng cách nghe rồi nói theo.

| File | Dùng cho |
| --- | --- |
| `sakura-play.svg` | Logo trên nền sáng hoặc tối, nền trong suốt |
| `sakura-play-icon.svg` | Icon app: nền đỏ bo góc |

Màu: đỏ `#C8102E`, hồng cánh `#F4AFC3` (logo) / `#FFE3EC` (icon), trắng.

## Tạo lại icon cho các nền tảng

`make_icons.py` vẽ lại icon và ghi đè các file icon của web, Android, iOS, macOS và Windows. Cần Pillow:

```powershell
python -m pip install Pillow
python docs/brand/make_icons.py flutter_application_1
```

iOS và icon maskable của web dùng nền đỏ phủ kín (hệ điều hành tự bo góc); iOS không có kênh trong suốt.
