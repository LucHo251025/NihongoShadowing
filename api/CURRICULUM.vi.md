# Lộ trình N5 — 25 bài và ngân hàng luyện tập

## Nhập câu hỏi do model sinh sau training

Notebook `dataTraining/exports/train-n5-question-generation.ipynb` chạy tác vụ
`generate_question`, sinh câu mới và xuất `n5-question-generator-result.zip`.
Từ thư mục `api`, dùng:

```powershell
$env:DATABASE_BACKEND = "mysql"
.\.venv\Scripts\python.exe -m scripts.import_generated_questions --result "đường_dẫn/n5-question-generator-result.zip"
```

Importer đối chiếu fingerprint dataset với `data/question_generation_manifest.json`,
báo cáo train không phải smoke test, hash adapter và hash JSONL. Đây là kiểm tra
tính nhất quán của artifact; các hash không thay thế đánh giá chất lượng ngôn ngữ.
Câu mới nằm ở `curriculum_exercises.stage = generated_draft`, gắn lượt sinh trong
`curriculum_generation_runs`, có trạng thái `pending_language_review`. Không tự
thay câu hỏi đang học, không tự công bố và không đổi lịch sử/tiến độ. Chạy lại
cùng kết quả không tạo trùng. Tệp kết quả train thử/thiếu/hỏng bị từ chối.

Đã nhập riêng `n5-u001` (Giới thiệu bản thân): 6 từ, 3 điểm ngữ pháp,
6 câu trắc nghiệm điền từ, 3 câu trắc nghiệm ngữ pháp, 3 câu hái sao và script shadowing.
N5 đã gom từ 68 mốc thành 25 bài, giữ đủ 674 từ, 81 điểm ngữ pháp và toàn bộ
kanji N5 của nguồn. Unit 1 giữ nguyên ID/nội dung revision 2 và tiến độ. Các bài
2–25 dùng ID `n5-25-u002` đến `n5-25-u025`, mở tuần tự theo tiến độ backend.
Mốc cũ được lưu trữ, không xóa attempt/progress và không hiện trùng trên bản đồ.
Các unit N4–N1 vẫn là dự thảo. Tổng dataset hiện có 739 unit hoạt động và 10.720 mục.

Ngân hàng N5 có 807 câu: 537 câu từ vựng theo ngữ cảnh, 137 câu cách đọc,
81 câu chọn ngữ pháp, 27 câu sắp xếp ô sao, 25 câu đọc ngắn. Các câu điền từ nguồn
và phương án nhiễu được sinh tự động, cần rà soát độ khó và tính duy nhất của đáp án.
Bài 2–25 có nhãn thử nghiệm; không coi bộ này là đề thi JLPT chính thức hay đề mô phỏng
đầy đủ. Chưa có audio, chính tả, diễn đạt tương đương, ngữ pháp đoạn văn, đọc vừa và
tìm thông tin. Shadowing tạm khóa (Sắp ra mắt), không tính vào điều kiện hoàn thành
và mở bài tiếp theo. Sau Hái sao, app hiển thị kết quả từng phần và nút quay về lộ trình học.

## Chạy và kiểm tra

Tại thư mục `api`:

```powershell
$env:DATABASE_BACKEND = "mysql"
.\.venv\Scripts\python.exe -m scripts.upgrade_curriculum_unit1
.\.venv\Scripts\python.exe -m scripts.upgrade_n5_25
.\.venv\Scripts\python.exe -m scripts.import_curriculum_dataset
.\.venv\Scripts\python.exe -m uvicorn --app-dir .. api.main:app --host 127.0.0.1 --port 8000
```

`upgrade_n5_25` sao lưu sáu bảng trước khi chuyển đổi. Chạy lại không tạo trùng.
Unit N5 cũ trả HTTP 410; database vẫn giữ nội dung câu hỏi và lịch sử cũ.
Nội dung câu hỏi có version không được ghi đè khác đáp án dưới cùng ID.

```powershell
.\.venv\Scripts\python.exe -m unittest discover -s tests -p test_curriculum.py -v
```

Seed chạy lại không tạo trùng. Bản nội dung 2 dùng ID câu hỏi mới; script upgrade
giữ câu hỏi và lượt trả lời cũ, chỉ mở lượt mới cho các test đang dở. Các bước đã
hoàn thành được giữ lại. Script từ chối nâng cấp nếu nội dung v1 đã khác baseline.
Sáu bảng `curriculum_*` được tạo bằng
SQLAlchemy `create_all`, dùng cấu hình database hiện có và tách khỏi tiến độ cũ.
Database SQLite local đã được sao lưu tại `backups/before_curriculum_unit1.db`.
Bộ chấm không gọi model; app khởi động được khi thiếu Gemini key, roleplay dùng
fallback sẵn có. Đã áp dụng revision 2 trên MySQL ngày 07/11/2026 sau khi sao lưu
các bảng liên quan vào `backups`; kiểm thử HTTP dùng SQLite riêng.

## Contract cho Flutter

Gốc `{unit}` = `/curriculum/units/n5-u001`. Các endpoint học cá nhân yêu cầu
`X-Firebase-UID`. Header này là định danh pilot của app hiện tại, **chưa xác thực
Firebase ID token**; chỉ dùng local tới khi có lớp xác thực.

| Method và đường dẫn | Nội dung |
|---|---|
| `GET /curriculum/practice/n5?unit_id=...&limit=100` | Câu luyện thi public; không lộ đáp án hay bản câu nguồn chưa đục lỗ |
| `POST /curriculum/practice/answers` | Chấm và lưu lượt luyện thi bằng request ID; không tự tăng tiến độ bài học hay quy đổi điểm JLPT |
| `GET /curriculum/units?level=N5` | Các mốc unit, trạng thái mở/khóa, tiến độ cá nhân và ôn đến hạn; không tạo tiến độ rỗng |
| `GET {unit}` | Metadata, từ, ngữ pháp và URL shadowing; không có đáp án test |
| `GET {unit}/progress` | `state`, `next_action` |
| `POST {unit}/prerequisites` | `{"kana_ready": true}` — tự xác nhận kana trong pilot |
| `POST {unit}/stages/{stage}/complete` | Xác nhận đọc thẻ/ngữ pháp; shadowing tạm khóa (409) |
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
  "exercise_id": "n5-u001-v2-grammar_test-1",
  "answer": "c",
  "hint_used": false,
  "response_ms": 3200
}
```

Đề trắc nghiệm có `sentence_ja`, `translation_vi`, bốn `options` gồm ID và nội
dung. Gửi ID đã chọn trong `answer`. Đề hái sao có `prefix`, `suffix`,
`star_index` đếm từ 0 và bốn mảnh. Gửi toàn bộ thứ tự ID dưới dạng chuỗi JSON,
ví dụ `["c","d","b","a"]`. Backend kiểm tra đủ bốn mảnh khác nhau rồi chấm thứ
tự. Sau khi nộp, phản hồi mới có `solution`, `star_answer`, đáp án hiển thị
và giải thích. API giữ bộ chấm cũ để đọc lại kết quả lịch sử.

Giữ nguyên `request_id` khi gửi lại do lỗi mạng: nhận lại kết quả đã lưu, không
ghi/chấm/lên lịch hai lần. Cùng ID nhưng đổi payload hoặc trả lời lại cùng câu
trong một lượt bằng ID mới trả `409`. `422` khi gửi điểm/cờ đậu/trường lạ;
`404` khi unit/câu không tồn tại hoặc sai unit; `409` khi bỏ bước hoặc có cập
nhật đồng thời. Tải lại `/progress` trước khi tiếp tục; kết quả request cũ là
snapshot tại lúc nộp.

Thứ tự: `flashcards → vocab_test → grammar_lesson → grammar_test → integration
→ session_complete`. Shadowing tạm khóa. `next_action` còn có
`complete_prerequisites`, `review_due`, `remediate`, `session_complete`.
Khi `remediate`, cho xem lỗi rồi gọi `retry`. Lượt mới chỉ gồm câu còn sai,
câu đã dùng gợi ý và câu chưa trả lời. Kết quả các câu đúng từ lượt trước được
giữ lại. API trả `retained_correct` và `bank_total` cùng danh sách câu của lượt.
Các lượt làm lại từ phiên bản backend cũ cũng được lọc theo lịch sử đã lưu.
Điểm ban đầu ở `first_attempt_accuracy`, điểm lượt sửa ở `round_accuracy`,
độ bao phủ kết quả hiện tại ở `mastery_accuracy`; lịch sử câu trả lời vẫn giữ nguyên.
`complete` chỉ nhận `flashcards`, `grammar_lesson`;
backend tự quyết định hoàn thành test. Xác nhận xem thẻ/ngữ pháp là sự
kiện tự báo cáo, không phải bằng chứng đã ghi nhớ lâu dài.

Điểm = số câu đúng không hint / tổng câu của lượt. Cần trả lời hết câu, kiểm
tra đủ mục tiêu và đạt 80%: từ cần 5/6, ngữ pháp và vận dụng cần 3/3. Lưu điểm
lần trả lời đầu trong từng lượt, giữ lịch sử khi học lại. Chuẩn hóa NFKC,
katakana → hiragana, khoảng trắng, dấu kết câu; không đổi `わ` thành `は`.
Trắc nghiệm chấm theo ID lựa chọn, hái sao chấm toàn bộ thứ tự. Thẻ từ vẫn dạy
cách đọc わたくし và わたし; bài kiểm tra từ không yêu cầu gõ kana.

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

## Nhập câu hỏi do model sinh

Chạy từ thư mục gốc repo (thư mục chứa `api`), dùng MySQL trong `.env`:

```powershell
$env:DATABASE_BACKEND = 'mysql'
api\.venv\Scripts\python.exe -m api.scripts.import_generated_questions --result ..\dataTraining\exports\n5-question-generator-result.zip --review ..\dataTraining\exports\n5-generation-quality-review.json
```

Script đối chiếu fingerprint dataset, báo cáo train hoàn tất và SHA-256 của
adapter/câu hỏi trước khi nhập. Hash xác nhận tính nhất quán của các tệp,
không chứng minh câu tiếng Nhật đúng. Mỗi câu được nhập vào `generated_draft`;
không tự xuất bản, không đổi tiến độ hay câu hỏi đang dùng. Nhập lại cùng gói
không tạo bản sao. Tham số `--review` chỉ ghi lỗi/nhận xét cho đúng câu có hash
tương ứng; không thể duyệt hay xuất bản câu hỏi.

Kết quả model sinh vẫn cần kiểm tra ngữ pháp, ngữ cảnh, tính duy nhất của đáp
án và chất lượng mảnh ghép hái sao. Đây chưa phải bộ đề JLPT đã được thẩm định.

## Bộ câu đã biên tập trong bài học

`data/n5_editorial_questions.private.json` gồm 75 câu cho 25 unit: mỗi unit
1 câu từ vựng đục lỗ, 1 câu ngữ pháp đục lỗ và 1 câu hái sao. Có 58 câu viết
lại từ đầu ra model và 17 câu bổ sung do biên tập; không coi 75 câu này là đầu
ra nguyên bản của model hoặc đề thi chính thức. Đầu ra gốc vẫn giữ ở bản nháp.

Chạy tại thư mục gốc repo:

```powershell
$env:DATABASE_BACKEND = 'mysql'
api\.venv\Scripts\python.exe -m api.scripts.publish_reviewed_questions --dry-run
api\.venv\Scripts\python.exe -m api.scripts.publish_reviewed_questions
```

Script kiểm tra nguồn, mục tiêu và đủ ba dạng mỗi unit trước khi ghi trong
một transaction. Nhập lại không tạo trùng. Câu mới được ưu tiên đầu phần
kiểm tra. Lượt đã có `question_ids` giữ ngân hàng cũ dựa trên lượt đang làm
và các lần trả lời trước, nên thêm nội dung không giảm điểm thành thạo hay
buộc học lại câu đã đúng. Không xóa bài, tiến độ, lần trả lời hoặc lịch ôn.

Đã kiểm tra 23 test backend; có kiểm thử hoàn thành cả ba phần kiểm tra qua
HTTP sau khi xuất bản, ẩn đáp án trước khi trả lời và giữ nguyên lượt làm lại.

## Nghĩa Việt và cách đọc từ vựng N5

`data/n5_vocabulary_vi.json` chứa 674 mục: nghĩa Việt, kana, romaji, hướng
dẫn dùng và một câu ví dụ có dịch. Nguồn ví dụ Tatoeba được giữ ID và tuân
theo thông tin nguồn/giấy phép hiện có. Nghĩa và bản dịch ví dụ được dịch tự
động rồi bổ sung sửa nghĩa các từ đa nghĩa, ví dụ quần, xà phòng, chìa khóa,
nhẹ, thích. Không coi toàn bộ bản dịch tự động là đã được giáo viên duyệt;
trường `translation_status` phân biệt mục biên tập và mục cần rà soát thêm.

```powershell
$env:DATABASE_BACKEND = 'mysql'
api\.venv\Scripts\python.exe -m api.scripts.localize_n5_vocabulary
```

Script chỉ cập nhật nội dung từ vựng, không đổi câu hỏi, đáp án hay lịch sử.
Thẻ từ dùng `vocabulary_note`; phản hồi sau khi nộp bài thêm
`vocabulary_notes`, gồm cách dùng và ví dụ. Khi đọc lại phản hồi cũ, backend
thay dòng nghĩa nguồn tiếng Anh bằng nghĩa Việt mà không sửa bản ghi kết
quả. API câu hỏi chưa trả lời không đưa thêm chú giải có thể lộ đáp án.
Ứng dụng đọc dữ liệu lưu sẵn nên không cần Gemini hoặc dịch mạng khi học N5.

## Chữa từng câu và tổng kết trắc nghiệm từ vựng

Trong một lượt `vocab_test`, gửi từng câu sẽ trả đúng/sai, đáp án và giải
thích của câu đã nộp. App hiện lưu ý dùng từ trước khi chuyển câu. Các
câu chưa nộp vẫn ẩn đáp án. Bài nhận diện chữ kana tiếp tục chữa cuối lượt.

Sau câu cuối, phản hồi trả `round_complete: true`, `stage_result` và
`round_results` để xem điểm, lựa chọn và lời giải từng câu. Có thể đọc lại
qua `GET /curriculum/units/{unit_id}/stages/vocab_test/results` (409 nếu
chưa hoàn thành lượt). Lượt làm lại chỉ gồm câu còn sai; kết quả câu đúng
được giữ. Ngữ pháp, hái sao và ôn tập giữ cách phản hồi hiện có.

## Chặng khởi động bảng chữ cái

```powershell
$env:DATABASE_BACKEND = 'mysql'
api\.venv\Scripts\python.exe -m api.scripts.add_kana_foundation
```

Thêm `intro-kana` trước 25 bài chủ đề, không đánh lại số hay xóa tiến độ.
Bài có 46 chữ Hiragana, 46 chữ Katakana, âm đục/bán đục, âm ghép, âm ngắt,
trường âm và cách đọc trợ từ. Chỉ có hai bước: xem bảng và 20 câu nhận diện
(mỗi hàng một câu; không coi là chứng nhận đã thuộc mọi chữ). Người mới cần
hoàn thành chặng này trước Unit 01. Người đã xác nhận kana hoặc đã học thẻ
Unit 01 giữ quyền học tiếp; chặng bảng chữ cái vẫn mở để ôn.

`learning_stages` trong danh sách bài là nguồn xác định số bước cho bản đồ.
Trắc nghiệm nhận diện cũng giấu kết quả đến cuối lượt và giữ câu đúng khi
làm lại. Nội dung kana và đáp án được biên soạn theo quy tắc, không cần AI.

## Bộ dữ liệu N5 cho người mới (v2)

Chạy `python -m learning.build_beginner_generation` trong `dataTraining`.
Bộ mới nằm ở `data/learning/question_generation_n5_beginner_v2`; không ghi
đè bộ cũ đã train. Có 291 mẫu: 258 train, 15 validation, 18 test; 20 mẫu là
nhận diện kana. 536 mẫu cũ bị loại vì độ dài hoặc chữ Hán vượt phạm vi bài
đã học. Giới hạn câu tăng từ 48 ký tự (Unit 1–5) lên 72 (6–15), 100 (16–25).
Đây là quy tắc nội bộ cho người mới, không phải tiêu chuẩn chấm JLPT.

Yêu cầu sinh câu có cấp độ, giai đoạn, từ gợi ý, ngữ pháp được phép và chữ
Hán đã học. Bộ sinh từ chối câu quá dài hoặc có chữ Hán ngoài phạm vi.
Kiểm tra này chưa phát hiện hết từ viết bằng kana, ngữ pháp vượt cấp hay
đáp án mơ hồ; các mẫu vẫn cần rà soát ngôn ngữ. Không tự động thay ngân hàng
đang học bằng nội dung model chưa duyệt.

Gói Colab: `exports/n5-beginner-v2-training.zip`, notebook
`exports/train-n5-beginner-v2-drive.ipynb`. Dùng cửa sổ 4096 token và lưu
checkpoint riêng theo fingerprint; không resume adapter bộ cũ. Trạng thái
bộ này là `training_completed: false` cho đến khi lượt GPU thực sự hoàn tất.

## Furigana theo cấp độ bài học

N5 và N4 hiển thị cách đọc trên chữ Hán. N3 chỉ chú âm từ có cấp độ N3;
từ N5/N4 không còn furigana. Cấp độ của cả từ quyết định cách hiển thị,
không suy ra cấp độ từ từng chữ Hán. Không tự mở bài N3/N4 đang biên soạn.

`services/furigana.py` dùng Janome có sẵn và từ vựng trong gói dữ liệu cục bộ
để gắn cách đọc, không gọi Gemini hay dịch vụ bên ngoài. Cùng một từ ở nhiều
cấp độ/cách đọc dùng khóa từ + cách đọc; ví dụ 今日（きょう, N5） và
今日（こんにち, N3）. Dạng biến đổi dùng từ gốc, tránh nhận nhầm 読みます
(động từ 読む, N5) thành danh từ 読み (N3). Kana đi kèm chữ Hán được giữ
trên dòng chính: 食べる có cách đọc た trên 食, không đặt cả たべる trên 食.

API thêm `furigana: {course_level, texts}` vào nội dung công khai, câu hỏi,
phản hồi, kết quả, bài ôn và lịch sử lỗi. Chỉ tạo chú âm từ phần dữ liệu đã
được phép hiển thị; không đọc đáp án/giải thích riêng để tạo chú âm cho câu
chưa nộp. Trắc nghiệm từ vựng trả lời giải riêng cho từng câu đã nộp.

Flutter hiển thị kana nhỏ phía trên từ trong thẻ, ví dụ, câu hỏi, phương án
và chữa bài; N3 không hiện thêm dòng đọc kana của cả câu ví dụ. Từ chưa xác
định được cấp độ sẽ không bị tự gắn N3. Cách đọc không xác định được giữ
nguyên chữ, không đoán. Một số tên riêng/từ đa nghĩa vẫn có thể cần biên tập
cách đọc; thẻ từ ưu tiên cách đọc được ghi rõ trong chính dữ liệu thẻ.
