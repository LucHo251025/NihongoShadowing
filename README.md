# KageGo · NihongoShadowing

KageGo là ứng dụng hỗ trợ học tiếng Nhật trên Web và Android. Người học có thể theo lộ trình N5, luyện nghe và nói bằng phương pháp Shadowing, trò chuyện nhập vai với AI và theo dõi tiến độ học tập.

## Chức năng

- **Người học** — Đăng ký và đăng nhập, học theo lộ trình N5, làm bài tập và ôn lại câu sai, luyện Shadowing theo chủ đề hoặc video YouTube, luyện hội thoại nhập vai và tra từ điển Nhật–Việt.
- **Quản trị viên** — Xem tổng quan và quản lý nội dung học như lộ trình, chủ đề Shadowing và kịch bản Roleplay.

## Công nghệ

- **Giao diện** — Flutter, Dart, Firebase Authentication và Google Sign-In.
- **Máy chủ và dữ liệu** — Python, FastAPI, Uvicorn, SQLAlchemy và MySQL.
- **AI và giọng nói** — Gemini, Azure Speech và Azure Key Vault cho cấu hình khóa dùng chung của nhóm.

## Cài đặt trên Windows

Chuẩn bị Git, PowerShell, Python 3.13 trở lên, Flutter 3.44 trở lên đi kèm Dart 3.12 trở lên và MySQL 8.4. Dùng Chrome để chạy Web hoặc Android Studio với một máy ảo Android. Cài FFmpeg và kiểm tra bằng `ffmpeg -version` nếu thử chức năng chấm phát âm.

### 1. Tải mã nguồn và nạp dữ liệu

Chạy trong PowerShell.

```powershell
git clone --branch main https://github.com/LucHo251025/NihongoShadowing.git
cd NihongoShadowing
```

Giải nén [hồ sơ KageGo trên Google Drive](https://drive.google.com/file/d/1YiXVsiSVbLt4zxMZ5kaPFg_qfu_RbAJc/view?usp=sharing), rồi chép `3_CSDL_nihongo_learning1.sql` vào thư mục gốc vừa clone. Dùng một máy chủ MySQL chưa có các bảng của `nihongo_learning1` và chạy lệnh sau. Nếu MySQL được cài ở đường dẫn khác, thay đường dẫn tới `mysql.exe`.

```powershell
& "C:\Program Files\MySQL\MySQL Server 8.4\bin\mysql.exe" -u root -p --default-character-set=utf8mb4 -e "source 3_CSDL_nihongo_learning1.sql"
```

Nhập mật khẩu MySQL khi được hỏi. File SQL tạo cơ sở dữ liệu `nihongo_learning1` với dữ liệu học mẫu.

### 2. Cấu hình và chạy FastAPI

Từ thư mục gốc, sao chép file cấu hình mẫu.

```powershell
Copy-Item api\.env.example api\.env
notepad api\.env
```

Trong `api/.env`, đặt `DATABASE_BACKEND=mysql` và thêm hoặc sửa các biến sau. Thay giá trị mẫu ở `MYSQL_PASSWORD` bằng mật khẩu của tài khoản MySQL trên máy cài đặt.

```dotenv
MYSQL_HOST=localhost
MYSQL_PORT=3306
MYSQL_USER=root
MYSQL_PASSWORD=mat_khau_mysql_cua_ban
MYSQL_DATABASE=nihongo_learning1
ADMIN_EMAILS=
```

Giữ `FIREBASE_PROJECT_IDS` từ file mẫu. Để thử Roleplay và tạo phụ đề YouTube bằng AI, điền `GEMINI_API_KEY`. Để thử chấm phát âm, điền `AZURE_SPEECH_KEY` và `AZURE_SPEECH_REGION` khớp với tài nguyên Azure Speech.

Khi khởi động, máy chủ lấy các biến `OPENAI_API_KEY`, `AZURE_SPEECH_KEY` và `AZURE_SPEECH_REGION` còn trống từ Azure Key Vault. Người dùng không có quyền vào Key Vault cần cung cấp đủ ba biến trong `api/.env`. Để chạy thử các luồng cơ bản mà chưa có khóa, tài liệu cài đặt dùng giá trị `chua-cau-hinh` cho hai biến khóa này và `eastasia` cho vùng Azure. Các chức năng phụ thuộc dịch vụ vẫn cần khóa hợp lệ. Giữ khóa và mật khẩu trong cấu hình cục bộ.

Thành viên đã được cấp quyền Azure Key Vault có thể đăng nhập Azure CLI trước khi chạy API.

```powershell
az login --use-device-code --tenant thota23itevkuudn.onmicrosoft.com --allow-no-subscriptions
```

Tạo môi trường Python, cài thư viện và khởi động API từ thư mục gốc.

```powershell
py -3 -m venv .\api\.venv
.\api\.venv\Scripts\python.exe -m pip install -r .\api\requirements.txt
.\api\.venv\Scripts\python.exe -m uvicorn api.main:app --host 0.0.0.0 --port 8000
```

Giữ cửa sổ này mở. Tài liệu Swagger có tại [localhost cổng 8000](http://127.0.0.1:8000/docs) khi máy chủ đang chạy.

### 3. Chạy Flutter

**Web.** Mở cửa sổ PowerShell thứ hai tại thư mục gốc và chạy lệnh sau. Ứng dụng mở ở `http://localhost:8081` và gọi API tại `http://127.0.0.1:8000`.

```powershell
cd flutter_application_1
flutter pub get
flutter run -d chrome --web-port 8081
```

Nếu có nhiều bản Flutter, chạy `.\run-web.ps1 -FlutterSdk <thư mục SDK>` từ thư mục gốc để chọn bản tương thích. Cách này cần PowerShell cho phép chạy script.

**Android.** Khởi động máy ảo trong Android Studio, rồi chạy các lệnh sau từ thư mục gốc. Thay `emulator-5554` bằng mã thiết bị hiển thị trong `flutter devices`. Máy ảo gọi API trên máy tính qua `http://10.0.2.2:8000`.

```powershell
cd flutter_application_1
flutter pub get
flutter devices
flutter run -d emulator-5554
```

## Dùng thử

- **Người học** — Bấm **Tạo tài khoản**, nhập email và đặt mật khẩu từ 6 ký tự. Chọn trình độ N5, mở một bài học và thử trắc nghiệm hoặc Shadowing. Dùng email và mật khẩu trên máy ảo Android. Cấp quyền micro khi ứng dụng yêu cầu.
- **Quản trị viên** — Thêm email Google dùng thử vào `ADMIN_EMAILS`, khởi động lại API, mở `http://localhost:8081/admin` trên Chrome và đăng nhập bằng tài khoản Google đó. API kiểm tra email đã được xác minh và có trong danh sách cấu hình.

## Tài liệu dự án

- [Hồ sơ nộp bài, hướng dẫn cài đặt, cơ sở dữ liệu và video demo](https://drive.google.com/file/d/1YiXVsiSVbLt4zxMZ5kaPFg_qfu_RbAJc/view?usp=sharing)
- [Hướng dẫn chạy và trình bày](docs/RUN_GUIDE.md)
- [Sơ đồ kết nối Flutter, API và cơ sở dữ liệu](docs/PROJECT_MAP.md)
- [Lộ trình N5, nhập dữ liệu và API ôn tập](api/CURRICULUM.vi.md)
- [Bảng phân công và checklist kiểm thử](docs/PhanCong_NihongoShadowing.xlsx)
- [Quy ước đóng góp](CONTRIBUTING.md)
