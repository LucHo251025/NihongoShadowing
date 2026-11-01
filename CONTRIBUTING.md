# Cách đóng góp cho NihongoShadowing

Trước khi bắt đầu, xem [bảng phân công](docs/PhanCong_NihongoShadowing.xlsx), [PROJECT_MAP](docs/PROJECT_MAP.md) và [RUN_GUIDE](docs/RUN_GUIDE.md). Mỗi nhánh và pull request chỉ giải quyết một mục tiêu chính; không làm trực tiếp trên `main`.

## Phân vùng sở hữu

| Thành viên | Khu vực chính | Quy tắc bàn giao |
|---|---|---|
| Hồ Thanh Lực | Điều phối, `docs/PROJECT_MAP.md`, `docs/RUN_GUIDE.md`, tích hợp và review bảo mật/schema | Là editor duy nhất của Project Map. Không cùng sửa implementation API/Flutter đang có owner. |
| Hà Thị Minh Huyền | Toàn bộ `api/**`: router, CRUD, model, schema, database và migration | Chốt URL, header, response và mã lỗi với Flutter owner trước khi đổi contract. |
| Trà Anh Thơ | `flutter_application_1/lib/**` và cấu hình Android/Web liên quan | Không sửa `api/**`; gửi ghi chú chạy Flutter cho Hồ để cập nhật tài liệu. |

Bảng phân công chi tiết là nguồn có thẩm quyền nếu vai trò hoặc thứ tự ở đây và workbook khác nhau.

## Trước khi sửa

```powershell
git status --short --branch
git branch --show-current
git switch main
git pull origin main
git switch -c feature/ten-task
```

Dùng tiền tố nhánh phù hợp: `feature/`, `fix/`, `docs/`, `refactor/`, `test/`, `chore/`. Tên nhánh ngắn, chữ thường, không dấu, cách từ bằng dấu gạch ngang. Ví dụ theo workbook: `feature/auth-client-1.1`, `feature/api-scoring-2.1-2.3`, `docs/project-map`.

Trước khi đổi nhánh hoặc sửa file, xem trạng thái Git. Nếu có thay đổi chưa commit, xác định chủ sở hữu và mục tiêu trước; không ghi đè, xóa hoặc hoàn nguyên thay đổi của người khác.

## Ranh giới giảm xung đột

- Một người sửa chính mỗi file trong một thời điểm. Không mở hai PR cùng chỉnh một file nhạy cảm.
- Backend owner sửa `api/**`; Flutter owner sửa `flutter_application_1/**`. Làm song song giữa hai thư mục được khi hai bên đã chốt API contract.
- Chỉ Hồ sửa `docs/PROJECT_MAP.md`; thành viên khác gửi sơ đồ hoặc thông tin khu vực của mình để Hồ cập nhật.
- Gom `api/routers/evaluation.py` cho nhóm 2.1–2.2 trong một nhánh; làm các thay đổi tiến độ 2.3/3.x tuần tự theo workbook.
- Gom `app_http_client.dart` cho 1.1/6.2 trong cùng nhánh; gom `api_config.dart` và Android network config cho 6.1/6.3.
- Nếu bắt buộc sửa file của owner khác, chốt người sửa và thứ tự PR trước. PR đầu merge xong rồi mới cập nhật nhánh phụ thuộc.
- Không định dạng lại toàn dự án, đổi tên hoặc di chuyển file nếu task không yêu cầu.

## Commit và pull request

Commit nhỏ, mô tả một thay đổi:

```text
feat: add shadowing history
fix: handle Android API connection errors
docs: add local run guide
```

Trước khi commit, xem `git status` và `git diff`; chỉ stage file thuộc task, không dùng `git add .` nếu chưa kiểm tra danh sách file.

Mỗi PR ghi Task ID, mục tiêu, file đã đổi, API contract nếu có, cách kiểm tra và phần còn thiếu. Gắn reviewer theo workbook; reviewer nhận xét, owner cập nhật code. Chỉ merge sau review và checks cần thiết; ưu tiên Squash and merge. Không force push lên `main`.

## Bí mật và dữ liệu

- Không commit `.env`, API key, token, Firebase service account, database cá nhân hoặc dữ liệu người dùng.
- Dùng `api/.env.example` làm danh sách biến cấu hình; giá trị bí mật chỉ lưu trong `api/.env` cục bộ. Kiểm tra `git status` trước khi push.
- Nếu key bị lộ, thu hồi/thay key và báo chủ project; xóa khỏi commit mới không làm key cũ an toàn trở lại.
- Không đưa cache, build output hoặc file IDE cá nhân vào Git nếu `.gitignore` đã loại chúng.

## Hoàn tất task

Sau khi merge, cập nhật trạng thái và link PR ở đúng dòng/task trong workbook. Ghi kết quả kiểm tra thật trong tab `Checklist kiểm thử`; không đánh dấu đạt nếu chưa chạy.
