# Sitecam V8.1 — Hướng dẫn sao lưu và kiểm thử

**Bản thử nghiệm Android, chưa xác nhận APK và thiết bị thật.** Không xóa dữ liệu ứng dụng đang dùng. Dùng cùng package và khóa ký APK để nâng cấp. Bản ZIP sao lưu không mã hóa; chứa ảnh công trường, bản vẽ, ghi chú và liên kết Drive. Chỉ khôi phục bản sao do mình tạo hoặc nguồn tin cậy.

1. Chờ ảnh xử lý xong, thử lại ảnh lỗi. Chờ đồng bộ kết thúc.
2. Mở Camera > biểu tượng cài đặt > Sao lưu & dung lượng > Tạo bản sao lưu ZIP. Chọn thư mục Downloads, thiết bị lưu trữ hoặc nhà cung cấp tài liệu Android hỗ trợ đọc lại file. Chờ thông báo xác minh thành công. Nếu ghi lỗi, file đích có thể chưa hoàn chỉnh; không sử dụng.
3. Chọn Kiểm tra bản sao lưu, mở file vừa tạo. SHA-256 kiểm tra tính toàn vẹn, không phải chữ ký xác thực.
4. Sao chép ZIP tới một thiết bị Android thử nghiệm có Sitecam V8.1 và chưa có công trình, ảnh, bản vẽ hoặc logo riêng. Không xóa dữ liệu máy đang thi công. Chọn Khôi phục từ bản sao lưu, xác nhận và chọn ZIP.
5. Sau thông báo chuẩn bị xong, đóng ứng dụng; vào Cài đặt Android > Ứng dụng > Sitecam Flutter > Buộc dừng (Force stop), sau đó mở lại. Không chọn Xóa dữ liệu. Kiểm tra dự án, ảnh, ghim, tọa độ, logo và mẫu dấu. Ảnh phục hồi có trong Sitecam; không tự đưa vào thư viện ảnh hệ thống.
6. Drive không tự kết nối sau khôi phục. Kiểm tra dữ liệu trên Drive và bản nội bộ, đăng nhập rồi đồng bộ thủ công trên công trình thử trước. Khi thiếu lịch sử gộp, hệ thống có thể báo xung đột; không ghi đè tùy tiện.
7. Nếu khởi động báo lỗi phục hồi, không xóa dữ liệu; giữ lại ZIP, chụp màn hình lỗi. Nhật ký phục hồi được giữ để thử lại.

## Kiểm thử cần thực hiện
| Thử nghiệm | Tiêu chí đạt |
|---|---|
| Nâng cấp V8.0 lên V8.1 | Dữ liệu và camera vẫn hoạt động |
| Sao lưu công trình nhiều trang, ảnh trước/sau | File ZIP xác minh thành công; số file hợp lý |
| Xác minh file bị chỉnh sửa hoặc thiếu byte | Báo lỗi, không áp dụng |
| Khôi phục trên máy có dữ liệu | Từ chối, không thay đổi dữ liệu |
| Khôi phục trên máy trống | Hiển thị đủ bản vẽ, ghim, ảnh, mẫu dấu |
| Đóng đột ngột trong lúc chuẩn bị / mở lại | Không tự thay thế dữ liệu hiện hữu |
| Dọn bộ nhớ đệm | Giảm dung lượng ảnh thu nhỏ; ảnh gốc vẫn mở |
| Kiểm tra camera và Drive sau nâng cấp | Không đổi giao thức; đối chiếu dữ liệu trước đồng bộ |
| Dung lượng không đủ | Báo lỗi; không xóa ảnh gốc |

Giới hạn: 8 GiB dữ liệu giải nén, 60.000 mục, cần thêm dung lượng tạm. File backup chứa dữ liệu nội bộ đã hoàn tất, không chứa ảnh chỉ có ở thư viện hệ thống, báo cáo đã xuất, token đăng nhập hay cache. Chưa tự sao lưu định kỳ. Không khôi phục đè hoặc gộp dữ liệu. Chỉ Android.
