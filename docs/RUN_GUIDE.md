![alt text](image.png)# Hướng dẫn chạy NihongoShadowing trên máy cá nhân

Hướng dẫn này mô tả thiết lập local. Flutter Web/API chưa được xác nhận trên mọi máy; ghi kết quả thực tế vào tab `Checklist kiểm thử` trong workbook. Không dùng dữ liệu thật của người dùng khi thử local.

## 1. Yêu cầu

- Git, Flutter SDK và Android Studio nếu chạy Android Emulator.
- Python 3 và pip để chạy FastAPI.
- Truy cập Firebase project đã cấu hình trong `flutter_application_1/lib/firebase_options.dart`.
- Gemini API key được chủ project cấp để dùng Roleplay. Azure/Google keys dùng cho các tính năng giọng nói tương ứng.

## 2. Cấu hình API lần đầu

Mở PowerShell tại thư mục gốc repo. Chỉ sao chép file mẫu nếu chưa có `.env` để tránh ghi đè cấu hình cá nhân:

```powershell
if (-not (Test-Path api\.env)) { Copy-Item api\.env.example api\.env }
notepad api\.env
```

Điền các giá trị được cấp trong file `.env`. Không đặt key thật trong lệnh terminal, tài liệu, ảnh chụp hoặc GitHub. `.env` được Git bỏ qua; `api/.env.example` chỉ chứa tên biến và giá trị trống.

## 3. Cài và chạy backend

```powershell
Set-Location -LiteralPath .\api
py -3 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe -m uvicorn main:app --reload --host 0.0.0.0 --port 8000
```

Nếu `py -3` không nhận diện được, thử `python -m venv .venv` sau khi cài Python và mở terminal mới. Nếu cả hai lệnh chưa có trong `PATH`, chạy lại Python installer, bật `py launcher` và `Add Python to environment variables`, rồi mở terminal mới.

Giữ terminal backend mở. Mở `http://127.0.0.1:8000/docs`; API chỉ sẵn sàng khi Uvicorn báo ứng dụng đã startup xong và trang docs tải được.

Trong cấu hình local, `DATABASE_BACKEND=sqlite` dùng database `api/nihongo_learning1.db`. Dữ liệu SQLite là dữ liệu local; không commit file database.

Roleplay yêu cầu đăng nhập Firebase khi tạo phiên, gửi tin và xem lịch sử. Nếu dùng Firebase project riêng, đặt danh sách project được phép trong `FIREBASE_PROJECT_IDS` ở `api/.env`. Backend tự tạo bảng quyền sở hữu khi khởi động. Các phiên cũ dùng chung ID số được giữ trong cơ sở dữ liệu và không xuất hiện trong lịch sử của tài khoản.

## 4. Chạy Flutter Web

Mở terminal thứ hai tại root repo:

```powershell
Set-Location -LiteralPath "C:\duong-dan\NihongoShadowing-Standalone\flutter_application_1"
flutter pub get
flutter run -d chrome
```

Web hiện gọi API tại `http://127.0.0.1:8000`. API phải chạy trên cùng máy.

## 5. Android Emulator và thiết bị thật

- Emulator Android dùng `http://10.0.2.2:8000` theo `api_config.dart`; xác nhận backend còn chạy trên máy host.
- Xem thiết bị bằng `flutter devices`, sau đó chạy `flutter run -d <device-id>`.
- Thiết bị Android thật cần IP LAN của máy chạy backend và cấu hình cho phép thiết bị truy cập. Repo hiện còn IP máy cá nhân trong `api_config.dart`; chưa coi cấu hình này là dùng chung. Task 6.1/6.3 cần chuẩn hóa trước khi phát hành. Không commit IP riêng của thành viên.

## 6. Lỗi thường gặp

| Triệu chứng | Kiểm tra |
|---|---|
| `ERR_CONNECTION_REFUSED` hoặc `Failed to fetch` | Backend chưa chạy/startup thất bại, sai host/port, hoặc Flutter dùng URL không đúng môi trường. Xem terminal backend và thử `/docs`. |
| `No API key was provided` khi startup | Chưa có `GEMINI_API_KEY` hợp lệ trong `api/.env`; cần key từ chủ project. Không dùng placeholder. |
| Firebase login lỗi | Kiểm tra Firebase project, provider đăng nhập, domain Web và config platform; Firebase Auth độc lập với FastAPI. |
| Python/pip không nhận diện | Cài Python 3, bật Python PATH/launcher, mở terminal mới; kiểm tra `py -3 --version` hoặc `python --version`. |

Ghi lại nền tảng, lệnh đã chạy, lỗi đầy đủ và kết quả trong `Checklist kiểm thử`. Không gửi key/token trong nội dung lỗi hoặc ảnh chụp.
