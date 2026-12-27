# Kế hoạch triển khai YouTube Shadowing

Kế hoạch này theo dõi các task con của YouTube Shadowing. Mã `YT-Rxx` dẫn chiếu sang [yêu cầu nghiệp vụ](req_yt.md). Task Bài học N5/N4 và nội dung Kaiwa do người phụ trách Bài học theo dõi riêng.

## Tiến độ hiện tại

| Mốc | Trạng thái | Đã có trong repo |
| --- | --- | --- |
| **Mốc 1 · Demo phát và lặp** | Đã chạy Demo trên Chrome | Mục YouTube trong Shadowing, nhập link, phát nhúng, chọn đoạn, bốn câu mẫu, tua và lặp câu. |
| **Mốc 2 · Trải nghiệm học** | Đã triển khai và có test | Có giới hạn 10 phút, tô sáng câu, ba chế độ chữ Nhật, bật/tắt dịch có sẵn, tốc độ, số lượt và khoảng nghỉ. Cần nghiệm thu thêm cửa sổ thấp/hẹp và các tình huống gián đoạn. |
| **Mốc 3 · Phụ đề Nhật–Việt** | Đã thử Gemini với video công khai ngoài demo | FastAPI dùng URL YouTube công khai để tạo lời Nhật, bản dịch Việt và mốc từng câu. Người học tải JSON về sửa và tải lại thành phiên bản mới. Luồng SRT/VTT thông thường vẫn dùng được. |
| **Mốc 4 · Kiểm tra và lịch sử** | Đã nghiệm thu trên Chrome với hai tài khoản Firebase thử và mic vật lý | Hai tài khoản lưu và mở lại đúng mốc và phụ đề riêng. Chrome thu và nghe lại bằng mic vật lý. Azure để điểm trống khi không nhận ra lời. Mẫu tiếng Nhật rõ đã được chấm trước đó bằng mic giả lập. |
| **Sổ tay từ vựng** | Đã triển khai | Tra từng từ trong phụ đề, lưu nghĩa và câu nguồn, mở và xóa mục đã lưu theo tài khoản. |

Kết quả kiểm thử và cách chạy được ghi trong [PR #5](https://github.com/LucHo251025/NihongoShadowing/pull/5). [Module YouTube](../flutter_application_1/lib/features/shadowing/youtube) · [Test Flutter](../flutter_application_1/test) · [Fixture](../flutter_application_1/assets/shadowing/youtube_demo.json)

## 1. Đang làm · Chốt UI và nghiệm thu Mốc 1–2

*Phụ trách Flutter · YT-R01, YT-R02*

- [ ] **YT-01.1 · Kiểm tra bố cục đang chỉnh.** Mở màn luyện ở cửa sổ rộng, hẹp và thấp. Kiểm tra vùng video, danh sách câu, cụm điều khiển và thanh cuộn. Chốt bố cục cho màn dán link và màn luyện.
- [ ] **YT-01.2 · Nghiệm thu video và phạm vi luyện.** Thử mở demo, link hợp lệ khác, link sai và video bị chặn nhúng. Kiểm tra đầu/cuối không trùng nhau, không vượt thời lượng video và đoạn luyện không vượt 10 phút.
- [ ] **YT-01.3 · Nghiệm thu thao tác theo câu.** Kiểm tra bấm câu, tô sáng và chế độ hiển thị. Chọn ba lượt ở cả 0.75× và 1×, kiểm tra số lượt thực tế và khoảng nghỉ. Thử đổi câu liên tục, buffering và rời màn khi đang nghỉ.
- [ ] **YT-01.4 · Ghi kết quả kiểm thử.** Chạy lại test YouTube hiện có. Ghi kết quả thực tế trên Chrome và các lỗi còn lại theo hướng dẫn nhóm trước khi chốt mốc.

Chạy Flutter từ `flutter_application_1` sau khi đã cài dependency.

```powershell
flutter run -d chrome --web-port 8081 --no-pub
```

## 2. Tạo và chỉnh phụ đề cho video YouTube

*Phụ trách Flutter và API · YT-R03*

Flutter gửi multipart đến `POST /youtube/transcript` với `video_id`, `start_ms`, `end_ms` và `file` SRT/VTT UTF-8 tối đa 512 KiB. API giữ mốc gốc và báo khi các câu chồng nhau. Player giới hạn phát trong đoạn đã xác nhận. Sau khi đổi đoạn, người học xác nhận đoạn mới rồi tải lại file. Bản này tạo furigana trên máy chủ và để trống trường bản dịch Việt.

Luồng **Tạo phụ đề Nhật–Việt** gửi JSON gồm `video_id`, `start_ms` và `end_ms` đến `POST /youtube/transcript/generate` bằng Firebase ID token. Cấu hình `GEMINI_API_KEY` trong `api/.env` rồi khởi động lại FastAPI. Có thể đặt `GEMINI_YOUTUBE_MODEL` nếu cần dùng model video khác. API gửi URL video công khai trực tiếp cho Gemini và chỉ lưu dữ liệu phụ đề. Người học cần đối chiếu lời Nhật và mốc vì kết quả nhận dạng có thể sai lệch.

`GET /youtube/transcript/current` dùng cùng ba trường ở query để mở bản mới nhất cho đoạn đã xác nhận. File JSON tải xuống giữ thông tin video, đoạn và phiên bản. Người học sửa `start_ms`, `end_ms`, `text_ja` và `translation_vi` bên trong `cues`, rồi tải lên `POST /youtube/transcript/revisions`. API chỉ lưu bản sửa dựa trên phiên bản mới nhất của cùng tài khoản. Lượt chấm cũ vẫn mở bản đã dùng lúc chấm.

Nếu nhóm dùng chung một FastAPI để kiểm thử, chỉ môi trường máy chủ cần giữ khóa Gemini và cấu hình Azure Speech. Flutter của nhóm trỏ về URL của máy chủ đó. Bản Web chạy cục bộ hiện mặc định gọi `127.0.0.1:8000`.

Đã thử Gemini thật với đoạn 00:10–00:45 của video YouTube công khai ngoài demo. Gemini trả về 10 câu có lời Nhật và bản dịch Việt, mọi mốc nằm trong đoạn đã chọn. Bộ test FastAPI kiểm tra tải bản đã sửa, mở lại phiên bản mới nhất và giữ phiên bản cũ cho lịch sử.

- [ ] **YT-02.1 · Chốt hợp đồng API.** Thống nhất cách gửi `video_id`, khoảng luyện và file, giới hạn file, JSON trả về, lỗi có thể hiển thị và cách phân biệt nguồn mẫu với nguồn tải lên.
- [ ] **YT-02.2 · Xử lý file trong FastAPI.** Đọc SRT/VTT, xác thực mốc, giữ thời gian theo video, bổ sung furigana và dịch Việt. Báo cue lỗi hoặc chồng thời gian, xử lý trường hợp đoạn không có lời thoại.
- [ ] **YT-02.3 · Nối Flutter.** Thêm chọn file và trạng thái tải, lỗi, thiếu phụ đề. Đưa `cues` từ API vào cùng luồng hiển thị, tua và lặp đang dùng cho fixture.
- [ ] **YT-02.4 · Nghiệm thu với video khác.** Kiểm tra file hợp lệ, mốc sai và cue chồng nhau. Với file hợp lệ, bấm câu và đối chiếu thời điểm phát với video thật.

## 3. Ghi âm, nghe lại, chấm và lịch sử

*Phụ trách Flutter và API · YT-R04, YT-R05*

- [ ] **YT-03.1 · Ghi âm kiểm tra.** Thay hộp thoại xem trước bằng luồng xin quyền mic → phát đoạn ở 1× một lượt → dừng thu → nghe lại. Dùng lại phần ghi âm hiện có khi phù hợp. Thử mic bị từ chối, thu rỗng, rời màn, và nguy cơ mic thu lẫn tiếng video khi phát loa.
- [ ] **YT-03.2 · Xác thực dữ liệu cá nhân.** Flutter gửi Firebase ID token. API xác minh và lấy UID từ token trước khi đọc hoặc ghi lịch sử, transcript riêng tư và bản thu lưu phía máy chủ. Kiểm tra bằng hai tài khoản và khi thiếu token hoặc token hết hạn.
- [ ] **YT-03.3 · Nối kết quả chấm thật.** Flutter gửi WAV, lời thoại, mốc đoạn và phiên bản phụ đề nếu có đến `POST /youtube/check/score`. FastAPI dùng Azure Speech tiếng Nhật để nhận dạng và tính mức khớp lời đọc. Cấu hình `AZURE_SPEECH_KEY` và `AZURE_SPEECH_REGION` ở máy chủ để nghiệm thu với dịch vụ thật. Khi nhận dạng thất bại, kết quả trả về có điểm rỗng.
- [x] **YT-03.4 · Lưu và mở lại lịch sử.** Mỗi lượt gửi **Chấm bài** của người đã đăng nhập lưu video, tiêu đề, mốc đoạn tới mili giây, phiên bản phụ đề nếu có và điểm FastAPI trả về. Máy chủ xác minh Firebase ID token trước khi ghi và đọc lịch sử. Khi chấm lỗi, lịch sử vẫn lưu lượt với điểm trống. Bấm lịch sử để mở lại video tại đầu đoạn và lấy bản phụ đề riêng tư theo mã phiên bản đã dùng. Lượt tạo trước khi lưu nội dung phụ đề có thể cần tải lại file.

Nghiệm thu trên Chrome ở chiều rộng 508 px. Tài khoản A lưu và mở lại đoạn 00:24–00:36 với SRT đã tải. Tài khoản B lưu và mở lại đoạn 00:28–00:34 với bản phụ đề riêng. API từ chối đọc phụ đề qua mã lượt của tài khoản khác. Sau khi sửa, nút phát nhúng kết thúc lượt tại ranh giới đoạn đã lưu và các nút kiểm tra tự xuống dòng trong cửa sổ hẹp.

## 4. Sổ tay và các phần mở rộng

- [x] **YT-04.1 · Lưu từ khi đang luyện** · YT-R06. Bấm **Tra từ trong câu**, chọn một từ rồi bấm **Lưu vào sổ tay** cạnh nghĩa phù hợp. Mở **Sổ tay từ vựng** trong tab YouTube để xem hoặc xóa. FastAPI xác thực bằng Firebase ID token và giữ một mục cho mỗi từ trên mỗi tài khoản. Mục lưu chứa cách đọc, nghĩa, câu nguồn, bản dịch nếu có, video và mốc đầu câu.
- [ ] **YT-04.2 · Sửa transcript thủ công** · YT-R03. Có tải JSON để sửa mốc, lời Nhật và bản dịch Việt, sau đó lưu phiên bản mới. Furigana được tạo lại từ lời Nhật. Sửa tay cách đọc trong app là phần mở rộng.
- [ ] **YT-04.3 · Thử nhận dạng từ audio được phép** · YT-R03. Thử `faster-whisper` trên file người dùng được quyền cung cấp, chia nguồn dài theo đoạn và đánh giá chất lượng lời thoại cùng mốc câu trước khi đưa vào luồng chính.

Đã kiểm tra YT-R06 trên Chrome với hai tài khoản Firebase thử. Tài khoản A tra từ trong câu mẫu, lưu đúng nghĩa và câu nguồn, thử lưu trùng, mở lại danh sách rồi xóa. Tài khoản B mở sổ tay ở chiều rộng 508 px và không thấy mục của A. FastAPI cũng trả 404 khi B gửi yêu cầu xóa mục của A.

## Phối hợp khi triển khai

- Flutter owner phụ trách UI, điều khiển phát, phụ đề và luồng mic. API owner phụ trách xử lý phụ đề, xác thực, chấm, lịch sử và lưu từ. Chốt API contract trước khi nối hai bên.
- Ưu tiên mở rộng module YouTube và dùng lại `FuriganaText`, `ShadowingSentenceModel`, phần ghi âm và tra từ điển khi phù hợp. Nếu cần sửa file cũ ngoài module, nêu file và lý do để xác nhận với người phụ trách trước khi code.
- Mỗi PR tập trung vào một mục tiêu. Ghi rõ mã task, cách kiểm tra và kết quả chạy thực tế để nhóm theo dõi. [Quy tắc đóng góp của nhóm](../CONTRIBUTING.md)
