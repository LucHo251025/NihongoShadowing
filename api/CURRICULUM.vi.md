# Backend pilot N5 — unit 1

Đã nhập riêng `n5-u001` (Giới thiệu bản thân): 6 từ, 3 điểm ngữ pháp,
6 câu kiểm tra cách đọc, 3 câu điền ngữ pháp, 3 câu vận dụng và script shadowing.
781 unit còn lại chưa nhập. Nội dung vẫn cần giáo viên duyệt; shadowing có
3 lượt lời, chưa có audio. Flutter đã nối API mới qua màn hình riêng, mở từ
thẻ **N5 • Unit 1: Giới thiệu bản thân** trên trang **Lộ trình** sau khi đăng nhập.

## Chạy và kiểm tra

Tại thư mục `api`:

```powershell
$env:DATABASE_BACKEND = "sqlite"
.\.venv\Scripts\python.exe -m scripts.seed_curriculum
.\.venv\Scripts\python.exe -m uvicorn main:app --host 127.0.0.1 --port 8000
```

```powershell
.\.venv\Scripts\python.exe -m unittest discover -s tests -p test_curriculum.py -v
```

Seed chạy lại không tạo trùng. Sau khi có câu trả lời, seed từ chối đổi nội dung
hoặc đáp án; cần version unit mới. Sáu bảng `curriculum_*` được tạo bằng
SQLAlchemy `create_all`, dùng cấu hình database hiện có và tách khỏi tiến độ cũ.
Database SQLite local đã được sao lưu tại `backups/before_curriculum_unit1.db`.
Bộ chấm không gọi model; app khởi động được khi thiếu Gemini key, roleplay dùng
fallback sẵn có. Kiểm thử dùng SQLite riêng; chưa kiểm thử thực tế trên MySQL.

## Contract cho Flutter

Gốc `{unit}` = `/curriculum/units/n5-u001`. Các endpoint học cá nhân yêu cầu
`X-Firebase-UID`. Header này là định danh pilot của app hiện tại, **chưa xác thực
Firebase ID token**; chỉ dùng local tới khi có lớp xác thực.

| Method và đường dẫn | Nội dung |
|---|---|
| `GET /curriculum/units` | Unit đã nhập |
| `GET {unit}` | Metadata, từ, ngữ pháp và URL shadowing; không có đáp án test |
| `GET {unit}/progress` | `state`, `next_action` |
| `POST {unit}/prerequisites` | `{"kana_ready": true}` — tự xác nhận kana trong pilot |
| `POST {unit}/stages/{stage}/complete` | Xác nhận đọc thẻ/ngữ pháp hoặc nhận bàn giao shadowing |
| `GET {unit}/stages/{stage}/questions` | Đề ở bước hiện tại, cờ `answered`, không có đáp án/rubric |
| `POST {unit}/answers` | Chấm, lưu câu trả lời và trả phản hồi/bước tiếp theo |
| `POST {unit}/stages/{stage}/retry` | Mở lượt mới sau khi làm hết bài mà chưa đạt |
| `GET {unit}/mistakes` | Lỗi/hint của mọi lượt, đề, giải thích, ID kiến thức, thời gian và câu đã nhập |
| `GET {unit}/reviews` | Cờ yếu/đến hạn, ngày UTC, số lần ôn, câu hỏi public |
| `POST {unit}/reviews/answers` | Chấm câu ôn đến hạn và dời lịch |
| `GET {unit}/shadowing` | `content_id`, script, trạng thái audio và tốc độ đã kiểm chứng |

Payload nộp đáp án:

```json
{
  "request_id": "uuid-cho-lan-nop",
  "exercise_id": "n5-u001-cloze-1",
  "answer": "です",
  "hint_used": false,
  "response_ms": 3200
}
```

Giữ nguyên `request_id` khi gửi lại do lỗi mạng: nhận lại kết quả đã lưu, không
ghi/chấm/lên lịch hai lần. Cùng ID nhưng đổi payload hoặc trả lời lại cùng câu
trong một lượt bằng ID mới trả `409`. `422` khi gửi điểm/cờ đậu/trường lạ;
`404` khi unit/câu không tồn tại hoặc sai unit; `409` khi bỏ bước hoặc có cập
nhật đồng thời. Tải lại `/progress` trước khi tiếp tục; kết quả request cũ là
snapshot tại lúc nộp.

Thứ tự: `flashcards → vocab_test → grammar_lesson → grammar_test → integration
→ shadowing_handoff`. Giữ bước vận dụng có trong dataset. `next_action` còn có
`complete_prerequisites`, `review_due`, `remediate`, `session_complete`.
Khi `remediate`, cho xem lỗi rồi gọi `retry` để làm cả bài trong lượt mới.
`complete` chỉ nhận `flashcards`, `grammar_lesson`, `shadowing_handoff`;
backend tự quyết định hoàn thành test. Xác nhận xem thẻ/nhận shadowing là sự
kiện tự báo cáo, không phải bằng chứng đã học hay đã luyện nói.

Điểm = số câu đúng không hint / tổng câu của lượt. Cần trả lời hết câu, kiểm
tra đủ mục tiêu và đạt 80%: từ cần 5/6, ngữ pháp và vận dụng cần 3/3. Lưu điểm
lần trả lời đầu trong từng lượt, giữ lịch sử khi học lại. Chuẩn hóa NFKC,
katakana → hiragana, khoảng trắng, dấu kết câu; không đổi `わ` thành `は`.
Chấm theo đáp án biên soạn, chưa chấm tự do theo ngữ nghĩa. Câu 私 yêu cầu rõ
cách đọc trang trọng わたくし; thẻ dạy thêm わたし cho hội thoại.

Sai/hint: đánh dấu yếu, hẹn sau 1 ngày. Qua test: hẹn ôn các mục chưa có lịch.
Ôn đúng tăng khoảng theo 1, 3, 7, 14 ngày; sai quay về 1 ngày. Chỉ bỏ cờ yếu
sau khi ôn đúng. Ôn đến hạn ưu tiên trước bài mới. Lịch là quy tắc thử nghiệm,
chưa cá nhân hóa. `session_complete` không tạo điểm phát âm hay khẳng định nhớ lâu.

## Kiểm tra Flutter

Từ `flutter_application_1`:

```powershell
flutter analyze --no-pub lib/features/curriculum lib/features/roadmap/presentation/screens/roadmap_screen.dart
flutter test --no-pub test/curriculum_screen_test.dart
```

Widget test dùng API giả để kiểm tra cả luồng, tiếp tục bài từ tiến độ backend,
và giữ nguyên request/đáp án khi lỗi mạng. Bộ kiểm thử HTTP riêng dùng API và
SQLite thật. Chưa kiểm thử thủ công toàn bộ app trên thiết bị Android.

Kết quả ngày 04/11/2026: 8 kiểm thử backend, 5 kiểm thử dữ liệu và 3 widget test
đạt; analyzer cho phần sửa không có vấn đề; `flutter build web --no-pub` thành
công. Bản build JavaScript có cảnh báo Wasm dry-run từ dependency `flutter_tts`
hiện có; chưa xác nhận tương thích Wasm.

## Dữ liệu training

Tại thư mục `dataTraining` bên cạnh repo:

```powershell
python -m learning.build_dataset
python -m learning.export_pilot
python -m learning.make_colab_bundle
```

Seed và SFT cùng nguồn. Thêm 24 mẫu hỏi bài/giải thích lỗi đã chấm cho pilot;
mẫu hỏi không chứa đáp án. Phản hồi lỗi nhận đáp án khi `submitted=true`,
`grading_source=backend_rules`. Đây là mẫu template chưa được giáo viên duyệt.
Model sẽ chỉ hướng dẫn/trình bày; điểm, bước học và lịch ôn thuộc backend.

Seed private ở `data/n5_unit1.private.json`, ngoài `static`. Dữ liệu dẫn xuất
CC BY-SA 4.0; xem `data/NOTICE.md` và `data/LICENSE`.
