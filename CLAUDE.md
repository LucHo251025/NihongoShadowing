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
flutter run -d chrome --web-port 8081   # cổng cố định để Chrome giữ phiên đăng nhập
flutter devices
```

Backend (chạy trong `api/`, dùng venv có sẵn):

```powershell
$env:DATABASE_BACKEND = "sqlite"
.\.venv\Scripts\python.exe -m uvicorn main:app --reload --host 0.0.0.0 --port 8000
```

API docs: http://127.0.0.1:8000/docs. Backend cần `GEMINI_API_KEY` trong `api/.env` mới khởi động được.

## URL API theo nền tảng

`flutter_application_1/lib/core/config/api_config.dart`: ưu tiên `--dart-define=API_BASE_URL=...`; nếu không có thì Web/desktop → `127.0.0.1:8000`, Android Emulator → `10.0.2.2:8000`, thiết bị thật → IP LAN (cờ `_usePhysicalDevice`). Không commit IP cá nhân.

## Quy tắc làm việc với GitHub (bắt buộc — chi tiết trong `CONTRIBUTING.md`)

**Nguyên tắc chung**
- Không sửa trực tiếp trên `main`. Mỗi tính năng/lỗi/nhiệm vụ một nhánh riêng; mỗi PR chỉ một mục tiêu chính.
- Trước khi sửa: `git status`, `git branch`. Nếu có thay đổi chưa commit, **không xóa, không hoàn nguyên, không stash/ghi đè** khi chưa xác định nó thuộc nhiệm vụ nào — hỏi người dùng.
- Không ghi đè/xóa thay đổi của người khác khi chưa hiểu mục đích. File đang có người khác phụ trách → hỏi trước khi sửa.

**Nhánh** — tạo từ `main` mới nhất (`git switch main && git pull origin main && git switch -c <nhánh>`):
- `feature/…` (tính năng), `fix/…` (lỗi), `docs/…` (tài liệu), `refactor/…` (sắp xếp code), `test/…` (kiểm tra).
- Ngắn, chữ thường, không dấu, nối bằng `-`. Ví dụ: `fix/android-api-connection`.

**Chỉnh sửa**
- Hạn chế sửa file lớn dùng chung (`main.dart`, màn hình chính). Không format lại toàn dự án, không đổi tên/di chuyển nhiều file nếu task không yêu cầu.
- Phân vùng: `api/**` (backend owner), `flutter_application_1/lib/**` (Flutter owner), `docs/PROJECT_MAP.md` chỉ owner điều phối sửa.

**Commit** — dạng `loai: mo-ta-ngan` với `feat`, `fix`, `docs`, `refactor`, `test`, `chore`. Ví dụ: `fix: handle Android API connection errors`.
- Commit nhỏ, một thay đổi chính. Xem `git status` + `git diff` trước; chỉ `git add <file cụ thể>`, **không dùng `git add .`**.

**Đồng bộ trước khi tạo PR**: `git fetch origin` → cập nhật `main` → `git merge main` vào nhánh.
- Xung đột: đọc kỹ cả hai phía, không chọn ours/theirs cho cả file khi chưa kiểm tra, chạy kiểm tra lại, commit `chore: resolve merge conflicts`. Không chắc → hỏi người viết code đó.

**Pull request**: `git push -u origin <nhánh>`, rồi tạo PR theo `.github/PULL_REQUEST_TEMPLATE.md` (mục tiêu, thay đổi, cách kiểm tra, ảnh/video nếu đổi UI, phần còn thiếu/rủi ro).

**Review & merge**
- Không tự merge PR của mình khi dự án có reviewer; chỉ merge khi kiểm tra bắt buộc đã qua; ưu tiên Squash and merge; xóa nhánh sau merge.
- **Không bao giờ force push lên `main`.** Force push nhánh cá nhân chỉ khi thật cần và đã báo người cùng làm.
- Không viết lại lịch sử (amend/rebase/reset) commit đã push khi chưa hiểu ảnh hưởng.

**Không được commit**: mật khẩu, API key, token, Firebase service account, `.env` thật, log/cache/build/dữ liệu tạm, cấu hình IDE cá nhân, database cá nhân (`*.db`), audio/ảnh/dữ liệu riêng tư của người dùng. Chia sẻ tên biến qua `.env.example`. Lỡ lộ bí mật → báo ngay để thu hồi/thay key.

**Commit nhầm file (chưa push)**: `git restore --staged <file>` để bỏ khỏi stage mà vẫn giữ file.

**Quy trình**: cập nhật main → tạo nhánh → sửa một mục tiêu → xem diff → chạy kiểm tra → commit nhỏ → push → tạo PR → review → merge.

## Lưu ý đã biết

- Roleplay và `shadowing_results` dùng `user_id` số, còn progress/profile dùng Firebase UID — chưa thống nhất.
- API admin chưa kiểm tra quyền phía backend.
- Có cả `api/models.py` và thư mục `api/models/`; Python ưu tiên thư mục.
- Schema tạo bằng `Base.metadata.create_all()`, chưa có Alembic; thay đổi schema đi kèm file `migration_*.sql`.
