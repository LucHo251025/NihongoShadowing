# CLAUDE.md

Hướng dẫn cho Claude Code khi làm việc trong repo này. Trả lời người dùng bằng tiếng Việt.

## Dự án

NihongoShadowing: app học tiếng Nhật bằng phương pháp shadowing.

- `flutter_application_1/` — app Flutter (Web, Android, Windows…). Code chính trong `lib/`, chia theo tính năng: `lib/core/` (config, network, theme, audio) và `lib/features/<tên>/` (auth, onboarding, home, roadmap, shadowing, roleplay, dictionary, profile, admin).
- `api/` — backend FastAPI (package Python, dùng import tương đối `from .database ...`): `routers/` → `crud/` → `models/` (SQLAlchemy) + `schemas/` (Pydantic); `services/` gọi Gemini/OpenAI/Azure. Lộ trình học mới nằm ở `routers/curriculum.py` + `services/curriculum_service.py` (bảng `curriculum_*`).
- Đăng nhập dùng Firebase Auth phía client; backend không có endpoint login. Hai kiểu định danh đang cùng tồn tại: roleplay, tiến độ shadowing (`segment_topic`) và YouTube kiểm tra Firebase ID token qua `Authorization: Bearer`; lộ trình (`curriculum`), hồ sơ và `user_progress` chỉ đọc header `X-Firebase-UID` (chưa xác thực token).
- Bản đồ chi tiết Flutter → API → DB: `docs/PROJECT_MAP.md`. Cách chạy đầy đủ (Azure Key Vault, Flutter Web): `README.md`. Nạp dữ liệu lộ trình: `api/CURRICULUM.vi.md`.

## Lệnh thường dùng

Flutter (chạy trong `flutter_application_1/`):

```powershell
flutter pub get
flutter analyze
flutter test
flutter run -d chrome --web-hostname localhost --web-port 8081
flutter devices
```

`run-web.ps1` ở thư mục gốc chạy đúng lệnh trên; nếu PowerShell chặn script (Execution Policy) thì chạy thẳng lệnh `flutter run`, không đổi chính sách bảo mật của máy.

Backend — **chạy từ thư mục gốc repo**, không chạy trong `api/` (lệnh cũ `uvicorn main:app` sẽ lỗi `attempted relative import`):

```powershell
.\api\.venv\Scripts\python.exe -m pip install -r .\api\requirements.txt
.\api\.venv\Scripts\python.exe -m uvicorn api.main:app --reload --host 0.0.0.0 --port 8000
```

API docs: http://127.0.0.1:8000/docs.

## Cấu hình backend (`api/.env`, không commit; Claude không đọc file này)

- **Database**: `DATABASE_BACKEND` = `mysql` | `sqlite` | `auto` (mặc định `auto`: thử MySQL rồi fallback SQLite `api/nihongo_learning1.db`). Chế độ `auto` tự tạo database MySQL; chế độ `mysql` **không** tự tạo — database `MYSQL_DATABASE` phải có sẵn. Biến: `MYSQL_HOST`, `MYSQL_PORT`, `MYSQL_USER`, `MYSQL_PASSWORD`, `MYSQL_DATABASE`, hoặc `DATABASE_URL`.
- **Dữ liệu không đi theo Git**: DB mới tạo sẽ trống. Lộ trình N5 nạp bằng `python -m api.scripts.import_curriculum_dataset` (chạy từ thư mục gốc) rồi các script trong `api/CURRICULUM.vi.md`. Một số script (vd. `repair_n5_unit2`) ghi đè file trong `api/data/` — khôi phục bằng `git restore` nếu không định commit.
- **Azure Key Vault**: khi khởi động, `api/azure_config.py` lấy `OPENAI_API_KEY`, `AZURE_SPEECH_KEY`, `AZURE_SPEECH_REGION` từ Key Vault `nihongo-shadowing-be` nếu thiếu trong môi trường; không có `az login` + quyền "Key Vault Secrets User" thì backend **dừng hẳn**. Chạy thử local không có quyền: đặt 3 biến đó bằng giá trị giả trong terminal trước khi chạy uvicorn (TTS sẽ tự chuyển sang gTTS, chấm giọng Azure/OpenAI không hoạt động).
- **Gemini**: `GEMINI_API_KEY` chỉ cần cho AI roleplay và tạo phụ đề YouTube; backend vẫn khởi động khi để trống.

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

- Định danh người dùng chưa thống nhất: `shadowing_results` dùng `user_id` số; roleplay gắn chủ phiên qua bảng `roleplay_session_owner` (hash Firebase UID); progress/profile/curriculum dùng Firebase UID thô từ header.
- API admin chưa kiểm tra quyền phía backend.
- Có cả `api/models.py` và thư mục `api/models/`; Python ưu tiên thư mục.
- Schema tạo bằng `Base.metadata.create_all()`, chưa có Alembic; thay đổi schema đi kèm file `migration_*.sql`.
