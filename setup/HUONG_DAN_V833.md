# Sitecam V8.3.3 — Cố định chữ ký APK (Android)

## Trước khi cập nhật

- Sao lưu dữ liệu bằng Sitecam V8.3.2 > bánh răng > Sao lưu & dung lượng > Tạo bản sao lưu ZIP, rồi dùng Kiểm tra bản sao lưu. Lưu thêm một bản ngoài điện thoại; ZIP không mã hóa, không chia sẻ công khai. Kiểm tra hàng đợi ảnh đã hoàn tất và đồng bộ Drive trên công trình thử nghiệm. Sao lưu không chứa phiên đăng nhập. Tốt nhất thử khôi phục trên thiết bị trống riêng trước khi đổi chữ ký; không xóa dữ liệu trên máy chính để thử.
- Chữ ký hiện tại do người dùng đọc trên APK: package `com.growhome.sitecam_flutter`, SHA-1 `82:50:45:32:E9:A7:6A:F1:E8:B0:82:21:41:E1:21:AC:C9:52:26:BC`, SHA-256 `8F:B5:17:C5:64:24:F5:C0:EE:DD:B0:BF:CC:42:24:5C:4D:16:AA:49:23:3F:22:B1:70:AF:35:FA:DC:85:30:07`.
- SHA-1/SHA-256 và APK không chứa khóa riêng có thể dùng để ký bản cập nhật. Không thể tái tạo khóa riêng từ các mã này. Không gửi keystore, mật khẩu hoặc base64 lên chat hay commit lên GitHub. Repo đang công khai; hạn chế người có quyền sửa workflow và mã nguồn. Dùng mật khẩu mạnh, lưu ít nhất hai bản khóa an toàn ngoài repo và ngoài thư mục OneDrive dùng để clone repo. Không dùng clipboard đồng bộ nếu có thể tránh; xóa clipboard sau khi nhập secret.

## 1. Tìm khóa cũ trước

Mở PowerShell trên Windows (không cần quyền admin) và chạy:

```powershell
Get-Command keytool -ErrorAction SilentlyContinue
Test-Path "$env:USERPROFILE\.android\debug.keystore"
```

Nếu có keytool và file debug.keystore, kiểm tra chứng chỉ:

```powershell
keytool -list -v -keystore "$env:USERPROFILE\.android\debug.keystore" -alias androiddebugkey
```

Mật khẩu mặc định của debug keystore thường là `android`; nếu không đúng, không thử đoán mật khẩu tùy tiện. Nếu từng tạo file release .jks/.p12, kiểm tra đúng file và alias tương tự, nhập mật khẩu tại lời nhắc của keytool. Chỉ cần so sánh SHA-256, không gửi file hoặc mật khẩu. Nếu APK được ký bởi debug key ngẫu nhiên trên GitHub-hosted runner và không có bản sao đã lưu, khóa đó thường không thể lấy lại. Kiểm tra kho lưu khóa và cấu hình build cũ; không coi file debug trên Windows là đúng khóa nếu fingerprint khác. Nếu tìm được khóa khớp, giữ nguyên khóa (debug key chỉ phù hợp môi trường thử nghiệm). Nếu không tìm được, chuyển bước 2, nhưng không gỡ app đang sử dụng.

## 2. Chỉ khi cần tạo khóa phát hành mới

Cần JDK 17 trở lên có keytool trên PATH. Mở một thư mục riêng ngoài GitHub/OneDrive, chạy:

```powershell
keytool -genkeypair -v -keystore sitecam-release.p12 -storetype PKCS12 -alias sitecam -keyalg RSA -keysize 2048 -validity 10000
keytool -list -v -keystore sitecam-release.p12 -alias sitecam
```

Nhập mật khẩu mạnh tại lời nhắc; với PKCS12 dùng cùng mật khẩu cho kho và khóa. Ghi lại SHA-1 và SHA-256 mới. Sao lưu khóa và mật khẩu an toàn. Không ghi đè file khóa đã tồn tại. Khóa mới sẽ có fingerprint khác; đăng ký thêm Android OAuth Client với package cũ + SHA-1 mới trong dự án `mayanhdongdau`. Giữ Web Client ID và Android Client cũ. Không cần đổi mã OAuth trong app nếu Web Client ID đã đúng.

## 3. Cấu hình GitHub Secrets và Variables

Repo `Sitecameflutter` > Settings > Secrets and variables > Actions > Secrets > New repository secret. Tạo:

| Tên | Giá trị |
|---|---|
| SITECAM_KEYSTORE_BASE64 | Base64 của chính file khóa đã chọn |
| SITECAM_STORE_PASSWORD | Mật khẩu kho khóa |
| SITECAM_KEY_ALIAS | Alias thật của khóa (`sitecam` với khóa mới, `androiddebugkey` với debug key cũ nếu khớp) |
| SITECAM_KEY_PASSWORD | Mật khẩu khóa riêng |

Để đưa file khóa nhỏ vào secret, chạy lệnh dưới đây tại thư mục khóa (đổi đường dẫn thành file thực tế, không in ra terminal):

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path .\sitecam-release.p12))) | Set-Clipboard
```

Dán vào ô Secret trên GitHub, lưu, rồi `Set-Clipboard -Value ''`. Không lưu base64 vào file trong repo. Base64 không phải mã hóa. Nếu file đã vượt giới hạn Secret 48 KB sau base64, dừng và dùng phương án bảo mật khác.

Tab Variables > New repository variable:

- Name: `SITECAM_EXPECTED_SHA256`
- Value: SHA-256 của chứng chỉ đã chọn. Chỉ dùng SHA-256 hiện tại ở mục trên nếu thật sự tìm được khóa khớp; nếu tạo khóa mới phải dùng SHA-256 mới. Không lấy SHA-256 của một APK debug ngẫu nhiên để thay thế.

## 4. Cập nhật và build

- Giải nén gói Flutter đầy đủ V8.3.3. Dán mã nguồn vào repo Flutter bằng GitHub Desktop, giữ `.git` và workflow `build.yml` của bạn. Gói có `.github/workflows/sitecam-signed-release.yml` và `sitecam-v83-verify.yml`: phải thêm/cập nhật hai file này, không bỏ sót thư mục ẩn `.github`. Không sao chép thư mục Web sang Flutter. Kiểm tra Changes không có file khóa/mật khẩu, Summary `Update Sitecam Flutter V8.3.3 fixed signing`, Commit, Push origin.
- Actions > **Build Sitecam fixed-signature release** > Run workflow > main. Đây là workflow thủ công. Chạy kiểm thử, kiểm tra khóa bằng keytool trước khi build, rồi apksigner verify + aapt kiểm tra APK thực tế đúng SHA-256/package và không debuggable. Thiếu secret/variable hoặc fingerprint sai thì dừng; không xuất artifact release. Không chọn workflow Verify Sitecam V8.3.3 (manual) hoặc workflow build debug để lấy bản cài chính thức.
- Tải artifact `sitecam-android-fixed-signature` gồm app-release.apk và signing-report.txt. So sánh SHA-256 trong report với chứng chỉ đã chọn và SHA-1 đăng ký Google. Khi đã xác nhận workflow mới hoạt động, có thể tắt workflow build debug tự động trong Actions (giữ file nếu cần kiểm thử), tránh nhầm APK. Không chạy bản debug khác chữ ký trên máy chính.

## 5. Cài đặt an toàn

- Nếu package và SHA-256 trùng APK đang cài, thử cài đè (versionCode 26 lớn hơn V8.3.2+25); không gỡ bản cũ. Kiểm tra dữ liệu và Drive, không bảo đảm phiên Google luôn giữ nguyên nếu quyền hết hạn.
- Nếu khác chữ ký, Android thông thường từ chối cài đè. Đừng xóa ứng dụng hoặc dùng cách bỏ qua kiểm tra chữ ký. Dùng máy thử nghiệm trống để cài APK mới và thử khôi phục ZIP đã kiểm tra. V8.1+ chỉ khôi phục vào workspace trống; cần mở lại app theo hướng dẫn, đăng nhập lại Drive. Ảnh phục hồi xem trong app nhưng không tự đưa lại thư viện hệ thống. Chỉ chuyển máy chính sau khi xác nhận đủ công trình, bản vẽ, ảnh, ghi chú và đồng bộ; không đồng bộ hai bộ dữ liệu độc lập chưa kiểm tra chung lịch sử.
- Sau khi chuyển xong, các lần build dùng cùng file khóa, alias, mật khẩu và SHA-256. Không tạo khóa mới mỗi lần. Google OAuth không cần đăng ký SHA-1 lại nếu package/chữ ký vẫn vậy.

## Kiểm thử và giới hạn

- Đã chạy 4 bài unittest Python, bao gồm JDK thật tạo khóa tạm và kiểm tra đúng/sai chứng chỉ, sai mật khẩu; kiểm tra output apksigner và aapt bằng mock (không phải APK thật). Kiểm thử chính sách màn trập Java 18 điều kiện cũng đạt. Không thay đổi schema Drive, package, camera, ảnh, sao lưu và ghi chú; chỉ đổi version app và workflow.
- Chưa có Flutter SDK/Android SDK đầy đủ trong môi trường này, chưa chạy workflow thật trên GitHub hoặc tạo khóa phát hành của người dùng. Không bao gồm khóa ký, APK đã biên dịch hay bí mật trong gói nguồn. Workflow debug hiện tại của người dùng không có trong nguồn V8.3.2 nên phải giữ nguyên ở repo; workflow release mới đã được đưa vào gói. Web V8.3.2 không thay đổi.
- Tham khảo: https://developer.android.com/studio/publish/app-signing ; https://developer.android.com/tools/apksigner ; https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-secrets

## V8.3.3 - Ban sua JDK 21 (sau CI Hotfix)
- Run #2: 29/29 Flutter tests passed; Android Lint bi crash `java.util.List.removeLast()` voi JDK 17. Workflow ky co dinh va workflow verify dung Temurin 21, chon JDK bang `flutter config --jdk-dir "$JAVA_HOME"`. Khong tat Lint hay bo test.
- Giu nguyen 4 Secrets, bien SHA-256, OAuth, package, du lieu va khoa ky. Giu nguyen build.yml cu; chi lay APK tu workflow Build Sitecam fixed-signature release.
- Giai nen goi Flutter, sao chep ca .github/workflows (cac file moi, khong thay build.yml cu), commit va push len main; chay Run workflow moi, khong Re-run jobs cua commit cu.
- Kiem tra buoc Select JDK 21 for Flutter and Gradle, 29 tests, Gradle assembleRelease, Verify actual release APK before upload, artifact. Chua co build APK thuc te tai moi truong tao goi.
- Chua go APK cu truoc khi kiem tra backup, khoi phuc thu tren thiet bi khac neu co the, va xac minh APK moi.

## V8.3.3 - APK verifier hotfix (sau JDK 21)
- Run #3 da qua buoc build Release, dung o buoc doc chu ky APK. Kha nang cao do dinh dang apksigner moi; chua co raw output de xac nhan.
- Co dinh rieng cong cu xac minh Build Tools 36.0.0, khong thay Gradle/Flutter runtime. Workflow cai cong cu va platform Android 36 cho APK mau, ky bang khoa tam, xac minh dung/sai SHA-256 va tu choi APK chua ky truoc khi build that. Giu kiem tra Lint, Flutter test, package va debuggable.
- Giu 4 Secrets, variable, OAuth va JDK 21. Giai nen goi Flutter, cap nhat ca .github/workflows, giu build.yml. Commit va Push origin, chay Run workflow moi tren main, khong Re-run jobs cu.
- Tai sitecam-android-fixed-signature chi sau khi Verify actual release APK before upload xanh. Doi chieu signing-report.txt. Khong go APK cu khi chua sao luu va thu khoi phuc an toan.
- Kiem thu local: 6 Python tests dat, 1 fixture Android SDK chua chay; 18 kiem tra man trap dat. Chua build APK hay ky bang khoa cua nguoi dung tai day.
