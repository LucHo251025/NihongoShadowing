# CLAUDE.md

Hướng dẫn cho Claude Code khi làm việc trong repo này. Trả lời người dùng bằng tiếng Việt.

## Dự án

NihongoShadowing: app học tiếng Nhật bằng phương pháp shadowing.

- `flutter_application_1/` — app Flutter (Web, Android, Windows…). Code chính trong `lib/`, chia theo tính năng: `lib/core/` (config, network, theme, audio) và `lib/features/<tên>/` (auth, onboarding, home, roadmap, shadowing, roleplay, dictionary, profile, admin).
- `api/` — backend FastAPI: `routers/` → `crud/` → `models/` (SQLAlchemy) + `schemas/` (Pydantic); `services/` gọi Gemini/OpenAI. DB là MySQL, tự fallback SQLite (`api/nihongo_learning1.db`).
- Đăng nhập dùng Firebase Auth phía client; backend không có endpoint login.
- Bản đồ chi tiết Flutter → API → DB: `docs/PROJECT_MAP.md`. Cách chạy: `docs/RUN_GUIDE.md`.

## Lệnh thường dùng

Flutter (chạy trong `flutter_application_1/`):

```powershell
flutter pub get
flutter analyze
flutter test
flutter run -d chrome
flutter devices
```

Backend (chạy trong `api/`, dùng venv có sẵn):

```powershell
$env:DATABASE_BACKEND = "sqlite"
.\.venv\Scripts\python.exe -m uvicorn main:app --reload --host 0.0.0.0 --port 8000
```

API docs: http://127.0.0.1:8000/docs. Backend cần `GEMINI_API_KEY` trong `api/.env` mới khởi động được.

## URL API theo nền tảng

`flutter_application_1/lib/core/config/api_config.dart`: Web/desktop → `127.0.0.1:8000`, Android Emulator → `10.0.2.2:8000`, thiết bị thật → IP LAN (cờ `_usePhysicalDevice`). Không commit IP cá nhân.

## Quy tắc làm việc (xem `CONTRIBUTING.md`)

- Không làm trực tiếp trên `main`; tạo nhánh `feature/`, `fix/`, `docs/`, `refactor/`, `test/`, `chore/`.
- Mỗi nhánh/PR một mục tiêu. Chỉ stage file thuộc task, không `git add .`.
- Commit dạng `feat: ...`, `fix: ...`, `docs: ...`.
- Phân vùng: `api/**` (backend owner), `flutter_application_1/lib/**` (Flutter owner), `docs/PROJECT_MAP.md` chỉ owner điều phối sửa. Không định dạng lại toàn dự án hay đổi tên/di chuyển file ngoài phạm vi task.
- Không commit `.env`, API key, token, file `.db`, build output.

## Lưu ý đã biết

- Roleplay và `shadowing_results` dùng `user_id` số, còn progress/profile dùng Firebase UID — chưa thống nhất.
- API admin chưa kiểm tra quyền phía backend.
- Có cả `api/models.py` và thư mục `api/models/`; Python ưu tiên thư mục.
- Schema tạo bằng `Base.metadata.create_all()`, chưa có Alembic; thay đổi schema đi kèm file `migration_*.sql`.
