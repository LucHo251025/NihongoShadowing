![alt text](image.png)# Hướng dẫn chạy NihongoShadowing trên máy cá nhân

Hướng dẫn này mô tả thiết lập local. Flutter Web/API chưa được xác nhận trên mọi máy; ghi kết quả thực tế vào tab `Checklist kiểm thử` trong workbook. Không dùng dữ liệu thật của người dùng khi thử local.

## 1. Yêu cầu

- Git, Flutter SDK và Android Studio nếu chạy Android Emulator.
- Python 3 và pip để chạy FastAPI.
- Truy cập Firebase project đã cấu hình trong `flutter_application_1/lib/firebase_options.dart`.
- Gemini API key chỉ cần cho tính năng AI gọi Gemini. Backend, lộ trình N5, chấm đáp án và ôn tập chạy được khi key trống. Azure/Google keys chỉ cần cho các dịch vụ tương ứng.

## 2. Đưa app lên mạng cho buổi thuyết trình

Giao diện web nằm trên Firebase Hosting, còn máy chủ và MySQL vẫn chạy trên máy đang trình bày.

Chuẩn bị một lần: cài `cloudflared` (`winget install Cloudflare.cloudflared`) và Firebase CLI, chạy `firebase.cmd login` bằng tài khoản có quyền Editor vào dự án `nihongotokyo-e9af2`.

Mỗi lần trình bày, bật MySQL rồi chạy tại thư mục gốc:

```powershell
api\.venv\Scripts\python.exe -m api.scripts.run_demo
```

- Sau khoảng 2 phút, lệnh in ra link `https://nihongotokyo-e9af2.web.app`. Giữ cửa sổ mở; tắt máy hoặc mất mạng thì app không tải được dữ liệu.
- Bấm Ctrl+C để đóng đường nối. Chạy lại lệnh sẽ tạo địa chỉ máy chủ mới và đưa web lên lại.
- Mỗi lúc chỉ một người trong nhóm chạy lệnh này, vì web chỉ trỏ tới một máy.
- Thêm `--no-publish` để thử mà không đưa web lên Firebase.
