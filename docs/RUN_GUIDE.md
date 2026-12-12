![alt text](image.png)# Hướng dẫn chạy NihongoShadowing trên máy cá nhân

Hướng dẫn này mô tả thiết lập local. Flutter Web/API chưa được xác nhận trên mọi máy; ghi kết quả thực tế vào tab `Checklist kiểm thử` trong workbook. Không dùng dữ liệu thật của người dùng khi thử local.

## 1. Yêu cầu

- Git, Flutter SDK và Android Studio nếu chạy Android Emulator.
- Python 3 và pip để chạy FastAPI.
- Truy cập Firebase project đã cấu hình trong `flutter_application_1/lib/firebase_options.dart`.
- Gemini API key chỉ cần cho tính năng AI gọi Gemini. Backend, lộ trình N5, chấm đáp án và ôn tập chạy được khi key trống. Azure/Google keys chỉ cần cho các dịch vụ tương ứng.
