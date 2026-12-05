# Sitecam Flutter V7.4 — Fast Capture + Local Workspace (Android pilot)

Cập nhật từ V7.3 đã biên dịch trên Mi 10. Không thay thế bản Sitecam Web V6.9.2 đang sử dụng. Đây là mã nguồn, chưa phải APK đã kiểm thử.

## Cập nhật
Giải nén vào thư mục riêng, tải toàn bộ nội dung lên root của repo Sitecameflutter, gồm lib, scripts, assets, pubspec.yaml, setup. Không tải file ZIP nguyên. Giữ workflow build.yml đang hoạt động. Mở Actions, tải APK mới từ artifact Android nếu build thành công. Nếu báo khác chữ ký, không gỡ app chứa dữ liệu quan trọng trước khi sao lưu.

## Android V7.4
- Giao diện tham chiếu camera_ui.css và index.html bản V6.9.2: nền trắng, nút chụp tròn viền đen, công trình phía trên, nút bản vẽ/ảnh hai bên nút chụp, cụm zoom cạnh khung hình. Chẩn đoán và Camera1/system camera đưa vào menu.
- Xử lý nhanh: lấy ảnh từ Camera2, sao chép ảnh gốc và thông tin chụp vào filesDir/sitecam_jobs, sau đó thả nút chụp. Kotlin chạy worker tuần tự riêng để xoay theo EXIF, crop 4:3, resize tối đa cạnh dài 2560px, đóng dấu bằng Canvas, mã hóa JPEG quality 90, lưu thư viện Android 10+ (Pictures/Sitecam). Giữ ảnh gốc và ảnh JPEG nội bộ. Hàng đợi tối đa 20 ảnh chưa xử lý, có thể xem lỗi/thử lại; tự tiếp tục job pending khi mở lại ứng dụng. Không bảo đảm chạy sau khi hệ điều hành giết tiến trình. Độ trễ còn phụ thuộc camera, ánh sáng và tốc độ bộ nhớ; chưa đo trên Mi 10.
- Android 7–9: ảnh xử lý được lưu nội bộ; chưa triển khai lưu tự động thư viện bằng MediaStore legacy. iOS/Web vẫn dùng quy trình xử lý ảnh V7.3, không có workspace native.
- Công trình: thêm, đổi tên, chọn công trình; nhập PDF nhiều trang hoặc ảnh từ Android file picker; lưu file nội bộ (tối đa 100 MB/file), chuyển trang PDF, pan/zoom, thêm ghim qua nút + hoặc giữ lâu, ghi chú, tổ đội, lọc tổ đội, đặt trạng thái cải thiện (đỏ/xanh), chụp ảnh lỗi/ảnh cải thiện và xem danh sách ảnh tại ghim.
- PDF báo cáo cơ bản Android 10+: ảnh hoặc ghi chú theo ghim, 1 mục/trang, tối đa 100 mục, lưu Download/Sitecam. Chưa có mặt bằng ghép vào dấu ảnh, chưa đúng mẫu báo cáo cũ, chưa in Wi-Fi. PDF bản vẽ được raster hóa tối đa 2400 px/cạnh khi hiển thị, không phải vector viewer độ phân giải động.
- Cài đặt > Thông tin đăng ký Xiaomi: đọc package và SHA-256 của APK đang cài. SDK Xiaomi chưa có; không tạo zoom 0.6x giả. Camera1/Camera2 trên Mi 10 thử nghiệm chỉ công khai ID 0/1. Xem setup/HUONG_DAN_XIAOMI.md và XIAOMI_APPLICATION_ZH.txt để xin quyền; setup/build-signed.yml là workflow tùy chọn cần cấu hình bí mật khóa ký trước.

## Dữ liệu và giới hạn
- Dữ liệu workspace native là định dạng mới, chỉ trong app. Không tự đồng bộ, không đọc/ghi/xóa file Drive V6.9.2; không nhập được gói bàn giao. Không gỡ app khi có dữ liệu chưa sao lưu. Hãy dùng Vercel bản cũ cho công trình đang chạy.
- Chưa chuyển toàn bộ: OAuth Google, Drive hai chiều/đồng bộ từng bản vẽ và toàn công trình, 3 bản sao lưu, DXF, dấu bản vẽ, tùy biến watermark nâng cao, GPS, xuất ảnh báo cáo, in Wi-Fi, đa ngôn ngữ. Chưa có sao lưu toàn workspace hoặc quản lý dung lượng/xóa ảnh trong app. Không sử dụng phiên bản này làm nơi lưu duy nhất.
- Chưa chạy Flutter analyze, Gradle build, Android device test hoặc đo thời gian chụp. Chỉ kiểm tra Python AST, cặp dấu ngoặc mã nguồn và cấu trúc ZIP. Nếu build lỗi gửi đúng bước đỏ và log lỗi đầu tiên.

## Kiểm thử bắt buộc
1. Cài APK (ưu tiên thiết bị thử nghiệm); mở camera 1x; chụp ngang, dọc, che ống kính; so sánh hình preview và ảnh đóng dấu; chụp 10 ảnh liên tiếp, đối chiếu STT, thời gian, thư viện và hàng đợi. Đổi công trình khi ảnh cũ còn xử lý để kiểm tra snapshot metadata. Đóng/mở app khi job pending.
2. Tạo 2 công trình, nhập PDF 3 trang, thêm ghim cùng vị trí ở trang 1 và 2; kiểm tra zoom và vị trí; chụp lỗi, cải thiện, đánh dấu xanh, lọc tổ đội; khởi động lại và xem ảnh. Xuất PDF thử và kiểm tra ảnh/ghi chú.
3. Không kết nối thư mục Drive sản xuất. Đăng ký Xiaomi bằng chứng chỉ cố định, không dùng debug certificate thay đổi giữa các lần build.
