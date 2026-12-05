# Xin quyền camera Xiaomi và ký APK cố định

1. Đọc https://dev.mi.com/xiaomihyperos/documentation/detail?pId=1868 và https://dev.mi.com/xiaomihyperos/documentation/detail?pId=1812 . Vào https://dev.mi.com/xiaomihyperos/ability/camera để đăng ký tư vấn. Quy trình hiện công bố yêu cầu tài khoản doanh nghiệp xác thực; hỏi Xiaomi nếu chủ thể Việt Nam không đăng ký được. Mi 10 thường không có tên trong danh sách máy test hiện công bố, hỏi trước khi mua thiết bị hoặc làm hồ sơ đầy đủ.
2. Dùng XIAOMI_APPLICATION_ZH.txt để điền thông tin thực tế. Không khai giả tên doanh nghiệp, tài khoản hoặc thiết bị. Chưa có quyền SDK, không điền dấu vân tay của APK debug thay cho APK phát hành chính thức.
3. Chọn package ổn định com.growhome.sitecam_flutter (bootstrap hiện tại). Tạo khóa phát hành trên máy của bạn, không tạo khóa trong chat hoặc upload khóa lên GitHub. Nếu đã có khóa chính thức cho package này, dùng khóa cũ. Trên Windows có JDK, mở PowerShell ở thư mục riêng và chạy:

```
keytool -genkeypair -v -keystore sitecam-release.p12 -storetype PKCS12 -alias sitecam -keyalg RSA -keysize 2048 -validity 10000
keytool -list -v -keystore sitecam-release.p12 -alias sitecam
```

Lệnh hỏi mật khẩu/chủ thể; tự lưu mật khẩu, sao lưu an toàn file p12. Với PKCS12, thường mật khẩu khóa bằng mật khẩu kho khóa. Dùng SHA-256 của chứng chỉ này để xin cấp quyền. Không gửi file p12 hoặc mật khẩu cho Xiaomi/ChatGPT.
4. Trong repo GitHub Sitecameflutter, Settings > Secrets and variables > Actions > New repository secret. Tạo 4 secret riêng: SITECAM_KEYSTORE_BASE64, SITECAM_STORE_PASSWORD, SITECAM_KEY_ALIAS (sitecam), SITECAM_KEY_PASSWORD. Tạo base64 bằng PowerShell, sao chép trực tiếp vào GitHub secret, không ghi vào repo:

```
[Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path .\sitecam-release.p12))) | Set-Clipboard
```

5. Chép nội dung setup/build-signed.yml vào .github/workflows/build-signed.yml; vào Actions > Build Sitecam signed release > Run workflow. Không cần xóa workflow debug hiện tại. Gói đầu ra sitecam-android-signed chứa app-release.apk. Kiểm tra SHA-256 ngay trong ứng dụng (Cài đặt > Thông tin đăng ký Xiaomi). Không dùng APK debug khác chữ ký để kiểm thử quyền đã cấp.
6. APK ký mới có thể không cài đè APK debug. Sao lưu ảnh/báo cáo và mọi dữ liệu nội bộ quan trọng trước; chưa có chức năng sao lưu/nhập lại toàn bộ workspace. Tốt nhất dùng máy thử nghiệm riêng cho lần chuyển chữ ký. Không gỡ bản có dữ liệu quan trọng khi chưa có phương án sao lưu.
7. Khi được duyệt, Xiaomi sẽ hướng dẫn tài khoản Maven, quyền thiết bị thử nghiệm và quy trình kiểm tra APK. Không chia sẻ thông tin đăng nhập qua chat. Sau khi có SDK, mới tích hợp MiCamera.getCameraIdByType và getCameraLensType chính thức; hiện V7.4 không chứa SDK và chưa mở 0.6x trên Mi 10.

Các workflow chưa được chạy thử trong môi trường này. Nếu template Flutter thay đổi, bootstrap sẽ báo rõ thay vì dùng nhầm chữ ký debug.
