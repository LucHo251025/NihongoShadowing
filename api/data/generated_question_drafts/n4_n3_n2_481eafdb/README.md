# Câu hỏi nháp N4, N3, N2

Thư mục này lưu 24 câu hỏi do mô hình sinh từ lượt huấn luyện hoàn tất 221 bước, mỗi cấp có 8 câu. `questions.jsonl` chứa cả đáp án: chỉ dùng ở backend, không phục vụ trực tiếp cho trình duyệt.

Các câu đã được kiểm tra tự động về cấu trúc và nguồn dữ liệu, nhưng **chưa được duyệt tiếng Nhật, bản dịch, độ khó hoặc đáp án**. Không đưa các câu vào lộ trình chính thức trước khi được duyệt. Báo cáo huấn luyện chỉ đo loss trên dữ liệu mẫu, không chứng minh khả năng giao tiếp hoặc chất lượng sư phạm.

`generation_run.json`, `training_report.json`, `source_manifest.json`, `NOTICE.md` và `LICENSE` ghi lại nguồn gốc của lượt chạy. Lượt này dùng bộ dữ liệu cũ có fingerprint bắt đầu bằng `481eafdb`, không phải kết quả của lượt huấn luyện riêng đang chờ GPU cho từng cấp. Tệp trọng số không được đưa vào thư mục mã nguồn này.

Các câu của lượt này đã được nhập vào cơ sở dữ liệu cấu hình tại thời điểm chạy với trạng thái `generated_draft` và `pending_language_review`. File ở đây là bản lưu phục vụ kiểm tra; việc thêm file không tự động nhập hoặc xuất bản dữ liệu trên các môi trường khác.
