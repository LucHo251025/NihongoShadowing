# Dùng backend chung

Tài liệu này hướng dẫn triển khai FastAPI và MySQL cho nhóm trên Railway. Mỗi thành viên sẽ dùng cùng URL API và database. Thành viên không cần tự cấu hình Gemini/Azure key; các key đó chỉ được lưu trong biến bí mật của dịch vụ API do người quản trị triển khai quản lý.

## 1. Tạo dịch vụ

1. Tạo một project Railway và thêm dịch vụ MySQL.
2. Thêm dịch vụ API từ repository GitHub này, chọn thư mục gốc repository làm Root Directory.
3. Đặt lệnh cài đặt thành `pip install -r api/requirements.txt`.
4. Đặt lệnh chạy thành `python -m uvicorn api.main:app --host 0.0.0.0 --port $PORT`.
5. Đặt health check path là `/health` và tạo domain HTTPS cho dịch vụ API.

## 2. Cấu hình API service

Trong Variables của dịch vụ API, thêm các biến sau. Dùng chức năng reference của Railway để nối các giá trị MySQL từ dịch vụ database, không chép mật khẩu vào repository.

| Tên biến | Giá trị |
| --- | --- |
| `DATABASE_BACKEND` | `mysql` |
| `MYSQL_HOST` | Host nội bộ của dịch vụ MySQL |
| `MYSQL_PORT` | Port nội bộ của dịch vụ MySQL |
| `MYSQL_USER` | User MySQL |
| `MYSQL_PASSWORD` | Password MySQL |
| `MYSQL_DATABASE` | Tên database MySQL |
| `GEMINI_API_KEY` | Gemini key do chủ dịch vụ cấp |
| `FIREBASE_PROJECT_IDS` | Danh sách Firebase project ID được chấp nhận, ngăn cách bằng dấu phẩy |

Thêm các key Azure Speech hoặc Google TTS chỉ khi nhóm bật những tính năng đó. Không đặt key trong Flutter, file được commit hoặc nội dung chat.

## 3. Chuẩn bị dữ liệu

Khi API khởi động, SQLAlchemy tạo các bảng còn thiếu. Việc này không nạp nội dung bài học, từ vựng hoặc tình huống Roleplay. Trước khi mở cho nhóm, người quản trị database cần nạp dữ liệu dự án vào MySQL và kiểm tra các endpoint danh sách bài học, Shadowing và Roleplay trả về nội dung.

Không trỏ dịch vụ mới vào database cá nhân hoặc database production chưa sao lưu. Hãy dùng database riêng của nhóm và chỉ import dữ liệu dự án đã được phép chia sẻ.

## 4. Chạy ứng dụng Flutter với API chung

Lấy HTTPS URL của API service. Tại thư mục `flutter_application_1`, chạy:

```powershell
flutter pub get
flutter run -d chrome --dart-define=API_BASE_URL=https://YOUR-API-DOMAIN
```

Khi build bản phát hành, truyền cùng `--dart-define=API_BASE_URL=...` vào lệnh build. Mỗi thành viên cần đăng nhập bằng tài khoản Firebase thuộc project được cấu hình. Người quản trị cập nhật `FIREBASE_PROJECT_IDS` để backend chấp nhận đúng Firebase project của ứng dụng.

Sau khi phát hành backend, gửi cho nhóm HTTPS URL và lệnh chạy Flutter ở trên. Mọi người dùng cùng URL; không cần chạy API hoặc nhập AI key trên từng máy. Dữ liệu lịch sử vẫn được phân tách theo tài khoản Firebase đăng nhập.

## 5. Kiểm tra trước khi chia sẻ

- Mở `https://YOUR-API-DOMAIN/health` và xác nhận trả về `{"status":"ok"}`.
- Mở `/docs` để kiểm tra API đã khởi động và có các route cần thiết.
- Đăng nhập Flutter, tạo một lượt Roleplay, gửi tin nhắn và xác nhận AI trả lời.
- Mở lại lịch sử bằng cùng tài khoản rồi xác nhận tài khoản khác không thể xem phiên đó.
- Kiểm tra endpoint danh sách tình huống và bài Shadowing có dữ liệu.

Đưa URL HTTPS và các lệnh dùng chung vào README sau khi deployment được tạo. Chỉ người quản trị triển khai mới cần quyền xem các giá trị secret.
