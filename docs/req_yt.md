# Yêu cầu nghiệp vụ YouTube Shadowing

## Mục tiêu và phạm vi

Người học mở tab **Shadowing → YouTube**, dán link, chọn đoạn và luyện nói theo từng câu. Khi hoàn tất, người học có thể thu âm một lượt kiểm tra, nghe lại và xem kết quả nếu hệ thống chấm được. [Kế hoạch triển khai và tiến độ](task_yt.md)

| Đầu việc | Phạm vi |
| --- | --- |
| **YouTube Shadowing** | Video nhúng, đoạn luyện, phụ đề, thao tác luyện theo câu, kiểm tra, lịch sử và thao tác lưu từ ngay trong màn luyện. Nội dung được xác định theo `video_id` và transcript. |
| **Bài học N5/N4** | Lộ trình và nội dung theo `lesson_id`, bao gồm Kaiwa nếu bài có hội thoại. Phần này do người phụ trách Bài học quản lý. YouTube Shadowing có thể hoạt động độc lập với dữ liệu Kaiwa. |

## YT-R01 · Mở video và chọn đoạn luyện

- Dán link YouTube hợp lệ để mở video nhúng. Có lối mở video mẫu với bốn câu để trải nghiệm ngay.
- Khi video không phát được, hiển thị lý do nếu player xác định được, chẳng hạn video riêng tư, bị gỡ hoặc bị chặn nhúng. Người học có thể nhập link khác.
- Mốc bắt đầu phải nhỏ hơn mốc kết thúc, nằm trong thời lượng video và tạo đoạn dài tối đa **10 phút**. Giới hạn thời lượng của video nguồn là thiết lập riêng. Nếu cần áp giới hạn video nguồn, nhóm chốt giá trị theo khả năng xử lý của backend.

## YT-R02 · Luyện theo câu và hiển thị lời thoại

- Bấm một câu để tua đến đầu câu và phát. Tô sáng câu theo vị trí phát. Khi tắt lặp, phát tiếp đến hết đoạn luyện. Khi bật lặp câu, đến cuối câu thì quay lại đầu câu cho đến khi đủ số lượt.
- Cho chọn **2, 3 hoặc 5 lượt tổng cộng**, tính cả lượt đầu. Cho bật khoảng nghỉ để nói theo giữa các lượt. Đổi câu, đổi đoạn hoặc rời màn phải hủy vòng lặp và khoảng nghỉ cũ. Buffering không được tính là một lượt phát.
- Hỗ trợ **0.75× và 1×** theo tốc độ player khả dụng, hiển thị tốc độ thực tế. Dùng vị trí phát của player để xử lý cuối câu. Khi tua có sai lệch theo keyframe, kiểm tra trên Chrome trước khi điều chỉnh khoảng đệm.
- Cho chọn **chữ Nhật gốc**, **furigana trên kanji** hoặc **chỉ kana**. Bản dịch tiếng Việt có công tắc riêng.
- Màn mở video làm rõ cách dán link và chọn đoạn. Màn luyện ưu tiên video, câu đang phát và nút lặp. Kiểm tra bố cục rộng, hẹp và thấp để player, danh sách câu và điều khiển đều truy cập được.

## YT-R03 · Nhập và xử lý phụ đề

- Bản demo đọc transcript đi kèm đúng video mẫu. Với video khác, hỗ trợ tải SRT/VTT do người dùng cung cấp. Khi thiếu phụ đề, hiển thị hướng dẫn tải file. Nguồn phụ đề tự động chỉ dùng khi ứng dụng được quyền truy cập.
- FastAPI kiểm tra file, mốc thời gian và mức giao với đoạn luyện. Lỗi mốc phải chỉ ra cue cần sửa. Với cue chồng nhau, giữ mốc nguồn và báo để người dùng rà lại. Nếu khoảng luyện không có cue, thông báo để người dùng đổi đoạn hoặc file.
- Phản hồi dùng đơn vị mili giây và giữ cấu trúc chung với dữ liệu demo. Mỗi kết quả gồm `video_id`, `range.start_ms`, `range.end_ms`, metadata `transcript` và danh sách `cues`. Metadata gồm `id`, `revision`, `source`, `language`, `review_status`. Mỗi cue gồm `id`, mốc đầu/cuối theo video gốc, `text_ja`, `tokens` với cách đọc nếu có và `translation_vi`.
- Khi triển khai chỉnh mốc, cách đọc hoặc bản dịch, lưu bản sửa thành phiên bản có thể truy xuất để lịch sử và kết quả vẫn gắn với đúng nội dung đã luyện. Transcript riêng tư tuân theo quyền của tài khoản sở hữu.
- Hợp đồng endpoint, giới hạn file và mã lỗi do Flutter owner và API owner chốt trước khi tích hợp. Với nguồn dài đủ điều kiện xử lý tự động, xử lý theo từng đoạn trong giai đoạn nâng cao.

## YT-R04 · Ghi âm và chấm điểm

- Bật **Kiểm tra** khi đã có đoạn hợp lệ và lời thoại dùng để đối chiếu. Sau khi cấp quyền mic, phát đoạn đó đúng một lượt ở **1×**, thu mic trong lúc phát, dừng thu ở cuối đoạn và cho người học nghe lại.
- Chấm từ bản thu thực tế và script đúng với đoạn cùng phiên bản transcript đã dùng. Nếu chỉ đánh giá được mức khớp lời đọc, hiển thị đúng chỉ số đó. Điểm phát âm hoặc ngữ điệu cần phép đo tương ứng.
- Khi bản thu rỗng, mic bị từ chối, không nhận diện được lời nói hoặc dịch vụ chấm báo lỗi, hiển thị nguyên nhân có thể xác định được và để trống điểm. Người học có thể thử lại. Nếu không có kết quả đo hợp lệ, không lưu điểm vào lịch sử.

## YT-R05 · Lịch sử cá nhân

- Lịch sử cho phép mở lại đoạn đã lưu theo video, mốc đầu/cuối và phiên bản transcript. Hiển thị kết quả chấm khi có điểm hợp lệ. Bản thu lưu ở máy chủ, nếu được triển khai, cũng thuộc quyền truy cập của người tạo.
- FastAPI xác minh Firebase ID token và dùng UID từ token để kiểm tra quyền khi đọc hoặc ghi dữ liệu cá nhân. Kiểm tra bằng hai tài khoản, gồm mở trực tiếp mục lịch sử hoặc bản thu của tài khoản khác. [Firebase Verify ID Tokens](https://firebase.google.com/docs/auth/admin/verify-id-tokens)

## YT-R06 · Lưu từ trong lúc luyện

- Người học chọn từ trong câu, tra nghĩa và bấm **Lưu vào sổ tay**. Lưu từ, cách đọc, nghĩa và ngữ cảnh nguồn. Một thao tác lưu lặp lại cho cùng từ trên cùng tài khoản không tạo mục trùng.
- Bản đầu hỗ trợ xem và xóa mục đã lưu. Phân quyền dùng cùng cơ chế với lịch sử. Các tính năng ôn từ mở rộng được theo dõi riêng.

## Sau bản đầu

Tự nhận dạng lời thoại từ nguồn âm thanh ứng dụng được phép xử lý, chẳng hạn một file người dùng được quyền cung cấp. Có thể đánh giá `faster-whisper` để tạo mốc thời gian, sau đó cho rà lại bản nhận dạng. Link YouTube tự nó chỉ là đầu vào để mở video nhúng. Với API tải phụ đề chính thức, quyền chỉnh sửa video là điều kiện truy cập. [YouTube Captions API](https://developers.google.com/youtube/v3/docs/captions/download)
