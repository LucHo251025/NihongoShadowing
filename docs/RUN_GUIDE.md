# Hướng dẫn chạy NihongoShadowing trên máy cá nhân

Hướng dẫn này mô tả thiết lập local. Flutter Web/API chưa được xác nhận trên mọi máy; ghi kết quả thực tế vào tab `Checklist kiểm thử` trong workbook. Không dùng dữ liệu thật của người dùng khi thử local.

## 1. Yêu cầu

- Git, Flutter SDK và Android Studio nếu chạy Android Emulator.
- Python 3 và pip để chạy FastAPI.
- Truy cập Firebase project đã cấu hình trong `flutter_application_1/lib/firebase_options.dart`.
- Gemini API key chỉ cần cho tính năng AI gọi Gemini. Backend, lộ trình N5, chấm đáp án và ôn tập chạy được khi key trống. Azure/Google keys chỉ cần cho các dịch vụ tương ứng.

## 2. Cấu hình API lần đầu

Mở PowerShell tại thư mục gốc repo. Chỉ sao chép file mẫu nếu chưa có `.env` để tránh ghi đè cấu hình cá nhân:

```powershell
if (-not (Test-Path api\.env)) { Copy-Item api\.env.example api\.env }
notepad api\.env
```

Điền các giá trị được cấp trong file `.env`. Không đặt key thật trong lệnh terminal, tài liệu, ảnh chụp hoặc GitHub. `.env` được Git bỏ qua; `api/.env.example` chỉ chứa tên biến và giá trị trống.

## 3. Cài và chạy backend

```powershell
Set-Location -LiteralPath "D:\duong-dan\NihongoShadowing"
py -3 -m venv .\api\.venv
.\api\.venv\Scripts\python.exe -m pip install -r .\api\requirements.txt
$env:DATABASE_BACKEND = "mysql"
.\api\.venv\Scripts\python.exe -m uvicorn api.main:app --reload --host 0.0.0.0 --port 8000
```

Nếu `py -3` không nhận diện được, thử `python -m venv .\api\.venv` sau khi cài Python và mở terminal mới. Nếu cả hai lệnh chưa có trong `PATH`, chạy lại Python installer, bật `py launcher` và `Add Python to environment variables`, rồi mở terminal mới.

Giữ terminal backend mở. Mở `http://127.0.0.1:8000/docs`; API chỉ sẵn sàng khi Uvicorn báo ứng dụng đã startup xong và trang docs tải được.

Lộ trình đã nhập nằm trong MySQL `nihongo_demo`, theo cấu hình `api/.env`.
Lệnh trên ghi đè biến `DATABASE_BACKEND=sqlite` có thể còn lưu ở terminal.
SQLite là database riêng, không tự có dữ liệu từ MySQL. Chỉ dùng khi chủ động
thử nghiệm với SQLite; không commit file database. Không cần nhập lại dataset
nếu MySQL đã có đủ bài.

## 4. Chạy Flutter Web

Mở terminal thứ hai tại root repo:

```powershell
Set-Location -LiteralPath "C:\duong-dan\NihongoShadowing-Standalone\flutter_application_1"
flutter pub get
flutter run -d chrome --web-hostname localhost --web-port 8081
```

Web hiện gọi API tại `http://127.0.0.1:8000`. API phải chạy trên cùng máy.

Mở `http://localhost:8081` để đăng nhập Google. Nếu gặp
`auth/unauthorized-domain`, kiểm tra **Firebase Console → Authentication →
Settings → Authorized domains** của dự án Firebase dùng khi phát triển.
Thêm `localhost` nếu còn thiếu. Nếu cần dùng địa chỉ IP thay cho tên máy,
dùng `127.0.0.1` làm mục riêng. Chỉ nhập tên máy, không kèm giao thức
hoặc cổng. Địa chỉ FastAPI ở cổng 8000 là cấu hình riêng.

### Chấm phát âm flashcard trên máy local
Để chấm phát âm flashcard bằng mô hình AI local khi chưa có Azure Speech,
chạy hai lệnh dưới đây ở root repo rồi khởi động lại backend:

```powershell
.\api\.venv\Scripts\python.exe -m pip install -r .\api\requirements-flashcard-speech.txt
.\api\.venv\Scripts\python.exe -m api.scripts.setup_flashcard_speech
```

Mô hình HuBERT tiếng Nhật được tải một lần vào `api/.flashcard-model`.
Bản thu được xử lý trên backend local. Phần trăm phản ánh độ khớp chuỗi âm
với cách đọc của thẻ và dùng làm điểm tham khảo khi luyện.

## 5. Android Emulator và thiết bị thật

- Emulator Android dùng `http://10.0.2.2:8000` theo `api_config.dart`; xác nhận backend còn chạy trên máy host.
- Xem thiết bị bằng `flutter devices`, sau đó chạy `flutter run -d <device-id>`.
- Thiết bị Android thật cần IP LAN của máy chạy backend và cấu hình cho phép thiết bị truy cập. Repo hiện còn IP máy cá nhân trong `api_config.dart`; chưa coi cấu hình này là dùng chung. Task 6.1/6.3 cần chuẩn hóa trước khi phát hành. Không commit IP riêng của thành viên.

## 6. Lỗi thường gặp

| Triệu chứng | Kiểm tra |
|---|---|
| `ERR_CONNECTION_REFUSED` hoặc `Failed to fetch` | Backend chưa chạy/startup thất bại, sai host/port, hoặc Flutter dùng URL không đúng môi trường. Xem terminal backend và thử `/docs`. |
| Gemini key trống | Vẫn chạy backend và học N5 được. Chỉ tính năng AI gọi Gemini chưa có phản hồi AI thật; không cần key giả. |
| Bản đồ hiện `0 / 0` bài | Kiểm tra backend có chạy với `DATABASE_BACKEND=mysql` và `MYSQL_DATABASE=nihongo_demo` trong `api/.env`. Dừng backend cũ rồi chạy lại lệnh trên; SQLite rỗng không có bài MySQL. |
| Firebase login lỗi | Kiểm tra Firebase project, provider đăng nhập, domain Web và config platform; Firebase Auth độc lập với FastAPI. |
| Python/pip không nhận diện | Cài Python 3, bật Python PATH/launcher, mở terminal mới; kiểm tra `py -3 --version` hoặc `python --version`. |

Ghi lại nền tảng, lệnh đã chạy, lỗi đầy đủ và kết quả trong `Checklist kiểm thử`. Không gửi key/token trong nội dung lỗi hoặc ảnh chụp.
