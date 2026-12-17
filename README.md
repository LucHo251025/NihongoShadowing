# NihongoShadowing

Standalone snapshot of the Flutter learning app and FastAPI backend.

## Project layout

- `flutter_application_1/` — Flutter client.
- `api/` — FastAPI backend and database code.
- `docs/` — project assignment workbook, project map, and run guide.

Unit N5 pilot: [data import, grading, progression and review API](api/CURRICULUM.vi.md).

## Team contribution

- [CONTRIBUTING.md](CONTRIBUTING.md) — branch, commit, ownership, and pull request rules.
- [Project map](docs/PROJECT_MAP.md) — current Flutter → API → database wiring and known gaps.
- [Run guide](docs/RUN_GUIDE.md) — local API and Flutter startup instructions.
- [Assignment workbook](docs/PhanCong_NihongoShadowing.xlsx) — task IDs, owners, dependencies, and test checklist.

## Run Flutter Web

```powershell
.\run-web.ps1
```

The current dependency lockfile requires Dart 3.13 or newer. The launcher uses
the workspace Flutter 3.50 SDK when present, otherwise checks Flutter on PATH.
To choose another compatible SDK, pass `-FlutterSdk C:\path\to\flutter`.
The app opens at `http://localhost:8081`; use the browser window opened by Flutter
for debugging. If DWDS reports `Not connected to an application`, stop the run
with `q`, close its old app tab and rerun the launcher to create a fresh debug
connection. Avoid keeping app tabs connected to stopped development servers.

## Run the API

Install Python 3, then run these commands from the repository root. Set
`DATABASE_BACKEND` to `mysql` when using the MySQL credentials in `api/.env`;
use `sqlite` for a local SQLite database.

```powershell
py -3 -m venv .\api\.venv
.\api\.venv\Scripts\python.exe -m pip install -r .\api\requirements.txt
$env:DATABASE_BACKEND = "mysql"
.\api\.venv\Scripts\python.exe -m uvicorn api.main:app --reload --host 0.0.0.0 --port 8000
```

API docs: `http://127.0.0.1:8000/docs`. Flutter Web uses `127.0.0.1:8000`; Android Emulator uses `10.0.2.2:8000`.

The N5 curriculum, grading and reviews work without a Gemini key. Gemini is
only needed for the AI features that call it. Use MySQL to access the existing
25-unit curriculum; an empty SQLite database will show an empty learning map.
`api/.env` is loaded from its absolute project path regardless of working directory.

Firebase client configuration is in the Flutter project. Keep server API keys in local environment variables, not in Git.

# YouTube Shadowing

## Hướng dẫn cài đặt và chạy dự án với Azure Key Vault

Dự án sử dụng Azure Key Vault để quản lý API keys tập trung. Thành viên không cần chia sẻ file `.env` chứa các API key đã được lưu trên Azure.

## 1. Yêu cầu môi trường

- Python
- Flutter SDK
- Git
- Azure CLI
- Visual Studio Code
- Tài khoản Microsoft được cấp quyền truy cập Azure Key Vault

## 2. Cài đặt Azure CLI

Mở PowerShell và chạy:

```powershell
winget install Microsoft.AzureCLI
```

Nếu không cài được bằng winget, tải trực tiếp tại:

https://aka.ms/installazurecliwindowsx64

Sau khi cài đặt, khởi động lại VS Code.

Kiểm tra:

```powershell
az --version
```

Nếu PowerShell không nhận diện lệnh `az`, chạy:

```powershell
$env:Path += ";C:\Program Files\Microsoft SDKs\Azure\CLI2\wbin"
```

## 3. Đăng nhập Azure

```powershell
az login --use-device-code --tenant thota23itevkuudn.onmicrosoft.com --allow-no-subscriptions
```

Mở đường dẫn đăng nhập được hiển thị trong terminal, nhập mã xác thực và đăng nhập bằng tài khoản đã được cấp quyền.

Nếu Azure yêu cầu chọn subscription, chọn subscription phù hợp hoặc nhấn Enter để giữ mặc định.

Thành viên cần được quản trị viên cấp quyền **Key Vault Secrets User** trên Key Vault `nihongo-shadowing-be`.

Kiểm tra quyền truy cập:

```powershell
az keyvault secret list --vault-name nihongo-shadowing-be --query "[].name" -o table
```

## 4. Tải source code

Nếu chưa clone dự án:

```bash
git clone <repository-url>
cd NihongoShadowing
git checkout key/render-youtube-team
```

Nếu đã clone dự án:

```bash
git checkout key/render-youtube-team
git pull origin key/render-youtube-team
```

## 5. Cài đặt Backend

Tại thư mục gốc `NihongoShadowing`, chạy:

```powershell
python -m venv api/.venv
Set-ExecutionPolicy -Scope Process -ExecutionPolicy RemoteSigned
.\api\.venv\Scripts\Activate.ps1
python -m pip install -r api/requirements.txt
```

Không cần tạo lại `.venv` nếu đã có môi trường Python hoạt động.

## 6. Kiểm tra Azure Key Vault

Tại thư mục gốc dự án:

```powershell
python -c "import os; from api.azure_config import load_secrets; load_secrets(); print({k: bool(os.getenv(k)) for k in ['OPENAI_API_KEY','AZURE_SPEECH_KEY','AZURE_SPEECH_REGION']})"
```

Kết quả mong đợi:

```text
[Azure] Loaded secrets successfully
{'OPENAI_API_KEY': True, 'AZURE_SPEECH_KEY': True, 'AZURE_SPEECH_REGION': True}
```

Các API key OpenAI và Azure Speech được tải tự động từ Azure Key Vault nếu chưa có trong môi trường local.

Chức năng tạo phụ đề bằng Gemini cần cấu hình thêm `GEMINI_API_KEY` nếu secret này chưa được tích hợp vào Azure Key Vault.

## 7. Chạy dự án

Mở hai terminal riêng biệt trong VS Code.

### Terminal 1 — Backend (FastAPI)

Chạy từ thư mục gốc `NihongoShadowing`:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy RemoteSigned
.\api\.venv\Scripts\Activate.ps1
$env:Path += ";C:\Program Files\Microsoft SDKs\Azure\CLI2\wbin"
python -m uvicorn api.main:app --host 0.0.0.0 --port 8000
```

Backend API:

http://127.0.0.1:8000

Swagger API:

http://127.0.0.1:8000/docs

Chờ thông báo `Application startup complete` trước khi sử dụng Frontend.

### Terminal 2 — Frontend (Flutter Web)

Mở terminal mới tại thư mục gốc dự án:

```powershell
cd flutter_application_1
flutter pub get
flutter run -d web-server --web-hostname localhost --web-port 8081
```

Truy cập ứng dụng:

http://localhost:8081

Giữ cả hai terminal hoạt động trong quá trình sử dụng ứng dụng.

## 8. Database

Backend ưu tiên sử dụng MySQL.

Nếu không kết nối được MySQL, Backend sẽ chuyển sang SQLite tại:

```text
api/nihongo_learning1.db
```

Dữ liệu SQLite có thể khác dữ liệu trong MySQL.

## 9. Xử lý lỗi thường gặp

| Lỗi | Cách xử lý |
|---|---|
| Azure CLI not found on path | Kiểm tra Azure CLI và cập nhật PATH |
| DefaultAzureCredential failed | Kiểm tra đăng nhập Azure và quyền Key Vault |
| No module named azure_config | Kiểm tra relative import trong api/main.py |
| Attempted relative import | Chạy Backend từ thư mục gốc bằng api.main:app |
| ERR_CONNECTION_REFUSED | Kiểm tra Backend tại cổng 8000 |
| No pubspec.yaml file found | Chuyển vào thư mục flutter_application_1 |
| Gemini 502 Bad Gateway | Kiểm tra Gemini API key, model, quota và log Backend |

## 10. Bảo mật

- Không commit file `.env` chứa API key thật.
- Không commit thư mục `.venv`.
- Không hardcode API key trong source code.
- Không chia sẻ access token hoặc thông tin xác thực.
- Chỉ cấp quyền Key Vault cho thành viên đáng tin cậy.
- Thành viên có quyền Key Vault Secrets User có thể đọc giá trị secret.
- Không chỉnh sửa source code bên trong thư mục `.venv`.