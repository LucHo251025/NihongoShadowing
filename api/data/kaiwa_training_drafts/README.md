# Bộ mẫu bổ sung N4–N2

`review_worklist.csv` liệt kê từng mẫu, đáp án và nguồn để người có chuyên môn
rà soát. Tất cả bắt đầu với trạng thái `pending`; sửa bảng không tự duyệt hoặc
đưa câu hỏi vào ứng dụng.

Bộ này bổ sung mẫu dạy theo ngữ cảnh cho sáu chủ đề khởi đầu mỗi cấp:
từ vựng, ngữ pháp và câu đáp kaiwa có gợi ý tiếng Việt. N4 kế thừa nội
dung từ `n4_kaiwa_lessons.json`; N3 và N2 lấy hạt giống từ
`n3_n2_kaiwa_training_seeds.json`, đối chiếu ID từ vựng và ngữ pháp với
`curriculum_dataset.zip`. Hướng dẫn độ khó là yêu cầu biên soạn, không phải
bằng chứng câu đã đúng trình độ hoặc chỉ có một đáp án.

`train.jsonl`, `validation.jsonl`, `test.jsonl` là các mẫu hội thoại SFT;
chúng bao gồm cả `generate_question` lẫn `guided_kaiwa`. Chia tập theo unit
trong từng cấp. Đây là bộ khởi đầu nhỏ, không phải đầy đủ giáo trình N4–N2,
không phải đề JLPT chính thức và chưa qua giáo viên duyệt. Không tự động
đưa mẫu hoặc đáp án vào bài học. Không khẳng định đã huấn luyện mô hình.

Tạo lại từ thư mục gốc dự án:

```console
python -m api.scripts.build_kaiwa_training_drafts
```

Để train cần GPU, model nền, công cụ và đánh giá riêng. `learning/train.py`
ở thư mục `dataTraining` đọc cấu trúc `messages`, nhưng bộ sinh và bộ nhập
câu hỏi cũ có hợp đồng riêng; không nhập trực tiếp các mẫu này như kết quả
model. Trước khi trộn với dataset khác, phải chia lại theo unit và ID nguồn,
loại trùng giữa các tập, rồi kiểm tra mức độ, tiếng Nhật, bản dịch và một
đáp án đúng bằng người có chuyên môn. Giữ giấy phép và ghi công tại
[`NOTICE.md`](../NOTICE.md) và [`LICENSE`](../LICENSE).

## Bộ kết hợp để thử nghiệm train

`python -m api.scripts.combine_kaiwa_training_drafts` kết hợp bộ nền N4–N2
và mẫu bổ sung vào thư mục `dataTraining/data/learning/kaiwa_n4_n3_n2_combined_v1`.
Script giữ nguyên split của bộ nền, chuyển các mẫu có cùng ID nguồn về cùng
split và bỏ nguyên unit bổ sung nếu mục tiêu nằm ở nhiều split. Các unit bị bỏ
được liệt kê trong manifest. Cách này tránh rò rỉ theo ID nguồn đã biết, không
chứng minh không có câu gần giống hoặc kiến thức trùng giữa các tập.

`python -m api.scripts.package_kaiwa_training` tạo bộ dữ liệu riêng cho N4,
N3, N2 và gói `dataTraining/exports/kaiwa-n4-n3-n2-combined-v1.zip` để dùng
trong môi trường GPU riêng tư. Gói chỉ chứa dữ liệu và mã train, không chứa
adapter đã huấn luyện. Bộ kết hợp có fingerprint khác bộ cũ: không dùng
`resume-from-checkpoint` với checkpoint 110/221 của bộ cũ.
