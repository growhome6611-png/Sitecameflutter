# Sitecam Flutter V7.5 – Google Drive Android (thiết lập lần đầu)

## Phạm vi thử nghiệm

- Dùng tài khoản Google và một thư mục Drive thử nghiệm riêng, được chia sẻ quyền Editor cho các kỹ sư thử nghiệm.
- V7.5 dùng cấu trúc mới trong thư mục `SITECAM_FLUTTER_V75`. Không ghi vào 01. Bản vẽ, 02. Dữ liệu đồng bộ, 03. Sao lưu hoặc 04. Báo cáo của bản Web V6.9.2. Chức năng nhập PDF/DXF đọc thư mục gốc và 01. Bản vẽ, không nhập ghi chú/gói ZIP V6.9.2. Không kết nối công trình thật trước khi kiểm thử.
- OAuth được triển khai bằng Google Sign-In trên Android, không đăng nhập trong WebView; không lưu mật khẩu hoặc token trong mã nguồn. Cần quyền Drive do người dùng chấp thuận.

## 1. Chuẩn bị chứng chỉ

1. Mở APK đã cài: Cài đặt (biểu tượng bánh răng) > Thông tin đăng ký Xiaomi. Sao chép package, SHA-1 và SHA-256. Package dự kiến `com.growhome.sitecam_flutter`.
2. Nên ký release bằng chứng chỉ ổn định. Xem `HUONG_DAN_XIAOMI.md`, `build-signed.yml`. Không dùng khóa debug thay đổi sau mỗi lần CI để đăng ký sản xuất. Giữ khóa ký và mật khẩu trong GitHub Secrets, không upload lên GitHub.
3. Cảnh báo: không gỡ bản V7.4 có dữ liệu quan trọng để cài bản khác chữ ký. Cần giữ chữ ký hoặc sao lưu dữ liệu trước; không có migration tự động khi gỡ app.

## 2. Google Cloud Console

- Mở https://console.cloud.google.com/apis/library/drive.googleapis.com và chọn đúng Cloud project của Sitecam, bật Google Drive API.
- Mở https://console.cloud.google.com/auth/overview : thiết lập Branding/Audience. Chọn loại người dùng đúng với tổ chức; nếu Testing và External, thêm email thử nghiệm. Scope Drive đầy đủ là scope restricted; phát hành bên ngoài có thể yêu cầu xác minh và đánh giá bảo mật. Không bật chế độ production chỉ để né giới hạn.
- Data access: khai báo `https://www.googleapis.com/auth/drive`. Scope rộng được dùng vì đọc thư mục chia sẻ có sẵn; `drive.file` không bảo đảm quyền xem mọi file cũ trong thư mục.
- Clients: tạo OAuth client loại **Android** với package và SHA-1 của APK. Không dán Android client ID vào ô Web Client ID trong Sitecam.
- Tạo hoặc dùng lại OAuth client loại **Web application** trong cùng Cloud project. Sitecam có sẵn public Web client ID từ cấu hình V6.9.2; chỉ dùng nếu bạn có quyền quản lý Cloud project đó. Nếu dùng project khác, nhập Web client ID mới trong app. Không nhập client secret vào app.
- Google OAuth Android cần đúng package và SHA-1, kể cả khi đã có OAuth Web cho Vercel. Nếu DEVELOPER_ERROR / code 10, kiểm tra lại chữ ký APK và Cloud project. Thông tin quyền/consent phải đúng, không dùng cách lách xác minh.

## 3. Trong app

1. Vào Mặt bằng & ghim > tạo hoặc chọn công trình > biểu tượng đám mây.
2. Mở Cấu hình OAuth (lần đầu), nhập Web Client ID nếu khác mặc định. Đăng nhập Google và chấp thuận quyền Drive.
3. Dán link thư mục Drive thử nghiệm, bấm Lưu liên kết. Mỗi công trình chỉ gắn với một thư mục; không đổi sang thư mục khác để tránh nhầm dữ liệu.
4. Nhập PDF/DXF từ Drive cũ: chọn một hoặc tất cả bản vẽ. Nội dung trùng SHA-256 được bỏ qua.
5. Bấm Đồng bộ toàn công trình. Trên máy B, tạo công trình và liên kết cùng thư mục, đăng nhập tài khoản có quyền và đồng bộ toàn công trình. Nên nhập dữ liệu từ máy A bằng đồng bộ, không nhập lại cùng bản vẽ bằng file picker riêng trên B vì ID ngẫu nhiên của bản vẽ có thể khác nhau.
6. Trong bản vẽ có nút Đồng bộ bản vẽ hiện tại. Có tùy chọn tự đồng bộ: kiểm tra mỗi 30 giây khi đang ở màn hình camera và thử ngay sau khi xử lý xong ảnh (trễ ngắn), không chạy khi app bị đóng. Dữ liệu mới có thể mất nhiều thời gian nếu file lớn hoặc mạng chậm. Không cam kết cập nhật thời gian thực.
7. Ngắt kết nối bằng nút trong màn hình Drive; ảnh và ghi chú nội bộ vẫn còn. App thử khôi phục phiên Google khi mở lại, có thể cần đăng nhập lại khi token/quyền hết hạn.

## 4. Cách lưu và xử lý xung đột

- File `SCF_blob_<sha256>` chứa nội dung bất biến của bản vẽ hoặc JPEG đã xử lý. File `SCF_rev_<drawing-id hoặc field>_<sha256>.json` chứa manifest ảnh/ghim và các revision cha. Có kiểm tra SHA-256 và kích thước nội dung trước khi nhận.
- Đồng bộ hai chiều giữa các bản Flutter: nếu có bản gốc chung, gộp ghim thay đổi độc lập và ảnh theo ID; hai người cùng sửa một ghim thì báo xung đột và giữ nguyên dữ liệu. Không hỗ trợ xóa đồng bộ hoặc thay thế nội dung bản vẽ tại chỗ. Nếu bản gốc chung đã bị dọn, không tự chọn bên thắng.
- Mỗi bản vẽ và mục ảnh hiện trường giữ revision hiện tại + tối đa 3 revision lịch sử khi có một head và kiểm tra đủ file thành công. Chỉ chuyển manifest cũ do Flutter tạo vào thùng rác Drive; không xóa blob nội dung, không chạm file bản Web. Khi lỗi, xung đột, thiếu quyền, file trùng hoặc không thể xác minh, giữ bản cũ. Chưa có giao diện phục hồi revision hay dọn blob không dùng.
- Nếu nhận file thất bại một phần, ảnh đã tải không bị xóa; có thể cần kiểm tra thủ công nếu lần tiếp theo báo xung đột. Chưa dùng làm bản sao lưu duy nhất.
- Giới hạn mỗi bản vẽ 100 MB khi sync, mỗi JPEG 30 MB, 1.500 ảnh/bản vẽ, manifest 4 MB, thư mục 10.000 file. DXF ASCII xem cơ bản giới hạn 24 MB. Upload multipart; chưa hỗ trợ upload resumable cho file lớn.

## 5. Kiểm thử

- Dùng hai điện thoại có cùng APK ký ổn định, thư mục Drive thử nghiệm và dữ liệu giả. A tạo bản vẽ, ghim, chụp trước/sau; đồng bộ A rồi B; kiểm tra ảnh, ghi chú, tọa độ, số trang. B thêm ghim, A nhận lại.
- Cả A và B ngắt mạng, sửa hai ghim khác nhau, kết nối và đồng bộ: kiểm tra gộp. Lặp với cùng một ghim: phải báo xung đột, không ghi đè.
- Tạo ít nhất 5 revision tuần tự trong một bản vẽ; kiểm tra có current + 3 manifest dự phòng nếu đã xác minh và không có xung đột. Kiểm tra toàn bộ thư mục V6.9.2 không bị thay đổi.
- Tắt mạng trong lúc nhận ảnh; mở lại app, kiểm tra ảnh và ghim không bị mất. Đăng xuất Google và mở lại; kiểm tra không tự upload. Thử in máy in Wi-Fi thông qua Android Print Service.

Tài liệu chính thức: https://developers.google.com/workspace/drive/api/reference/rest/v3/files/list ; https://pub.dev/packages/google_sign_in/versions/6.3.0 ; https://developer.android.com/training/printing/custom-docs
