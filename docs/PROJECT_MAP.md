# NihongoShadowing: bản đồ Flutter → API → database

> Tài liệu kiểm kê cấu trúc hiện có trong repo. Đây là bản đồ dựa trên mã nguồn; các luồng API chưa được xác nhận bằng kiểm thử runtime trừ khi ghi rõ.

## 1. Sơ đồ tổng thể

```mermaid
flowchart LR
  U[Người dùng] --> F[Flutter: flutter_application_1/lib]
  F -->|Firebase Auth SDK| FB[Firebase Authentication]
  F -->|HTTP tại ApiConfig.baseUrl| A[FastAPI: api/main.py]
  A --> R[api/routers]
  R --> C[api/crud]
  C --> M[SQLAlchemy models]
  M --> DB[(MySQL hoặc SQLite)]
  R --> X[Gemini / Azure Speech / Google TTS / dịch vụ từ điển]
```

Luồng khởi động Flutter: `lib/main.dart` khởi tạo Firebase → `AuthGate` quyết định onboarding hoặc `MainScreen` → các tab tạo màn hình Home, Lộ trình, Shadowing, Roleplay và Hồ sơ. Mục Chat trên thanh điều hướng hiện mở `ScenarioSelectionScreen` của Roleplay; thư mục `features/kingo_chat` không phải màn hình được gắn vào tab này.

Backend được tạo trong `api/main.py`: đăng ký các router, gọi `Base.metadata.create_all()` và mount file tĩnh tại `/static`. Database cấu hình trong `api/database.py`.

## 2. Cấu hình kết nối

| Nơi cấu hình | Giá trị/hành vi hiện tại |
|---|---|
| Flutter API URL | `lib/core/config/api_config.dart`: Web dùng `http://127.0.0.1:8000`; Android Emulator dùng `http://10.0.2.2:8000`; thiết bị Android thật có IP `172.20.10.6` nhưng cờ chọn thiết bị thật đang tắt. |
| Flutter HTTP | `lib/core/network/app_http_client.dart` bọc HTTP và đặt timeout; chưa phải mọi màn hình đều dùng wrapper này và wrapper không tự thêm Firebase Bearer token. |
| Database | `api/database.py`: `DATABASE_BACKEND=sqlite` ép dùng SQLite; mặc định `auto` thử MySQL rồi fallback sang SQLite nếu MySQL không kết nối được. SQLite mặc định ở `api/nihongo_learning1.db`. |
| Tạo schema | `api/main.py` gọi `Base.metadata.create_all()` lúc nạp ứng dụng; repo hiện chưa dùng Alembic trong luồng này. |
| Cấu hình dịch vụ ngoài | Gemini đọc `GEMINI_API_KEY`/`GEMINI_API_KEYS`; TTS/evaluation có thể dùng Azure Speech và Google API key. Không commit `.env`, key hoặc token. |

## 3. Bản đồ chức năng

| Chức năng / màn hình Flutter | API được gọi | Nơi dữ liệu đi tới |
|---|---|---|
| Đăng ký/đăng nhập: `features/auth/presentation/screens/`, `features/auth/services/auth_service.dart` | Firebase Auth trực tiếp; không gọi endpoint đăng nhập FastAPI. | Tài khoản được quản lý bởi Firebase Authentication, không phải bảng người dùng SQL trong luồng hiện tại. `AuthService` lấy và cache Firebase ID token trong SharedPreferences. |
| Onboarding/chọn cấp độ: `features/onboarding/.../level_selection_screen.dart`, `core/services/user_prefs_service.dart` | `GET /profile/`, `PUT /profile/level` | SQL `user_profiles` (`user_firebase_id`, `jlpt_level`). Cấp độ cũng được cache cục bộ theo UID. |
| Home: `features/home/presentation/screens/home_screen.dart` | `GET /lessons/?limit=200`; gọi `ProgressService` để lấy `GET /progress/`. | SQL `lessons`, `user_progress`. Một số chỉ số như streak, số dư và lịch hoạt động hiện là dữ liệu mẫu trong UI, không phải dữ liệu truy vấn từ DB. |
| Lộ trình: `features/roadmap/presentation/screens/roadmap_screen.dart`, `features/roadmap/services/progress_service.dart` | `GET /lessons/`, `GET /progress/`, `GET /progress/{lesson_id}`, `PATCH /progress/{lesson_id}` | SQL `lessons`, `user_progress`. Request hiện gửi `X-Firebase-UID` ở một số luồng. |
| Tóm tắt bài / bài kiểm tra từ vựng: `lesson_summary_screen.dart`, `vocabulary_test_screen.dart` | `GET /lessons/?limit=200`, `GET /vocabularies/?lesson_id=...` | SQL `lessons`, `vocabularies`. |
| Flashcard: `features/roadmap/presentation/screens/flashcard_screen.dart` | `GET /vocabularies/?lesson_id=...`, `POST /tts/sample` | Nội dung từ SQL `vocabularies`; trạng thái học flashcard lưu trong SharedPreferences cục bộ. TTS gọi backend rồi dịch vụ giọng nói nếu cần. |
| Danh sách Shadowing: `features/shadowing/presentation/screens/shadowing_topic_list_screen.dart` | `GET /segment-topics/`, `GET /categories/` | SQL `segment_topics`, `categories`, bảng liên kết `segment_topic_categories`. |
| Bài Shadowing: `features/shadowing/presentation/screens/shadowing_screen.dart` | `GET /shadowing/segments/{id}`, `GET /segment-topics/{id}`, `GET /shadowing/topics/{id}`, `POST /tts/sample`, `POST /evaluate/shadowing` (audio multipart). | Nội dung: `shadowing_segments`, `segment_topics`, `shadowing_topics`. Chấm giọng nói gọi dịch vụ speech bên ngoài tùy cấu hình. API lưu kết quả tồn tại tại `/shadowing/results/`, nhưng hiện chưa thấy màn Flutter này gọi endpoint đó. |
| Chat/Roleplay: `features/roleplay/screens/`, `features/roleplay/roleplay_service.dart` | `GET/POST /roleplay/scenarios`, `POST /roleplay/session`, `POST /roleplay/chat`, `GET /roleplay/history`, `GET /roleplay/history/{session_id}`, `PATCH /roleplay/session/{session_id}/mode` | SQL `roleplay_scenario` → `roleplay_session` → `roleplay_message`; câu trả lời AI dùng Gemini. Backend hiện khởi tạo Gemini client ngay khi import service nên thiếu key có thể làm API không khởi động. Roleplay đang dùng `user_id` số, chưa đồng nhất với Firebase UID. |
| Từ điển: `features/dictionary/presentation/screens/dictionary_screen.dart`, `features/dictionary/services/dictionary_service.dart` | `GET /dictionary/search?q=...&page=...`, `GET /dictionary/kanji/{character}` | Backend gọi nguồn từ điển/kanji/translate bên ngoài; không ghi vào bảng SQL theo luồng đang thấy. Lịch sử/tùy chọn tìm kiếm có thể lưu cục bộ. |
| Hồ sơ: `features/profile/presentation/screens/profile_screen.dart` | Dùng Firebase để lấy thông tin tài khoản; lấy tiến độ qua `ProgressService`; upload gọi `POST /upload/`. | Thống kê tiến độ từ `user_progress`; ảnh lưu vào `api/static/uploads`; một số giá trị mục tiêu được lưu trong SharedPreferences. |
| Admin: `features/admin/presentation/screens/`, `features/admin/services/admin_api_service.dart` | `/admin/overview`; CRUD `/lessons/`, `/vocabularies/`, `/shadowing/topics/`, `/shadowing/segments/`, `/segment-topics/`, `/categories/`, `/roleplay/scenarios`. | Cùng các bảng nội dung đã nêu. Việc kiểm tra quyền Admin phía backend là phần cần hoàn thiện, không nên mặc định rằng có màn Admin nghĩa là API đã bảo vệ. |

## 4. Các bảng SQLAlchemy

| Bảng | Vai trò / liên kết chính |
|---|---|
| `lessons` | Bài học theo cấp JLPT; cha của từ vựng, chủ đề Shadowing và tiến độ. |
| `vocabularies` | Từ vựng, có thể thuộc `lessons` hoặc `shadowing_topics`. |
| `shadowing_topics` | Bài/chủ đề Shadowing dài, có thể gắn bài học; chứa script/audio và có các đoạn con. |
| `shadowing_segments` | Nội dung từng đoạn; có thể gắn `shadowing_topics` hoặc `segment_topics`. |
| `segment_topics` | Chủ đề dùng để nhóm các đoạn; liên kết nhiều-nhiều với `categories`. |
| `segment_topic_categories` | Bảng liên kết giữa chủ đề đoạn và danh mục. |
| `categories` | Danh mục nội dung Shadowing. |
| `user_profiles` | Cấp JLPT của Firebase UID. |
| `user_progress` | Trạng thái flashcard, điểm test/Shadowing và hoàn thành theo Firebase UID + lesson; có unique constraint cặp UID/lesson. |
| `shadowing_results` | Điểm và chi tiết kết quả Shadowing theo `user_id` số và topic. |
| `roleplay_scenario`, `roleplay_session`, `roleplay_message` | Kịch bản, phiên hội thoại và tin nhắn; session dùng `user_id` số. |

## 5. Thay đổi Git đang chờ xác nhận

Kiểm kê working tree trên nhánh `chore/verify-local-setup` ngày 2026-11-01. Các file dưới đây phát sinh khi chạy `flutter pub get`; chưa được commit.

| File | Hiện trạng trong diff | Người thực hiện / phụ trách | Xử lý |
|---|---|---|---|
| `flutter_application_1/linux/flutter/generated_plugin_registrant.cc` | Git báo modified; diff nội dung không có thay đổi đáng kể, có cảnh báo LF/CRLF. | Hồ Thanh Lực | Giữ nguyên đến khi xác nhận; không đưa vào commit nếu chỉ là line ending. |
| `flutter_application_1/linux/flutter/generated_plugin_registrant.h` | Git báo modified; diff nội dung không có thay đổi đáng kể, có cảnh báo LF/CRLF. | Hồ Thanh Lực | Giữ nguyên đến khi xác nhận; không đưa vào commit nếu chỉ là line ending. |
| `flutter_application_1/linux/flutter/generated_plugins.cmake` | Git báo modified; diff nội dung không có thay đổi đáng kể, có cảnh báo LF/CRLF. | Hồ Thanh Lực | Giữ nguyên đến khi xác nhận; không đưa vào commit nếu chỉ là line ending. |
| `flutter_application_1/macos/Flutter/GeneratedPluginRegistrant.swift` | Git báo modified; diff nội dung không có thay đổi đáng kể, có cảnh báo LF/CRLF. | Hồ Thanh Lực | Giữ nguyên đến khi xác nhận; không đưa vào commit nếu chỉ là line ending. |
| `flutter_application_1/windows/flutter/generated_plugin_registrant.cc` | Git báo modified; diff nội dung không có thay đổi đáng kể, có cảnh báo LF/CRLF. | Hồ Thanh Lực | Giữ nguyên đến khi xác nhận; không đưa vào commit nếu chỉ là line ending. |
| `flutter_application_1/windows/flutter/generated_plugin_registrant.h` | Git báo modified; diff nội dung không có thay đổi đáng kể, có cảnh báo LF/CRLF. | Hồ Thanh Lực | Giữ nguyên đến khi xác nhận; không đưa vào commit nếu chỉ là line ending. |
| `flutter_application_1/windows/flutter/generated_plugins.cmake` | Git báo modified; diff nội dung không có thay đổi đáng kể, có cảnh báo LF/CRLF. | Hồ Thanh Lực | Giữ nguyên đến khi xác nhận; không đưa vào commit nếu chỉ là line ending. |
| `flutter_application_1/pubspec.lock` | Có thay đổi nội dung: một số dependency gián tiếp được nâng phiên bản; Dart tối thiểu trong lockfile đổi từ 3.10 lên 3.11. `pubspec.yaml` không đổi. | Hồ Thanh Lực | Chưa commit; xác nhận đây là cập nhật dependency có chủ đích và app vẫn chạy trước. |

Người review theo việc 0.1 trong workbook: Hà Thị Minh Huyền. Không ghi giá trị key/token vào tài liệu hoặc Git.

## 6. Điểm cần lưu ý khi chia việc

1. **Xác thực backend chưa tương đương đăng nhập Firebase:** app có Firebase Auth, nhưng `AuthService` chưa được dùng xuyên suốt để gắn Bearer token vào API client. `/profile` và `/progress` hiện đọc `X-Firebase-UID` do client gửi; backend còn fallback sang `mock_user_id` khi thiếu UID. Không xem header này là xác minh danh tính an toàn.
2. **Roleplay và kết quả Shadowing còn dùng ID số:** cần thống nhất chủ sở hữu dữ liệu với Firebase UID trước khi mở rộng lịch sử hoặc phân quyền.
3. **API client chưa thống nhất:** một số màn dùng wrapper chung, một số gọi `package:http` trực tiếp. Thay đổi `ApiConfig`, auth headers hoặc xử lý lỗi có thể ảnh hưởng nhiều chức năng.
4. **Số liệu Home chưa hoàn toàn từ DB:** streak, số dư và lịch hoạt động hiện có phần dữ liệu mẫu.
5. **Gemini key là điều kiện khởi động backend ở code hiện tại:** không có key hợp lệ thì roleplay service có thể làm API process lỗi ngay từ lúc import. Chức năng dictionary/TTS/speech cũng có phụ thuộc dịch vụ ngoài riêng.
6. **Kết quả kiểm kê Git khi lập bản đồ:** `flutter pub get` đã làm thay đổi `pubspec.lock`; các registrant Linux/macOS/Windows bị Git báo modified nhưng không có thay đổi nội dung trong diff thông thường (cảnh báo LF/CRLF). Chưa commit các thay đổi này khi chưa xác nhận dependency update có chủ đích.

## 7. Nguồn mã chính

- Flutter entry/auth: `flutter_application_1/lib/main.dart`, `features/auth/`, `features/onboarding/`.
- Flutter tabs/features: `features/home/`, `features/roadmap/`, `features/shadowing/`, `features/roleplay/`, `features/dictionary/`, `features/profile/`, `features/admin/`.
- Flutter kết nối: `core/config/api_config.dart`, `core/network/app_http_client.dart`, `core/services/user_prefs_service.dart`.
- API đăng ký router: `api/main.py`; database: `api/database.py`.
- API endpoint: `api/routers/`; nghiệp vụ truy cập dữ liệu: `api/crud/`; schema response: `api/schemas/`; bảng: `api/models/`.
