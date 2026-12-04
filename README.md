# Sitecam Flutter — V7.0.0 Camera Pilot

Bản mã nguồn thử nghiệm camera độc lập. Không phải bản thay thế V6.9.2. Không kết nối hoặc ghi dữ liệu Drive, không nhập dữ liệu công trình, không đóng dấu ảnh. Package thử nghiệm `com.growhome.sitecam_flutter` khác app cũ. Không gỡ app cũ.

## Cách tạo APK qua GitHub (không cần Android Studio trên máy cá nhân)
1. Tạo repository riêng `sitecam-flutter`, ưu tiên Private. Giải nén ZIP, đưa toàn bộ nội dung thư mục vào gốc repo, bao gồm `.github/workflows/build.yml` (thư mục ẩn). Có thể dùng GitHub Desktop hoặc Git.
2. Mở Actions → Build Sitecam Flutter pilot → Run workflow (hoặc push lên main/master). Nếu upload qua trình duyệt làm mất thư mục ẩn, tạo file workflow đúng đường dẫn trong GitHub.
3. Khi workflow xanh, mở run → Artifacts → tải `sitecam-flutter-android-debug`, giải nén lấy `app-debug.apk`. APK này ký debug, chỉ dùng thử. Android có thể yêu cầu cho phép cài app từ nguồn này. Không tắt Play Protect. Chữ ký debug của các máy build khác nhau có thể không tương thích khi cập nhật.
4. Cấp quyền camera, thử từng chip camera, nút zoom nhỏ hơn 1 nếu có. Chụp cùng vị trí, so sánh với camera hệ thống 0.5/0.6x. Mở biểu tượng i, sao chép chẩn đoán gửi lại. Thử lưu ảnh vào thư viện và xoay điện thoại.

## Build trên máy tính
Cài Flutter stable, Android SDK, Java 17 và Python 3. Chạy `flutter doctor` để kiểm tra môi trường.
```
python scripts/bootstrap.py
cd .build/sitecam_flutter
flutter pub get
flutter analyze lib
flutter run
flutter build apk --debug
flutter build web --release
```
Script sinh cấu trúc Android/iOS/Web trong `.build` riêng, không ghi đè mã nguồn repo. iOS cần macOS/Xcode, cấu hình signing và deployment target >= 13 trước khi chạy thực tế. Bản này chưa có workflow ký iOS.

## Web và Vercel
Workflow tạo artifact `sitecam-flutter-web`. Giải nén và triển khai nội dung (thư mục chứa index.html) sang một dự án Vercel mới, framework Other/static; có thể chạy `npx vercel --prod` tại thư mục đó sau khi đăng nhập. Không trỏ dự án Vercel hiện hành vào repo thử nghiệm. Web vẫn bị giới hạn trình duyệt; bản pilot web chỉ xem trước ảnh gần nhất, chưa có tải ảnh. Vercel tự động deploy từ repo cần thêm thiết lập build/deploy Flutter, chưa bật trong workflow này.

## Giới hạn / kiểm thử
- CameraX qua plugin camera; hiển thị camera được hệ điều hành/plugin trả về. Không gán giả 0.5x/0.6x. Zoom tương đối với camera đang chọn; camera riêng loại ultraWide có thể báo 1x. Nếu camera không xuất hiện hoặc min >= 1, cần thử module Android Camera2 riêng; không có bảo đảm hãng cho phép.
- Ảnh mobile lưu ngay vào thư viện qua Gal; nếu lỗi có thể thử lại khi app còn chạy. Chưa có hàng đợi lưu bền vững sau khi thoát app. Không đóng dấu, chưa tối ưu tốc độ/định hướng ảnh. Không giữ nhiều ảnh trong bộ nhớ.
- Chưa chạy flutter analyze/build/test vì môi trường tạo gói không có Flutter SDK/Android SDK. Workflow sẽ thực hiện analyze và build; chưa chạy thật trên GitHub. Chưa kiểm tra phần cứng thực tế. Không phải APK sẵn cài.

## Lộ trình chuyển đổi
V7.0: kiểm chứng camera / lưu ảnh. V7.1: đóng dấu, cấu hình chụp, ghim bản vẽ và offline. V7.2: quản lý dự án, PDF/DXF, ảnh lỗi/cải thiện và báo cáo. V7.3: Google OAuth native và đồng bộ hai chiều tương thích V6.9.2; đọc trước, thử nghiệm thư mục Drive riêng, xác minh cấu trúc ID/checksum, xung đột, lưu tối đa 3 backup hợp lệ; không di chuyển/xóa dữ liệu gốc trước kiểm thử. V7.4: web/iOS, kiểm thử tích hợp và phát hành. Giữ bản web hiện tại đến khi nghiệm thu đầy đủ.
