# Sitecam Flutter V7.6 – Giao diện Sitecam cũ (Android)

## Cập nhật V7.6
- Đối chiếu sáu ảnh người dùng và mã nguồn Sitecam Web V6.9.2. Dùng lại biểu tượng SVG mặt bằng và Drive (chuyển thành PNG) của bản Web. Camera khung 3:4 / 4:3, nút chụp tròn, nền trắng dưới, dấu tên công trình dải xanh, logo trái, khu vực, người giám sát, ngày giờ và STT đỏ góc trên. Chạm dấu để sửa. Nút chẩn đoán và camera máy vẫn ở menu công cụ.
- Android JPEG đóng dấu theo kiểu mới trên worker cũ; không thêm việc render vào thao tác chụp. Mặt bằng vẫn được ghép trong ảnh xuất khi chụp từ ghim. Preview chưa hiển thị thumbnail mặt bằng. iOS/Web chưa đồng nhất dấu xuất.
- Mặt bằng & ghim ảnh: một màn hình, chọn công trình và bản vẽ, thanh công cụ gọn màu xanh, nền bản vẽ xanh đậm, ghim tròn có số, phân trang và lọc tổ đội. Ghi nhớ trang và bản vẽ đã mở. Nút tia sét đặt lại khung hình (không phải hai chế độ render như Web).
- Google Drive: màn hình kết nối / kiểm tra / mở thư mục, quản lý tên và link dự án, nút Hoàn tất. Kiểm tra link chỉ dùng API đọc thông tin; giữ quy tắc mỗi công trình một thư mục riêng, không đổi link đã liên kết, không xóa các bản vẽ/công trình có dữ liệu hoặc đã đồng bộ. Chỉ bỏ bản vẽ trống chưa đồng bộ khỏi danh sách; không xóa tệp gốc.
- Giữ các module camera native, báo cáo, DXF, đồng bộ và hàng đợi V7.5. Không đổi package, khóa dữ liệu `workspace74`, tên thư mục `SITECAM_FLUTTER_V75`, schema đồng bộ, hay thiết lập OAuth. Không tự tạo nút 0.6x; vẫn cần quyền Xiaomi.
- Đây là giao diện Flutter tái dựng, không phải bản Web nhúng và chưa bảo đảm khớp từng pixel. Chưa có toàn bộ chức năng, đa ngôn ngữ và kiểu ghim/dấu tùy chỉnh của Web. Chưa biên dịch Flutter/Gradle hoặc kiểm thử điện thoại/Drive. Kiểm tra delimiter, YAML, Python, assets và ZIP chỉ là kiểm tra tĩnh.
- Cập nhật bằng cách giải nén và upload toàn bộ thư mục gốc, giữ workflow hiện có. Nếu chữ ký không khớp, không gỡ ứng dụng đang chứa dữ liệu thật; sao lưu trước.

## Nội dung kế thừa V7.5

## Cập nhật từ V7.4
Giải nén file ZIP và upload nội dung thư mục gốc lên repository Sitecameflutter (lib, scripts, assets, setup, test, pubspec.yaml, README.md). Giữ `.github/workflows/build.yml` đang chạy. Actions sẽ tạo APK debug và Flutter Web như trước; nếu APK khác chữ ký không gỡ app chứa dữ liệu thật. Package và khóa dữ liệu `workspace74` không đổi, các công trình V7.4 được đọc lại nếu nâng cấp cùng chữ ký.

## Đã bổ sung trong mã nguồn Android
- Giữ cơ chế chụp nhanh: Camera2 -> lưu raw vào journal -> mở lại nút chụp -> xử lý JPEG 90% native, giữ ảnh gốc. Không tự tạo nút góc rộng giả; camera siêu rộng Mi 10 vẫn chờ Xiaomi cấp quyền. Đọc SHA-1/SHA-256 APK tại Cài đặt > Thông tin đăng ký Xiaomi.
- Khi chụp từ ghim và bật dấu: lưu ID/trang/toạ độ ghim ngay vào journal, render thumbnail bản vẽ với chấm đỏ và ghép vào JPEG đã đóng dấu. Cache thumbnail gần nhất để giảm xử lý ảnh liên tiếp. Không thêm bước render vào thao tác chụp. Nếu lỗi render, raw vẫn giữ trong hàng đợi, có thể thử lại. Preview camera chưa có thumbnail mặt bằng trực tiếp; ảnh xuất có dấu mặt bằng.
- Báo cáo A4: logo, tên công trình, bản vẽ/trang, sơ đồ định vị, ghi chú, tổ đội, trạng thái, ảnh hiện trạng và cải thiện cạnh nhau, thời gian, số trang. Hỗ trợ nhiều ảnh theo từng ghim, báo cáo toàn công trình hoặc bản vẽ và lọc tổ đội. Xuất PDF và JPEG từng trang tại Download/Sitecam (Android 10+). Tối đa 200 mục/lần. Bố cục mới, chưa khớp hoàn toàn mẫu Sitecam Web; ảnh trước/sau được ghép theo thứ tự thời gian trong từng nhóm, không có mã cặp ảnh riêng.
- In Wi-Fi qua Android Print Framework; chọn máy in và phạm vi trang trong hộp thoại hệ thống. Máy in cần Android Print Service tương thích, không triển khai giao thức in IP trực tiếp.
- Nhập DXF ASCII một trang, hỗ trợ LINE, CIRCLE, ARC, POINT, TEXT, MTEXT cơ bản, LWPOLYLINE/POLYLINE đoạn thẳng. Giới hạn 24 MB, chưa hỗ trợ đầy đủ INSERT/BLOCK, bulge, hatch, spline, DWG/binary DXF, mã hóa chữ CAD cũ. Cảnh báo trên màn hình; kiểm tra bằng PDF gốc nếu dùng nghiệm thu. Render raster, zoom tương tự V7.4.
- Google Sign-In Android; cấu hình Web OAuth client ID, đọc SHA-1; thử phục hồi phiên khi mở app; nút ngắt kết nối. Mỗi công trình có link Drive. Tải PDF/DXF cũ từ thư mục gốc hoặc 01. Bản vẽ, chọn nhiều file, bỏ qua nội dung trùng SHA-256.
- Sync hai chiều Flutter–Flutter theo bản vẽ hoặc toàn công trình; tùy chọn sync khi foreground, polling 30 giây + sau khi xử lý ảnh. Nội dung bất biến kiểm tra SHA-256; gộp thay đổi độc lập dựa trên bản chung; cùng sửa một ghim thì giữ cả hai và báo xung đột. Không hỗ trợ xóa đồng bộ. Current + tối đa ba manifest lịch sử khi đã xác minh, không xóa blob; giữ nhiều hơn khi lỗi hoặc xung đột.

## Giới hạn quan trọng
- `SITECAM_FLUTTER_V75` là vùng Drive riêng. Không ghi đè giao thức ZIP/live sync của Sitecam Web V6.9.2. Chỉ nhập bản vẽ từ Web/Drive cũ; chưa chuyển ghim, ghi chú hoặc ảnh cũ tự động, chưa đồng bộ hai chiều với Vercel, chưa tự đồng bộ danh sách link công trình giữa thiết bị. Hai thiết bị Flutter cần gắn cùng link công trình. Chưa có giao diện khôi phục backup; backup là manifest tham chiếu blob, không phải ZIP bàn giao độc lập.
- Khi đồng bộ lỗi một phần, ảnh đã tải vẫn giữ; có thể cần đối chiếu thủ công nếu tiếp theo báo xung đột. Không sử dụng V7.5 làm bản sao lưu duy nhất.
- Phần workspace/Drive/report/dxf native chỉ Android; iOS/Web vẫn camera pilot như V7.4. Không dùng V7.5 thay Sitecam Web đang vận hành. Không cam kết tốc độ thực tế hay đồng bộ tức thì.
- Chưa biên dịch bằng Flutter SDK/Gradle, chưa chạy test Dart và chưa thử Google OAuth/Drive hoặc máy in thực tế. Chỉ kiểm tra cấu trúc, cú pháp Python, YAML, cân bằng dấu ngoặc mã nguồn và tính toàn vẹn ZIP. Các bài test trong `test/sync_merge_test.dart` cần chạy `flutter test` trong thư mục `.build/sitecam_flutter` khi đã bootstrap và pub get.

## Thiết lập
- `setup/HUONG_DAN_GOOGLE_DRIVE.md`: OAuth Android + Drive + kiểm thử 2 máy.
- `setup/HUONG_DAN_XIAOMI.md`, `setup/XIAOMI_APPLICATION_ZH.txt`: xin Xiaomi mở camera phụ. Chưa gửi hồ sơ, chưa có Xiaomi SDK/quyền truy cập.
- `setup/build-signed.yml`: workflow ký release tùy chọn, cần secrets trước khi sử dụng. Không đưa khóa ký lên GitHub.

## Kiểm thử nhanh
1. Chụp 10 ảnh ở 1×, ngang/dọc; kiểm tra đủ ảnh trong hàng đợi và thư viện, không che nút chụp. Chụp từ ghim trên trang 2, kiểm tra chấm đỏ xuất đúng vị trí.
2. Nhập PDF nhiều trang và DXF ASCII, thêm ghim, chụp trước/sau, lọc đội, xuất PDF/JPEG và in thử.
3. Dùng công trình giả và hai thiết bị Android: đăng nhập Google, cùng link Drive, đồng bộ A/B, thử sửa khác ghim/cùng ghim, đứt mạng, xác minh các phiên bản. Xem hướng dẫn chi tiết.
4. Nếu build thất bại gửi ảnh/log công đoạn đỏ. Đừng gỡ bản đang chứa dữ liệu chưa sao lưu.
