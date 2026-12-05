# Sitecam Flutter V8.3.3 – Fixed signing release

**V8.3.3 APK verifier hotfix:** GitHub run #3 completed Release compilation on JDK 21 but the certificate-output parser failed. Build Tools 37 changes signer labels; the previous verifier selected the highest installed revision, so this is a likely cause (raw apksigner output was not logged). Pin only verification tools to stable 36.0.0, require successful cryptographic verification, one reported signer with both digests, exact expected SHA-256, package and non-debuggable APK. CI installs the pinned tools and Android 36 fixture platform and tests a real signed disposable APK before exposing release secrets or building Sitecam. Missing tools, unsupported output, wrong signer or failed verification stop publishing. No runtime changes, no key/OAuth changes, no disabling Lint or tests. Local results: six Python tests passed, real Android-tool fixture skipped because SDK unavailable; 18 shutter policy checks passed. Actual CI/fixture and release signature are not yet verified.


**V8.3.3 JDK 21 hotfix:** GitHub run #2 passed 29 Flutter tests but Android Lint crashed on JDK 17 in `camera_android:lintVitalAnalyzeRelease` (`JavaDocParser`, `List.removeLast`). Use Temurin 21 and explicitly select it in Flutter in the supplied signed and verification workflows. Android Lint, all tests, signing checks, application version and runtime source remain unchanged. The existing user `build.yml` (debug) is not included or replaced. Google documents the corresponding AGP issue 522845800 as fixed in AGP 9.3.2; the JDK change avoids changing the generated Gradle/AGP versions in this hotfix. Full APK build must be verified on GitHub; not run locally.


**V8.3.3 CI hotfix (2026-12-05):** the Dashboard widget test now sets an explicit locale and localization delegates, checks Vietnamese and English separately, and retains the read-only metadata assertions. The runtime source, package, version, signing workflow and Drive data are unchanged. Flutter SDK is unavailable locally; the signed workflow must pass all tests before publishing.


See [setup/HUONG_DAN_V833.md](setup/HUONG_DAN_V833.md) for signing key recovery, GitHub Secrets, certificate verification, and safe migration. Build 8.3.3+26; application ID and data formats unchanged. No release key is supplied; existing user build.yml must be preserved. New manual signed workflow fails closed on wrong certificate and verifies the built APK before upload. Web V8.3.2 is unchanged.

# Sitecam Flutter V8.3.1 - Tap watermark & pin capture (Android preview)

See [setup/HUONG_DAN_V831.md](setup/HUONG_DAN_V831.md) for update and device acceptance steps. Build 8.3.1+24. Based on V8.3 full source; Web V8.3 is unchanged and compatible. No change to package, signing, workspace74 or Drive sync protocol.

- Tap the watermark or red number on live Android camera to open field switches and editable values. The tools menu also opens the sheet when the watermark is disabled. Added optional work description, responsible person and remarks; drawing-location thumbnail remains controlled by its existing switch.
- Advanced editor: width, three background choices (solid/semi/transparent body), color, opacity, sizes, logo, drag anchors and saved presets. Quick two-column preset picker stores optional text; does not change a bound project ID or pin location. Existing presets continue to load. Preview uses sample map, actual map rendered at save. The fourth poster/no-obstruction layout from the reference app is not implemented.
- New Android photo from a pin uses the drawing pin's visible number on camera preview and saved JPEG. A before/after pair at pin 1 both display 1. UUID remains unique per photo. Ordinary free-camera count is separate from new pinned captures; optional local journal fields preserve labels/sequence. Numeric pin number is transmitted in the existing count field; unusual nonnumeric/zero-padded pin labels are rendered as text locally and are not added to the Drive schema. Existing saved images and old photo metadata are not rewritten.
- After successful persistent staging of a pinned capture, reopen the selected project, drawing, page and selected pin, with the in-session zoom/pan transform. Preview image appears once background rendering finishes. If staging fails, remain on camera for retry. Ordinary capture stays on camera. Lifecycle interruptions, orientation changes and reopen need device tests; no promise of exact viewport after restart.
- Generic mechanical shutter clip (0.17 s WAV, synthesized like the old Sitecam Web sound) preloaded with Android SoundPool, plays after capture result when enabled and phone ringer is normal. Settings > Tiếng chụp ảnh, default on. Some camera drivers add their own sound. Native system picker/Camera1 capture may behave differently.
- Native saved badge text centered using glyph bounds; Flutter preview centers digits by baseline approximation. Actual font and device rendering need testing. Very long labels or extreme landscape scaling can truncate. Does not restamp old images.
- Tests here: JVM PhotoIndex (including pinned-number independence, 4,000 concurrent transitions), 23,760 StampLayout anchor cases, 896 mask cases, Camera2 patch / 18 policy checks, Python/YAML/WAV and ZIP integrity. New Dart tests provided but Flutter SDK is not installed here. No full APK, Android SoundPool, device UI or live Drive tests performed.

---

# Sitecam Flutter V8.3 – Multi-user revision history

See [setup/HUONG_DAN_V83.md](setup/HUONG_DAN_V83.md) for complete release instructions, limitations and tests. Flutter 8.3.0+23 adds publication metadata to the existing sync-1 envelope; use the full Web V8.3 repository to view history. No data migration or signing changes.

---

# Sitecam Flutter V7.18 - Advanced watermark templates (Android trial)

## What changed
- Camera gear menu > Mẫu dấu nâng cao / Advanced watermark. Custom logo via Android document picker (separate from the photo picker), reset to bundled Dong Hui logo. Input limited to 20 MiB, decoded with bounds, converted to PNG (max long edge 512 px); transparent pixels retained. Up to 60 distinct content-addressed logo files on device. Imported logos are retained even if a template is deleted or editing is cancelled, so queued jobs can still access them. Prefer PNG logos, especially for transparency; no separate logo EXIF rotation.
- Drag main watermark block, photo sequence badge and sample map independently; the main block moves horizontally within the remaining 58%-width header constraint. Portrait/landscape preview in editor; live camera overlay shows text/logo and badge, not a live map. On saved pin photos the actual map uses the same normalized anchor or automatic position above the text. Preview may differ slightly in text metrics and map aspect ratio. Users can overlap blocks intentionally; no automatic collision avoidance.
- Logo 60–150%, text 75–130%, map 50–140%; overall watermark 70–120%, five header colors, opacity 0–100% for colored header only, not text. Field switches and language. Up to 10 named presets, applied by tapping and saving. Templates and logos are device-local; no changes to project name, contractor, notes, Drive schema or Web Bridge. Report logo unchanged.
- Immutable JSON style snapshot in each native photo job; old jobs default to V7.17 appearance. Logo content-addressed by SHA-256 and a serial-worker cache; no logo decoding on capture staging path. If a custom logo file becomes unavailable, photo processing fails visibly with original retained; no silent substitution. All previous native camera, report, sync, high-detail PDF and shutter modules unchanged except the watermark renderer/picker/bootstrap.
- GPS/weather and fully live map preview not included; no new location permission. Advanced editor Android only; iOS/Web not verified.

## Install / test
Upload all extracted files to Flutter repo root (including lib/stamp_layout.dart and scripts/StampLayout.kt). Existing workflow unchanged. Do not update Web repo. Test on a sample project before production:
1. Open gear > Advanced watermark, select a PNG logo, drag all three elements, adjust colors and sizes, switch orientation preview, save a named template, save settings. Restart app and verify logo and template.
2. Shoot portrait and landscape at 1x, including from a pin, verify actual stamped positions and map, no crop, photo count. Check live preview alignment; move blocks apart if overlapping.
3. While multiple photos are queued, change logo/template, verify older photos retain the previous style. Switch to default logo. Test cancel and invalid/oversized file. Confirm photo gallery, report and sync unaffected.
4. On phone compare shutter timing with V7.17. No performance benchmark has been run here.

Validation: 23,760 native anchor combinations plus range, color, identifier checks passed with Kotlin; FastPhotos and related Kotlin modules compiled with Android API stubs. Python compile and ZIP integrity checked. Dart test supplied but not executed. Flutter/Android SDK and actual devices unavailable, so full APK, picker, preview and actual rendering still require validation through GitHub Actions and device testing.

---

# Sitecam Flutter V7.17 - Interface languages (Android, testing)

## New in 7.17
- Camera menu > interface language (Ngôn ngữ giao diện): Tiếng Việt, 中文, English, 日本語, 한국어. Default Vietnamese; preference `uiLanguage717` is local to each device and restored at startup.
- 236 catalog entries (944 translations) used for major Flutter screens: camera, watermark settings, photo queue, drawings, pin notes, report options and Drive controls. Some variable diagnostics, platform errors and sync details remain in Vietnamese/English; not a complete translation of all technical messages. No automatic translation of user content.
- Watermark and report label languages now include Japanese and Korean, independent of interface language. Existing stored settings retained. Native Android report labels support any two distinct selected languages. Japanese/Korean font rendering and report layout still require device testing.
- No migration or changes to Drive schema, folder, photo journal, package name, signing, sync protocol or Web Bridge V7.16. Keep the Web repo unchanged. Retain V7.16 history protection.
- Flutter SDK not available in the editing environment. Native StampStyle checks (896 mask/bit combinations plus language/scale checks) passed; native report compiled with Android API stubs and passed 25 language-pair checks plus fallback. Catalog structure verified. Dart and Flutter widget tests supplied but not run. APK and actual display require GitHub Actions and phone testing.

## Update / test
Upload all extracted files into existing Flutter repository root, including `lib/ui_language.dart`, `pubspec.yaml` and `scripts/StampStyle.kt`, `scripts/SitecamReports.kt`. No workflow changes needed for normal build. Optional: run `flutter test test/ui_language_test.dart` inside the generated `.build/sitecam_flutter` after bootstrap and pub get.
1. Start app, open gear menu, select language; verify camera controls and restart persistence for all five languages.
2. Open workspace, pin note, photo list, Drive panel and report dialog; check text overflow on narrow screens.
3. Keep UI in one language and choose a different watermark and report pair. Capture a photo, export report, verify text and CJK glyphs. Confirm project names, notes, contractor names are not translated.
4. Test sync on a sample project with Web V7.16; no change to data keys or stored `kind` values.

---

# Sitecam Flutter V7.16 – Two-way Web Notes (Android, thử nghiệm)

- Web Bridge V7.16 riêng có chế độ bật sửa ghi chú và trạng thái ghim đã đồng bộ; ghi bản kê bất biến mới cùng giao thức SCF sync-1, không tải lại ảnh/PDF. Mặc định Web chỉ đọc.
- Flutter kiểm tra đồ thị phiên bản, hỗ trợ nhận nội dung Web bằng đồng bộ bản vẽ/toàn công trình, giữ quy tắc gộp ghim độc lập và ảnh riêng. Tạm ngừng dọn lịch sử tự động trong giai đoạn thử nghiệm; cảnh báo 80 bản kê/mục, Web giới hạn 100 bản kê/mục. Không trộn APK cũ có cơ chế dọn lịch sử vào công trình thử nghiệm.
- Giữ nguyên package name, workspace74, thư mục SITECAM_FLUTTER_V75, camera Full FOV, hiệu suất, zoom PDF và báo cáo V7.15. Chưa hỗ trợ Web tạo/xóa ghim/ảnh hoặc nhập dữ liệu live ZIP của Web cũ. Chưa có hòa giải cùng một ghim từ nhiều nhánh.
- Hướng dẫn hai repository và kiểm thử: setup/HUONG_DAN_WEB_BRIDGE.md. Chưa build APK, chưa chạy Flutter test hoặc kiểm thử Drive thật. Thử công trình mẫu.

# Sitecam Flutter V7.15 - Classic Stamp & Issue Reports (Android)

Kế thừa V7.14, không thay đổi package, schema workspace74, thư mục SITECAM_FLUTTER_V75 hoặc giao thức sitecam-flutter-sync-1. Bản Web Bridge V7.14 vẫn dùng được ở chế độ chỉ đọc.

## V7.15
- Cài đặt dấu ảnh Android: bật/tắt riêng logo Dong Hui, công trình, khu vực, người giám sát, thời gian, STT, mặt bằng. Nhãn tiếng Việt/Trung/Anh, cỡ chữ và header/STT 70–120%. Giữ giá trị mặc định như V7.14. Mặt bằng giữ tỷ lệ riêng, không hiện trong preview camera, chỉ ghép vào ảnh xuất từ ghim. Không dịch tên/nội dung nhập. Lưu tùy chỉnh vào cài đặt máy, chụp snapshot tùy chỉnh cho mỗi ảnh trong nhật ký để thay đổi cài đặt không làm đổi ảnh đang chờ. Ảnh cũ không bị sửa. Không thay đổi metadata công trình/ghim hoặc schema Drive. Chưa có kéo thả dấu, logo riêng, GPS, thời tiết, đa ngôn ngữ toàn app; iOS/Web giữ cách xử lý cũ.
- Xác nhận báo cáo: kết hợp bộ lọc bản vẽ, nhà thầu, A/B/C/D và trạng thái. Quá hạn = chưa cải thiện và deadline hợp lệ trước ngày địa phương lúc mở cửa sổ xác nhận. Hạn hôm nay không tính quá hạn; không suy đoán hạn cho dữ liệu thiếu. Cùng hàm lọc cho số ghim và xuất báo cáo. Ảnh không gắn ghim vẫn xuất nếu chọn toàn bộ công trình và không có bộ lọc khác. Thống kê thêm cột quá hạn (là tập con của chưa cải thiện), không đếm trùng ảnh cùng ghim. Giữ bố cục báo cáo song ngữ và giới hạn 200 mục.
- Quản lý công trình trong Google Drive: thêm tìm kiếm tên/link; các trường bị ẩn bởi tìm kiếm vẫn được lưu và kiểm tra trùng liên kết khi xác nhận. Không thay đổi quy tắc bảo vệ liên kết đã dùng.

## Cập nhật
- Upload toàn bộ ZIP vào repository Flutter; giữ workflow build.yml. Cần lib/stamp_style.dart, lib/report_filter.dart, scripts/StampStyle.kt và bootstrap.py mới. Không gỡ APK có dữ liệu công trình nếu chữ ký khác; sao lưu trước.
- Kiểm thử trên công trình mẫu: thử từng trường bật/tắt, 3 ngôn ngữ, 70/100/120%, ngang/dọc, chụp từ ghim khi tắt/bật mặt bằng, thay đổi dấu khi hàng đợi còn ảnh, kiểm tra ảnh cũ giữ nguyên. Thử báo cáo có lỗi quá hạn/hạn hôm nay/đã cải thiện/thiếu hạn, nhiều ảnh một ghim, kết hợp lọc mức độ và nhà thầu; thử PDF/ảnh/in. Thử tìm công trình, sửa tên/link, tìm từ khóa khác rồi lưu, kiểm tra công trình ẩn vẫn giữ dữ liệu. Kiểm tra chụp liên tiếp, zoom, flash và Drive.
- Đã chạy JVM StampStyleTest.kt: 896 phép thử mask-bit và kiểm tra scale/ngôn ngữ. Đã biên dịch FastPhotos, WorkspaceFiles và SitecamReports với API Android/Flutter mô phỏng, kiểm thử thống kê quá hạn không đếm trùng/không đếm đã cải thiện. Đã kiểm tra cú pháp Python. Test Dart được bổ sung nhưng chưa chạy. Chưa có Flutter SDK để build APK, chưa kiểm thử giao diện hoặc hình ảnh trên điện thoại, chưa thử Drive thực tế. Chưa cấp quyền Xiaomi.

---
# Sitecam Flutter V7.14 - Web Companion (Android)

V7.14 giữ nguyên giao thức SCF sync-1, thư mục SITECAM_FLUTTER_V75, toàn bộ camera và đồng bộ V7.13. Nút sao chép link thư mục công trình trong Google Drive giúp mở dữ liệu đã đồng bộ bằng bản Sitecam Web có bản vá riêng. Web chỉ đọc, chưa sửa ghi chú hai chiều với Web cũ. Xem setup/HUONG_DAN_WEB_BRIDGE.md.

# Sitecam Flutter V7.13 - Incremental Drive (Android)

Kế thừa V7.12. Giữ Classic UI, Full FOV, zoom/flash, hàng đợi chụp nhanh, PDF độ nét cao, ghi chú ghim và báo cáo. Giữ workspace74, package name, folder SITECAM_FLUTTER_V75, định dạng sitecam-flutter-sync-1, khóa phiên bản gốc và tên SCF_blob/SCF_rev. Không chuyển đổi dữ liệu, không đồng bộ trực tiếp ghi chú/ghim với bản Web cũ.

## V7.13 - giảm truyền dữ liệu
- Mỗi lượt vẫn lấy danh sách mới từ Drive (phân trang), không dùng danh sách cũ để quyết định xung đột. Lập chỉ mục tên file, SHA-256 trong tên blob và bản kê theo bản vẽ; cập nhật chỉ mục sau mỗi lần tải lên. Tái sử dụng HTTP Client trong một lượt, đóng khi kết thúc. Không thay đổi cấu trúc thư mục/manifest.
- Cache tối đa 64 bản kê đã xác minh, giới hạn tổng kích thước JSON nguồn 8 MiB (không phải mức RAM tối đa). Chỉ dùng lại khi checksum SHA-256 và kích thước trong danh sách Drive mới khớp. Sao chép dữ liệu lồng nhau để chỉnh ghim nội bộ không sửa cache. Nếu Drive không trả SHA-256, tải và kiểm tra nội dung như trước. Cache trong RAM, mất khi khởi động lại; xóa khi logout.
- Đọc SHA-256 file nội bộ theo luồng native 64 KiB và trả metadata nhỏ, không chuyển toàn bộ ảnh/PDF qua MethodChannel chỉ để tính hash. Cache RAM theo đường dẫn, kích thước, mtime trên tệp riêng của app (ảnh đã hoàn tất/bản vẽ nhập được coi là bất biến). Tối đa 4096 ảnh và 512 bản vẽ mỗi instance; tính lại nếu size/mtime thay đổi. Không phát hiện được sửa ngoài luồng nếu cả size và mtime bị giữ nguyên; không chỉnh trực tiếp file app-private. Trước khi tải lên vẫn tính SHA-256 từ bytes thực tế. File đã mất hoặc sai hash/cùng ID khác metadata thì dừng mục đồng bộ, không ghi đè.
- Khi nhận cập nhật ghim/ghi chú, dùng lại PDF và ảnh nội bộ nếu hash/kích thước khớp; chỉ tải file mới thực sự cần. Vẫn kiểm tra các blob Drive được tham chiếu; nếu Drive không có checksum thì có thể phải tải lại blob để xác minh. Vẫn tải lên manifest đầy đủ mới, không phải giao thức patch JSON theo từng trường; các blob bất biến dùng chung như V7.12. Không xóa blob ảnh/PDF. Giữ merge 3 chiều, báo xung đột cùng ghim, giữ phiên bản hiện tại + tối đa 3 lịch sử có điều kiện (có thể giữ thêm nếu xung đột hoặc chưa xác minh).
- Đồng bộ tự động vẫn kiểm tra khi ở màn hình camera theo chu kỳ hiện tại. Nhường camera tại ranh giới giữa hai bản vẽ/mục hiện trường nếu vừa chụp, đang bận hoặc có ảnh chờ; không hủy tác vụ giữa một mục. Tác vụ mạng/hash đã bắt đầu vẫn có thể cạnh tranh tài nguyên; không phải đồng bộ nền khi đóng app. Đồng bộ thủ công không tự dừng vì thao tác camera.
- Thông báo đồng bộ có số yêu cầu HTTP, số file và MiB upload/download nội dung thành công (kể cả bản kê và tải để xác minh), số hit cache bản kê, số file nội bộ dùng lại khi pull. Không gồm headers, danh sách metadata, overhead multipart, dữ liệu lỗi/timeout hoặc tổng lưu lượng nhà mạng.

## Cập nhật và kiểm thử
- Upload toàn bộ ZIP vào thư mục gốc repo, giữ build.yml. Cần lib/drive_delta.dart, lib/drive_sync.dart, scripts/AssetFingerprint.kt, scripts/FastPhotos.kt, scripts/WorkspaceFiles.kt, scripts/bootstrap.py. Không gỡ APK chứa dữ liệu thật nếu chữ ký khác. Sao lưu trước. Không đổi OAuth đã cấu hình nếu chữ ký/package không đổi.
- Dùng thư mục Drive/công trình thử nghiệm và hai thiết bị. Lần đầu đồng bộ toàn bộ. Đồng bộ lại khi không thay đổi: nếu Drive trả SHA-256, cache đã ấm, không cần upload/download nội dung; vẫn có yêu cầu danh sách. Sửa một ghi chú, đồng bộ A rồi B: B không nên tải lại PDF hoặc ảnh đã có. Thêm 1 ảnh mới: A chỉ gửi blob chưa có + manifest, B tải ảnh mới + manifest chưa cache. So sánh thống kê MiB, số file. Thử hai người sửa hai ghim khác nhau và cùng một ghim, mất mạng giữa lượt, mở lại app, chuyển tài khoản và kiểm tra phiên bản lịch sử. Chụp liên tiếp trong lúc tự đồng bộ; xác minh hàng đợi không mất ảnh, lượt sau gửi đủ dữ liệu. Kiểm tra lại zoom PDF, flash, góc nhìn, báo cáo.
- Đã chạy AssetFingerprintTest.kt trên JVM: SHA-256 đã biết, file >2 MiB, file rỗng, mất file, thay đổi size/mtime, giới hạn dung lượng và cache. Đã biên dịch FastPhotos/WorkspaceFiles/AssetFingerprint và module phụ trợ với lớp Android/Flutter mô phỏng; py_compile các script và kiểm tra YAML. Bổ sung test/drive_delta_test.dart (chưa chạy do không có Dart/Flutter SDK). Chưa build APK, chưa thử OAuth/Drive thực tế hoặc đo tốc độ mạng. Không sử dụng công trình thật trước khi kiểm thử hai chiều thành công.

---
## Lịch sử V7.12 và các bản trước

# Sitecam Flutter V7.12 – High Detail PDF (Android)

Cập nhật trực tiếp từ ZIP V7.11. Giữ Classic UI, camera Full FOV, ba chế độ JPEG, zoom/flash, màn trập thích ứng mặc định tắt, ảnh/ghim/báo cáo, workspace74 và thư mục đồng bộ SITECAM_FLUTTER_V75. Không thay đổi cấu trúc dữ liệu hoặc xin quyền camera Xiaomi.

## V7.12 – xem bản vẽ PDF
- Trang tổng quan vẫn dùng bitmap 2400px và cache 6 trang/12 MiB. Khi zoom, di chuyển hoặc thao tác ghim, dùng ảnh tổng quan ngay, không đợi PDF render. Khi zoom từ 1.6x và mật độ điểm ảnh cần vượt 2640px, chờ 220ms sau lần thay đổi transform cuối rồi render riêng vùng đang xem trực tiếp từ file PDF bằng PdfRenderer với ma trận affine (API 21+). Vùng chi tiết có đệm xung quanh 14% cạnh ngắn của vùng xem; có thể tái sử dụng khi di chuyển ngắn và zoom không tăng quá 15%. Chi tiết nằm trên ảnh tổng quan và dưới lớp ghim; tọa độ ghim chuẩn hóa, dữ liệu lưu và báo cáo không thay đổi. Chạm/giữ để tạo ghim vẫn truyền qua lớp chi tiết.
- Chỉ render một yêu cầu chi tiết toàn cục mỗi lần trên renderPool hiện tại; hủy timer khi thay đổi/rời trang, loại bỏ phản hồi cũ khi transform, trang hoặc kích thước thay đổi. Nếu lỗi, vẫn xem ảnh tổng quan; nếu native bận, thử lại một lần. Không hủy được tác vụ PdfRenderer đã bắt đầu, nên có thể tạm làm chậm chuyển trang. Bỏ tải trước trang khi zoom trên 1.3x tại thời điểm bắt đầu. Không tự động tải ảnh chi tiết lên Drive.
- Mỗi vùng tối đa 2560px cạnh dài và 3 triệu pixel (bitmap ARGB tối đa khoảng 12 MB thập phân, chưa tính JPEG, Flutter decode/cache hoặc RAM của PDF engine). Chỉ giữ một ảnh chi tiết cho màn hình đang xem, loại khỏi ImageCache khi thay thế/rời trang. JPEG 96%; không tăng độ nét của PDF scan vượt quá nguồn. Chỉ áp dụng PDF trên Android, chưa áp dụng DXF/ảnh raster/iOS/Web.

## Cập nhật và kiểm thử
- Upload toàn bộ ZIP vào repo hiện tại, giữ build.yml. Phải có lib/pdf_detail.dart, scripts/PdfDetailGeometry.kt, scripts/WorkspaceFiles.kt, scripts/bootstrap.py mới. Không gỡ APK chứa dữ liệu thật nếu chữ ký khác; sao lưu trước.
- Thử PDF A0/A1 vector có chữ nhỏ, nhiều trang, bản scan. So sánh V7.11/V7.12 tại cùng mức zoom 1x, 3x, 5x, 8x; giữ yên khoảng một giây để đánh giá độ nét. Kéo qua mép, zoom nhanh, đổi trang liên tục, xoay máy, tạo ghim sát mép rồi kiểm tra ảnh dấu mặt bằng và báo cáo. Kiểm tra không xuất hiện ảnh chi tiết trang trước, không lệch ghim, khi render lỗi vẫn dùng được trang tổng quan. Kiểm thử chụp nhanh, Drive và báo cáo trên công trình mẫu.
- Đã chạy JVM PdfDetailGeometryTest.kt: 1012 trường hợp, gồm 1000 vùng ngẫu nhiên, giới hạn pixel và ma trận ánh xạ góc; biên dịch WorkspaceFiles và PdfDetailGeometry với API Android/Flutter mô phỏng. Chưa chạy Flutter analyze/test hoặc build APK; chưa đo RAM, độ mượt hoặc đối chiếu hình ảnh PDF thực tế trên Android. Độ nét và tốc độ phụ thuộc PDF/thiết bị. Không cam kết giảm RAM tổng thể hay số ms cụ thể.

---
## Lịch sử V7.11 và các bản trước

# Sitecam Flutter V7.11 – Adaptive Shutter (Android)

Cập nhật từ V7.10. Giữ giao diện Classic, Full FOV, zoom/flash, ba mức JPEG, ghim, báo cáo, dữ liệu workspace74, package name và vùng Drive SITECAM_FLUTTER_V75. Không thay đổi cấu trúc snapshot Drive, ảnh xuất hoặc quyền Xiaomi.

## V7.11 – màn trập thích ứng
- Cài đặt dấu ảnh > Chất lượng ảnh > Siêu nhanh > bật Màn trập thích ứng (thử nghiệm). Mặc định TẮT, chỉ có trên Android. Tiêu chuẩn/Chi tiết vẫn dùng trình tự lấy nét và đo sáng cũ.
- Vá riêng bản sao build-local của camera_android 0.10.11+1 (đã ghim), giữ patch chọn JPEG/preview 4:3 của V7.7. Không sửa pub cache. Camera2 phải có 2 kết quả preview liên tiếp báo nét liên tục PASSIVE_FOCUSED, AE CONVERGED, flash off, không có trigger AF/AE đang chạy, cùng phiên và đúng request đang lặp. Nếu AWB hoặc trạng thái lens được báo thì phải ổn định. Kết quả mới nhất được nhận trong 150 ms, khoảng cách hai kết quả tối đa 150 ms; đây là thời điểm nhận metadata, không phải thời gian phơi sáng cảm biến. Nếu điều kiện đạt, gửi lệnh chụp JPEG tĩnh ngay, không chạy lại bước AF/AE trước khi gửi. Vẫn giữ xử lý hoàn tất và khôi phục camera của thư viện. Không chụp screenshot, không bật thêm Zero Shutter Lag, không đổi kích thước ảnh/zoom. Không tự chụp lần thứ hai nếu lần gửi lệnh thất bại. Nếu thiếu dữ liệu, request không khớp, flash đang bật, dữ liệu cũ hoặc AF/AE chưa ổn định thì dùng trình tự chuẩn. Có thể không bao giờ chọn nhánh nhanh trên một số máy; chuyển động đột ngột vẫn có thể gây ảnh mờ, cần thử nghiệm trước khi sử dụng ảnh nghiệm thu.
- Khi mở camera Android, đặt FlashMode.off để khớp biểu tượng tắt; nếu phần cứng không hỗ trợ, giữ cơ chế báo lỗi cũ khi bật flash. Đổi onTapDown thành onTapUp để tránh kích hoạt focus do cử chỉ pinch; chờ lệnh focus/đo sáng đang gửi hoàn tất trước khi chụp hoặc đóng camera. Không tắt lấy nét liên tục.
- Chẩn đoán camera hiển thị số lần CHỌN nhánh nhanh/thường trong phiên bật (không phải số ảnh lưu thành công); bộ đếm đặt lại khi bật/tắt. Thống kê P50/P90 của tối đa 20 ảnh đã lưu mỗi nhóm bật/tắt ở chất lượng Siêu nhanh, lưu nhãn thử nghiệm vào journal nội bộ, không ghi nhãn vào snapshot Drive. Nhóm bật gồm cả lần fallback; ảnh trước V7.11 không có nhãn và không dùng cho so sánh này. CaptureMs vẫn đo thời gian takePicture từ Flutter, gồm cả lưu JPEG tạm. Các tính năng chỉ mục, hard link, cache thumbnail, tải trước PDF giữ nguyên từ V7.10.

## Cập nhật và kiểm thử
- Upload toàn bộ nội dung ZIP vào repo hiện tại, giữ workflow build.yml. Cần đủ scripts/patch_camera.py, scripts/patch_shutter.py, scripts/SitecamCapturePolicy.java, scripts/MainActivity.kt, FastPhotos.kt, PhotoIndex.kt, lib/main.dart. Bootstrap tự vá bản sao camera_android; dừng nếu anchor không đúng. Không gỡ APK chứa dữ liệu thật khi chữ ký khác, sao lưu trước.
- Cài trên công trình mẫu. Chọn Siêu nhanh, tắt flash và màn trập thích ứng; chụp 20 ảnh cùng cảnh/ánh sáng. Bật màn trập thích ứng và chụp 20 ảnh tương tự. Chờ hàng đợi về 0, mở Chẩn đoán camera, so sánh số mẫu, p50/p90 và bộ đếm nhánh nhanh/thường. So sánh chất lượng, vùng nhìn 1x, STT, ngày giờ, dấu và số lượng ảnh; thử thay đổi zoom, chạm lấy nét, flash, ánh sáng yếu và vật thể chuyển động. Nếu ảnh mờ hoặc lỗi, tắt công tắc để trở lại cách chụp chuẩn. Kiểm tra Tiêu chuẩn/Chi tiết, bản vẽ và báo cáo, ảnh thu nhỏ, Drive.
- Đã chạy python3 test/native/test_shutter_patch.py: 18 kiểm tra chính sách Java, compile mã chèn với API Camera2 mô phỏng, kiểm tra định tuyến thử nghiệm, idempotence và anchor sai. Đã chạy PhotoIndexTest.kt (gồm lọc nhóm thử nghiệm và 4000 mục đồng thời), RawStagingTest.kt, biên dịch FastPhotos/PhotoIndex/RawStaging/WorkspaceFiles bằng Kotlin với API mô phỏng. Chưa build toàn bộ Flutter/Android, chưa chạy trên Xiaomi, chưa có số liệu giảm độ trễ hoặc xác nhận camera siêu rộng. Mã thư viện Camera2 đối chiếu với tag camera_android-v0.10.11+1 qua nguồn công khai; không có bản plugin thật hoặc Flutter SDK trong môi trường kiểm thử.

---
## Lịch sử V7.10 và các bản trước

# Sitecam Flutter V7.10 – Faster Capture & Page Prefetch

Cập nhật trực tiếp từ V7.9, giữ giao diện Classic, Full FOV 1×, zoom, flash, ba chất lượng JPEG, báo cáo, dữ liệu workspace74 và vùng Drive SITECAM_FLUTTER_V75. Không thay đổi Camera2 patch hay schema đồng bộ Drive.

## V7.10 – cải tiến
- Android: đối với ảnh tạm do camera tạo trong cache, thử hard link từ ảnh gốc sang thư mục nhật ký (Android API 26+). Nếu không hỗ trợ, tự sao chép. Giữ nguyên byte ảnh gốc và chỉ xóa tên file tạm sau khi ghi nhật ký thành công. Không dùng hard link cho ảnh nhập bên ngoài. Chuyển đọc kích thước JPEG sang worker, giảm công việc trên đường chụp. Giữ giới hạn 20 ảnh chờ. Request ID riêng cho mỗi ảnh, dùng lại khi bấm Lưu lại để tránh tạo ảnh trùng nếu phản hồi native bị mất sau khi ghi nhật ký. Chưa bảo đảm phục hồi ảnh chưa được nhận khi app bị đóng đột ngột.
- PhotoIndex có chỉ mục công trình/bản vẽ/ghim, chọn tập nhỏ nhất để lọc, không phải quét toàn bộ ảnh mỗi khi mở ghim. Xem ảnh hiện thumbnail 240px nếu có trước khi ảnh đầy đủ sẵn sàng. Giữ chất lượng ảnh và độ phân giải khi xem đầy đủ.
- PDF: sau khi trang hiện tại render xong và màn hình vẫn mở, chờ 450ms rồi tải trước tối đa một trang lân cận theo chiều chuyển trang. Dùng cache 6 trang/12 MiB hiện có; không chuyển byte ảnh tải trước sang Flutter. Hủy timer khi đổi trang/rời màn hình, không bắt đầu khi màn hình đang bận. Render đã bắt đầu có thể tạm chặn một yêu cầu render mới.
- Cài đặt > Chẩn đoán ống kính: thêm phương thức nhận ảnh link/copy, thời gian đợi worker và thống kê 20 ảnh đã xử lý gần nhất theo chế độ chất lượng: p50/p90 thời gian takePicture, p50 nhận ảnh gốc, p50 xử lý/lưu. Mẫu có thể gồm ảnh từ bản trước; để so sánh đúng hãy chụp 20 ảnh mỗi chế độ sau khi cập nhật. stageMs không gồm ghi nhật ký cuối cùng, queueWaitMs là ước lượng theo đồng hồ hệ thống. Không đổi thông số quang học hay quy trình lấy nét.
- Nghiên cứu Zero Shutter Lag: Android có thể sử dụng khung hình trước thời điểm bấm; không bảo đảm hỗ trợ hay tốc độ trên Mi 10. Chưa tích hợp hoặc bật thêm ZSL; ưu tiên độ tin cậy của ảnh công trường. Chưa có quyền Xiaomi cho camera siêu rộng.

## Kiểm thử và cập nhật
- Đã chạy PhotoIndexTest.kt và RawStagingTest.kt trên JVM: chuyển trạng thái, 4000 mục cập nhật đồng thời, thay đổi chỉ mục, lọc, p50/p90, hard link, xóa nguồn sau khi tạo liên kết, copy, bảo vệ đích đã tồn tại, từ chối file rỗng. Đã biên dịch các module Kotlin thay đổi cùng lớp Android/Flutter mô phỏng. Chưa chạy Flutter analyze/test, chưa build APK hoặc đo trên thiết bị thật. Hard link trên Android có thể bị từ chối, sẽ dùng copy.
- Giải nén và upload toàn bộ vào repo Sitecameflutter, giữ build.yml. Bắt buộc có scripts/RawStaging.kt và scripts/bootstrap.py mới. Không gỡ bản đang chứa dữ liệu thực nếu chữ ký không khớp; sao lưu trước.
- Kiểm thử trên công trình mẫu: chụp 20 ảnh liên tiếp ở chế độ Siêu nhanh, kiểm tra đủ ảnh, STT, dấu, thư viện và mở lại app; xem chẩn đoán p50/p90, link/copy. Mở PDF nhiều trang, chuyển trang liên tục, kiểm tra ghim đúng vị trí. Thử mở ảnh từ ghim, báo cáo, Drive, zoom/flash, chụp ngang/dọc. So sánh V7.9/V7.10 trong cùng ánh sáng, cùng máy, cùng độ phân giải. Không hứa trước số ms cải thiện.

---
## Lịch sử V7.9 và các bản trước

# Sitecam Flutter V7.9 – Performance & Fast Gallery

Cập nhật trực tiếp từ V7.8. Giữ giao diện Classic, Full FOV 1×, chất lượng ảnh, zoom, flash, báo cáo, ghim, package name, workspace74 và thư mục Drive SITECAM_FLUTTER_V75. Không đổi schema đồng bộ hay giới hạn sao lưu. Tối ưu chủ yếu Android.

## V7.9 – thay đổi
- Nhật ký ảnh vẫn ghi xuống đĩa trước khi mở lại nút chụp. Chỉ đọc toàn bộ nhật ký một lần để khởi tạo PhotoIndex trong bộ nhớ, cập nhật sau mỗi lần ghi thành công. Camera lấy summary thay vì quét và gửi toàn bộ danh sách mỗi 2 giây; chỉ cập nhật UI khi revision thay đổi. Tách executor nhận ảnh, xử lý ảnh, đọc file, đọc metadata và nhập ảnh Drive. Không chờ ghi SharedPreferences sau khi journal đã nhận ảnh. Chỉ xóa file tạm do camera tạo trong cache sau khi journal đã ghi; giữ raw nội bộ và JPEG xuất.
- Tránh sao chép bitmap ARGB mutable nếu không cần; cache logo; không đổi chất lượng JPEG hay vùng nhìn. Không bỏ lấy nét, không chụp từ preview, không bật burst giả. Nếu journal từ chối, có nút Lưu lại với metadata gốc giữ trong phiên hiện tại; nếu thoát app trước khi journal nhận thì chưa bảo đảm khôi phục ảnh tạm. Ảnh đã nhận vẫn có hàng đợi bền vững, tối đa 20 ảnh chờ theo cơ chế cũ.
- Danh sách ảnh lấy theo công trình/ghim, thumbnail 240px tạo khi cần, cache JPEG trong cacheDir, dọn theo đợt (mục tiêu 16 MB, có thể vượt giữa hai lần dọn). Mở màn hình xem ảnh ngay và tải ảnh đầy đủ bất đồng bộ, không giảm chất lượng ảnh gốc. Không ghi thumbnail lên Drive.
- Bản vẽ: cache tối đa 6 trang JPEG hoặc 12 MiB trong RAM native, key gồm ID/trang/kích thước/thời gian file; truyền kích thước trang cùng dữ liệu, bỏ decode chỉ để đọc kích thước phía Flutter. Giữ mức render 2400px. Tách render và đọc file khỏi luồng báo cáo/nhập. Không hạ độ nét bản vẽ.
- Đồng bộ chỉ truy vấn danh sách ảnh của công trình/bản vẽ đang đồng bộ; tự động đồng bộ ưu tiên khoảng nghỉ (ít nhất 5 giây kể từ lần chụp gần nhất, debounce 6 giây khi xử lý xong, vẫn kiểm tra định kỳ 30 giây). Phiên sync đã bắt đầu không bị ngắt khi chụp. Giữ xác minh SHA-256 và xử lý xung đột; không đổi dữ liệu Vercel cũ.
- Cài đặt > Chẩn đoán ống kính: thời gian thực đo camera takePicture, nhận raw vào journal (stageMs), render JPEG và tổng xử lý/lưu (ms). stageMs không gồm lần ghi journal cuối cùng; processMs gồm render và lưu thư viện, không gồm thời gian đợi worker. Chưa đo thực tế trên điện thoại.

## Kiểm thử
- Đã chạy PhotoIndexTest.kt bằng kotlinc/JVM: chuyển trạng thái pending/saved/error/local, thử lại, cập nhật trùng, lọc theo công trình/bản vẽ/ghim, mới nhất, STT và 4000 mục cập nhật đồng thời. Biên dịch FastPhotos.kt, PhotoIndex.kt và WorkspaceFiles.kt bằng Kotlin với API Android/Flutter mô phỏng (không phải Android SDK thực). Python/YAML và ZIP kiểm tra tĩnh. Chưa chạy Flutter analyze/test hoặc build APK trên SDK thật.
- Trên Mi 10: cài cùng chữ ký, chọn Siêu nhanh, chụp 10 ảnh rồi kiểm tra số ảnh đầy đủ. So sánh V7.8/V7.9 cùng cảnh và ánh sáng. Gửi chẩn đoán thời gian ms; thử Tiêu chuẩn/Chi tiết, dọc/ngang, zoom, flash, ảnh từ ghim, mở danh sách ảnh, chuyển PDF qua lại và kiểm tra ảnh/ghi chú đồng bộ trên công trình mẫu.
- Upload toàn bộ nội dung ZIP vào thư mục gốc repository Sitecameflutter, giữ build.yml. Cần scripts/PhotoIndex.kt và scripts/bootstrap.py mới; không chỉ upload riêng FastPhotos.kt. Nếu APK khác chữ ký không gỡ app có dữ liệu chưa sao lưu. Camera siêu rộng vật lý vẫn chưa được cấp quyền Xiaomi.

---
## Lịch sử V7.8 và các bản trước

# Sitecam Flutter V7.8 – Classic Report, Zoom & Flash

Cập nhật từ V7.7. Không đổi package, vùng Drive V75, khóa workspace74, định dạng ảnh hoặc cấu hình camera Full FOV. Giữ patch_camera.py và sửa lỗi DXF.

## Nội dung V7.8
- Camera: thanh zoom liên tục từ 1× đến tối đa 10× nếu thiết bị hỗ trợ; mức tối đa thực tế theo API camera. Các nút nhanh 1×, 2×, 5× và chụm hai ngón, cập nhật phần cứng khi kéo; chỉ giữ yêu cầu zoom mới nhất trong hàng đợi. Chụp chờ lệnh zoom đang xử lý hoàn tất. Nếu thiết bị hỗ trợ zoom dưới 1× thì giữ nút riêng. Flash dạng đèn liên tục bật/tắt ở góc trên trái khung ngắm, báo nếu không hỗ trợ. Không thay đổi quy trình xử lý JPEG nền hoặc crop của V7.7.
- Cửa sổ xác nhận báo cáo theo V6.9.2: chọn toàn công trình / bản vẽ, lọc tổ đội, số ghim, thống kê nhà thầu, hai ngôn ngữ (Trung, Việt, Anh), tên công trình, công ty, người lập, sắp xếp, chất lượng. Mặc định Trung–Việt, lưu lựa chọn. Không sửa tên công trình trong dữ liệu khi đổi tiêu đề báo cáo. Chưa hỗ trợ API dịch tự động; nội dung ghi chú và tên riêng giữ nguyên.
- PDF A4, JPEG từng trang và in Android cùng mẫu: mặt bằng có số ghim theo từng trang bản vẽ, tùy chọn thống kê nhà thầu (đếm ghim duy nhất), danh mục bốn cột STT / ảnh hiện trạng-cải thiện xếp dọc / mô tả / chi tiết. Thời gian, trạng thái và độ nghiêm trọng lấy từ dữ liệu ghim. Ngày hoàn thành chỉ tự ghi khi chuyển từ chưa cải thiện sang đã cải thiện trong editor; dữ liệu cũ thiếu ngày để trống. Ghi chú rất dài có thể cần kiểm tra lại vì bố cục cố định chưa có trang tiếp nối. Báo cáo ảnh vẫn lưu JPG từng trang trong Download/Sitecam, không ZIP. Chưa tái tạo đầy đủ các chỉ số thống kê nâng cao, mã QR, dịch tự động hoặc tự tải báo cáo lên Drive như Web. PDF và ảnh yêu cầu Android 10+ như V7.7; in phụ thuộc dịch vụ in.
- Giữ nguyên thiết kế ghi chú ghim V7.7. Không có quyền Xiaomi mới; không tạo mức 0.6× giả.

## Cập nhật và kiểm thử
Upload toàn bộ ZIP đã giải nén vào thư mục gốc Sitecameflutter, giữ workflow build.yml hiện tại. Đảm bảo scripts/patch_camera.py và scripts/bootstrap.py được tải lên. Không gỡ bản chứa dữ liệu thật nếu chữ ký APK không khớp. Kiểm thử zoom 1–10, chụm hai ngón, flash, ảnh chụp thực tế, báo cáo cùng ghim nhiều ảnh, lọc tổ đội, hai ngôn ngữ, thống kê và in. Kiểm tra nội dung dài, mặt bằng ngang/dọc, ảnh trước/sau và độ nét trên PDF.

Kiểm tra trong môi trường tạo ZIP: Kotlin SitecamReports.kt được biên dịch với các lớp Android mô phỏng, kiểm thử nhóm bản vẽ và đếm ghim duy nhất/thống kê (pass), Python syntax, YAML, tính toàn vẹn ZIP. Chưa có Flutter/Android SDK để chạy build APK hoặc kiểm thử trên điện thoại, chưa kiểm tra bố cục PDF thực tế. Camera 1× Full FOV vẫn cần xác nhận phần cứng.

---

# Sitecam Flutter V7.7 – Full FOV & Ghim cổ điển (Android)

Cập nhật từ V7.6.1, giữ bản sửa DXF. Không đổi package name, khóa workspace, vùng đồng bộ Drive V75 hay dữ liệu ảnh cũ.

## Cập nhật
- Giải nén ZIP, tải toàn bộ nội dung vào thư mục gốc GitHub hiện tại, ghi đè các file trùng tên. Đặc biệt phải có `scripts/patch_camera.py` và `scripts/bootstrap.py`. Giữ `.github/workflows/build.yml` đang dùng.
- GitHub Actions sẽ chạy `bootstrap.py`, giải quyết camera_android 0.10.11+1 và tạo bản sao cục bộ trong `.build/sitecam_flutter/sitecam_camera_android`, vá đúng phiên bản đã ghim rồi dùng dependency override tại thư mục build. Không chỉnh sửa pub cache. Nếu mã thư viện khác dự kiến, dừng build với thông báo lỗi. Phương án này dành cho ứng dụng chụp ảnh tĩnh, chưa hỗ trợ quay video bằng cấu hình đã vá.
- Chọn chất lượng tại Cài đặt dấu ảnh: Siêu nhanh / Tiêu chuẩn (mặc định) / Chi tiết. Kích thước JPEG 4:3 và preview được chọn từ danh sách Android Camera2. Nếu không hỗ trợ 4:3, ưu tiên bảo toàn ảnh nguồn thay vì crop; tỷ lệ và kích thước thực tế có thể khác mục tiêu. Không đảm bảo góc nhìn chính xác trên mọi HAL.
- Đóng dấu ảnh Android theo hàng đợi cũ, xoay EXIF và resize tỷ lệ thuận; không crop. Giữ ảnh gốc. Chẩn đoán hiển thị kích thước preview, ảnh gốc/ảnh xuất gần nhất, active array và các kích thước JPEG được hỗ trợ.
- Chạm ghim để thấy ba nút chụp lỗi, chụp cải thiện, xóa; ảnh thu nhỏ và ghi chú. Chạm ngoài hoặc sau 7 giây để ẩn. Ghi chú nền xanh đậm có năm trường như V6.9.2, Enter chuyển mục. Lưu repeats (1–30), repairDays (1–365), severity, contractor/team, deadline, trạng thái đã cải thiện. Chỉ xóa ghim chưa liên kết Drive và không có ảnh; không xóa dữ liệu công trình đang dùng. Ghim cũ được giữ nguyên; trường bổ sung có giá trị mặc định khi mở editor. Các trường được giữ trong snapshot đồng bộ Flutter và đưa vào báo cáo.

## Kiểm thử trên điện thoại
1. Chụp ở 1× cùng vị trí, giữ điện thoại cố định, đủ ba chế độ, so sánh với ứng dụng camera gốc/Today Watermark Camera. Chẩn đoán kiểm tra preview và nguồn JPEG. Nếu kích thước không đúng 4:3, gửi báo cáo chẩn đoán và ảnh gốc không qua ứng dụng chat.
2. Chụp liên tục 10 ảnh ở chế độ Siêu nhanh, kiểm tra đủ số ảnh, STT và dấu. Thử xoay ngang/dọc.
3. Tạo ghim, chạm ghim, nhập năm trường (thử Enter), lưu và mở lại; kiểm tra xem ảnh, chụp lỗi/cải thiện, lọc tổ đội, xuất báo cáo. Kiểm tra ghim ở mép bản vẽ và khi zoom.
4. Đồng bộ trên công trình mẫu, kiểm tra trường mới không mất khi tải về. Không dùng bản Flutter để ghi đè Sitecam Web cũ. Camera siêu rộng Xiaomi vẫn chờ cấp quyền.

Kiểm tra tại môi trường tạo ZIP: cú pháp Python, YAML, cấu trúc dấu ngoặc và 6 phép thử Java cho hàm chọn kích thước (lớp Size mô phỏng). Chưa có Flutter/Android SDK để biên dịch toàn bộ, chưa chạy Dart test hoặc kiểm thử phần cứng. Các mục tiêu độ phân giải/tốc độ chưa được xác nhận trên Mi 10.

---

## Tài liệu phiên bản trước (tham khảo)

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

## V7.19 — Dashboard chất lượng / Contractor issue management

Mở Mặt bằng & ghim ảnh > Công cụ công trình > biểu tượng biểu đồ. Chọn toàn bộ công trình hoặc bản vẽ, nhà thầu, và thời gian phát hiện: tất cả / hôm nay / tuần này (thứ Hai đến hôm nay) / tháng này. Dashboard là ảnh chụp dữ liệu nội bộ tại thời điểm mở, không tự ghi Drive. Đồng bộ toàn công trình trước khi mở lại nếu cần dữ liệu mới nhất. Nút làm mới đọc lại metadata ảnh; không phải đồng bộ mạng.

- Một lỗi = một cặp ID bản vẽ / ID ghim có ghi chú, ảnh đã lưu nội bộ/thư viện hoặc trạng thái đã cải thiện. Không tính ghim trống; ảnh chưa xử lý thành công chưa dùng làm bằng chứng. Không đếm ảnh hiện trạng/cải thiện thành nhiều lỗi.
- Đã cải thiện theo trường resolved hiện có (không suy diễn từ ảnh). Quá hạn khi ngày hạn nhỏ hơn ngày hiện tại và chưa cải thiện. Sắp đến hạn = hôm nay đến ba ngày tiếp theo, chưa cải thiện. Lỗi tái phạm = repeats > 1. Thiếu ngày hợp lệ không tự coi là quá hạn. Nhóm không có nhà thầu không xếp hạng.
- Bộ lọc kỳ là ngày phát hiện; tình trạng là hiện tại, không phải tình trạng tại cuối kỳ lịch sử. Biểu đồ hoạt động cho thấy lỗi mới và lỗi hiện đã cải thiện có ngày hoàn thành, trong kỳ đã chọn (7 ngày gần nhất nếu chọn tất cả). Không thể phục dựng lịch sử tồn đọng, các lần mở lại hoặc lỗi đã xóa từ dữ liệu hiện tại.
- Điểm xử lý lỗi tham khảo = 50 × số đã cải thiện/tổng + 30 × số tuân thủ hạn/tổng + 20 × số không tái phạm/tổng. Tuân thủ hạn = lỗi mở có hạn chưa qua hoặc đã cải thiện có ngày hoàn thành không muộn hơn hạn, không nằm trong tương lai. Thiếu hạn hoặc ngày hoàn thành hợp lệ không được điểm thành phần đúng hạn. Không có lỗi thì không có điểm. Điểm không đánh giá mật độ lỗi theo khối lượng/nhân lực, không phải điểm nghiệm thu hoặc KPI chính thức; trọng số là đề xuất mặc định, chưa cho chỉnh. Phân bố A–D riêng, chưa đưa trọng số mức độ vào điểm.
- Nhấn dòng lỗi để xem ghi chú và ảnh đúng bản vẽ/ghim. Bộ lọc trạng thái/mức độ chỉ lọc danh sách lỗi; PDF tổng hợp áp dụng bộ lọc thời gian, bản vẽ, nhà thầu. PDF gồm tổng quan và bảng nhà thầu, 15 dòng mỗi trang, chọn hai ngôn ngữ, mặc định theo cấu hình báo cáo hiện tại. Lưu Download/Sitecam (Android 10+). Không xuất toàn bộ lịch sử hoặc ảnh trong báo cáo dashboard; báo cáo chi tiết cũ vẫn còn.
- Dashboard và PDF mới là tính năng Android native; Web Bridge V7.16 không đổi, iOS/web Flutter chưa hỗ trợ. Không sửa cấu trúc workspace74, SITECAM_FLUTTER_V75, package, camera, watermark, Drive hoặc PDF detail. Bootstrap tự sao chép QualityDashboard.kt.
- Kiểm thử thực hiện: QualityDashboardTest.kt (10.000 ghim/50 nhà thầu, dữ liệu lỗi, phân kỳ, tính điểm, chống đếm trùng); Kotlin WorkspaceFiles và SitecamReports biên dịch với API mô phỏng; kiểm tra phân trang 50 nhà thầu (15/15/15/5), dự án trống và nhóm báo cáo cũ. Chưa có Flutter SDK/Android SDK thực nên chưa chạy test Dart/widget, build APK hoặc render PDF thật. Cần kiểm tra trên thiết bị trước khi triển khai toàn bộ công ty.

## V8.0.0 — Android stability preview / On dinh va phuc hoi

- Capture intent is persisted before raw transfer; `staging` is included in pending counts. Copy writes to `raw.jpg.part`, syncs and renames; hard-link remains the fast path on supported devices. On restart, resume unfinished staging from the committed raw or available original; verify expected length. Never delete unknown/orphan or corrupt journal directories. An interrupted job with no recoverable source is an error, not a false success. A previously reported staging failure can be retried from the queue. This is not a complete power-loss or corruption guarantee (length check, not content hash).
- JPEG rendering syncs output before rename; MediaStore publication must return success before marking saved. Existing URI query failures are errors rather than automatic duplicate inserts. The insert-to-journal gap remains; duplicate gallery rows are still possible after abrupt termination.
- Startup diagnostics include recovered staging count, missing/corrupt journal counts, and completion of scan. Old orphan images are preserved but not automatically assigned to a project. Capture button waits until scan is finished; pending processing continues separately. Workspace JSON that fails basic shape validation is not replaced with empty data: editing and Drive auto-sync are blocked. No schema migration or Drive protocol change.
- Build version 8.0.0+21; package, storage directories and workspace74 key unchanged. Web V7.16 remains compatible at the protocol level, not re-tested against live Drive. No new iOS camera, Web dashboard or multi-user retention policy.
- Manual CI template `setup/verify-v8.yml` (copy to `.github/workflows/verify-v8.yml` separately; do not replace existing build.yml). Runs camera patch checks, Flutter analyze/test, Android debug and Flutter Web builds. Debug signing may differ from installed app. Do not uninstall production app to install a verification build.
- `setup/KIEM_THU_V8.md` lists device acceptance tests. JVM raw recovery and index tests passed, including 4,000 concurrent rows; Android Kotlin compiled against stubs; camera patch test passed. Dart tests and full APK build require Flutter SDK, not available in this environment. Device, OAuth and live Drive tests remain mandatory. Additional journal sync and file sync may increase latency; benchmark rather than assume faster. App termination before initial intent or loss of cache source cannot be recovered reliably. Existing Drive-import crash handling is unchanged.

## V8.1.0 — Backup, restore & storage (Android preview)

- Camera tools > **Sao lưu & dung lượng**. View internal photo/journal, drawing, logo and regenerable thumbnail sizes plus free storage. Clear only JPEG thumbnails from `sitecam_thumbs79`; do not use Android Clear data/cache as a recovery procedure.
- Export ZIP via Android document picker. Includes `workspace74` project/drawing/pin metadata, all completed internal photos (`photo.jpg`, available `raw.jpg`, `job.json`), drawing files and custom logos, plus selected camera/watermark/report/language settings. Does not contain Google credentials/tokens, sync base hashes, exported gallery-only images/reports, or thumbnails. Drive folder links in project metadata remain; archive is NOT encrypted or signed. Store it privately. SHA-256 detects accidental corruption, not authenticity. Export refuses unsettled/error/orphan photo jobs, corrupt journals, partial files, missing drawings or invalid metadata. Existing files are not deleted.
- ZIP uses an allowlisted relative path manifest `manifest.scb` with size and SHA-256 for each payload. Streaming create and verify; actual SAF destination is read back and checked against the local ZIP. Verify action checks archive integrity, not whether it can be restored into a particular device. Limit 8 GiB uncompressed, 60,000 entries; requires temporary storage and a document provider supporting read-back. A failed write can leave an incomplete document; do not use it. Large backups temporarily need roughly their size in cache; restore also needs extraction space. Camera and auto-sync pause during screen use; no automatic scheduled backups.
- Restore only to an empty local workspace and empty native stores (prefer a separate test/new device). Never uninstall or clear existing data just to restore. Validate ZIP, stage in private files, remove device-specific gallery URIs from journals and mark restored photos `local`. After successful staging, close, force-stop in Android Settings, then reopen. Startup moves only into empty destinations with an idempotent restore marker, commits workspace/preferences last, clears local sync ancestry and disables Drive auto-sync/sign-in flags. Sign in explicitly afterward, compare with existing Drive data before syncing; missing base may require manual conflict handling. Restored photos are available in Sitecam, not automatically copied to the system gallery. Startup checks the workspace digest seen by legacy SharedPreferences on both Dart and native sides before editing is allowed. A partial restore failure blocks startup and preserves staged data; no overwrite or automatic rollback. This is not a full power-loss guarantee.
- Package, `workspace74`, Drive protocol and directory names unchanged. V8.0 camera, report and dashboard behavior retained; startup now waits for the restore check before starting photo recovery. Web V7.16 unchanged. Android only; no iOS/Web backup yet. Private file picker and storage API require actual Android testing.
- Native tests: `kotlinc scripts/BackupArchive.kt test/native/BackupArchiveTest.kt -include-runtime -d /tmp/sitecam-backup-test.jar && java -jar /tmp/sitecam-backup-test.jar`. Passed ZIP round trip, hash mismatch, missing file, traversal, invalid/duplicate manifest, truncated ZIP, rejecting nonempty destination, interrupted restore and repeated restart. BackupFiles.kt compiled with mocked Android/JSON API; full Flutter Analyze, APK build and device backup/restore are NOT verified. See `setup/KIEM_THU_V81.md`.


# SITECAM V8.3.2 – Phân loại lỗi, sửa đổi tên, giao diện mặt bằng

## Flutter Android
- Ghi chú ghim: An toàn (đỏ #D9262B), Chất lượng (xanh đậm #174A87), chưa phân loại (xám #64748B). Ghim cũ và ghim mới chưa được chọn loại vẫn là chưa phân loại, không suy đoán loại lỗi. Viền xanh lá thể hiện đã cải thiện, không đổi màu phân loại. Dữ liệu `issueType` đi cùng metadata ghim qua đồng bộ hiện tại, không đổi ID hoặc schema phiên bản.
- Bộ lọc mặt bằng kết hợp tổ đội và loại lỗi. Báo cáo chi tiết thêm loại lỗi và màu mặt bằng; Dashboard và báo cáo tổng hợp vẫn đếm tất cả loại lỗi, chưa tách điểm an toàn/chất lượng, bộ lọc mặt bằng không tự lọc báo cáo.
- Khu vực thi công là nội dung nhập thủ công, lưu trên thiết bị và dùng cho mọi ảnh, không bị thay bằng tên PDF/trang/ghim, không bị xóa khi thoát ghim hoặc đổi công trình. Khi nâng cấp, chỉ xóa nội dung khu vực cũ nếu khớp chính xác chuỗi tự sinh từ ghim hiện tại; nếu không khớp, sửa thủ công một lần. Không sửa ảnh đã chụp.
- Hộp thoại đổi tên/thêm công trình và đổi tên bản vẽ sở hữu controller tới lúc dispose; không giải phóng controller ngay khi pop. Hộp thoại cài đặt dấu chờ hoàn tất reverse transition trước khi dispose. Camera và mặt bằng không co lại khi bàn phím trong dialog mở. Ghi chú có vùng cuộn, nút Hủy/Lưu cố định, không tự bật bàn phím.
- Bố cục theo ảnh Sitecam cũ: nút thư mục mở/thu gọn, hàng link, đọc/mở thư mục, danh sách PDF/DXF, nhập một hoặc toàn bộ, chọn công trình, chọn bản vẽ, thanh icon, phân trang. Nút `...` mở Dashboard, Google Drive, in. Icon thư mục có đồng bộ riêng. Link đã liên kết không tự đổi sang thư mục khác qua ô nhanh; dùng quản lý Drive. Không tự tạo thư mục Drive từ icon đọc thư mục. Giữ chức năng PDF/DXF, pin capture, ảnh nhanh, báo cáo, backup.

## Web
- Cầu nối dữ liệu Flutter hiển thị cùng màu ghim và loại lỗi, lịch sử nhận biết thay đổi loại. Web vẫn sửa ghi chú/trạng thái nhưng chưa cho đổi loại lỗi. Web cũ ngoài màn hình dữ liệu Flutter không đổi.

## Cập nhật an toàn
1. Sao lưu công trình, không xóa dữ liệu ứng dụng. Giải nén gói Flutter vào repository Sitecameflutter, giữ nguyên .git, .github/workflows/build.yml, khóa ký và OAuth hiện có. Gói bao gồm workflow kiểm thử và mẫu build ký tại setup/build-signed.yml. Không tải Web vào Flutter.
2. Summary: Update Sitecam Flutter V8.3.2. Commit, Push origin. Chạy Verify Sitecam V8.3.2 (manual) và workflow APK đang sử dụng. Không gỡ ứng dụng để cài debug khác khóa ký.
3. Web: cập nhật gói Web vào repository Sitecam Web riêng nối Vercel, giữ biến môi trường và cấu hình tùy chỉnh. Không cần Web mới nếu chỉ kiểm thử Android.

## Kiểm thử
- Đã chạy Node: bridge, bridge_write, quality, history, category. Chromium offline với dữ liệu Drive mô phỏng: màu ghim chất lượng, báo cáo, bộ lọc, lịch sử, xem ảnh và không ghi Drive. Java: 18 điều kiện màn trập, patch idempotence. Kotlin/JVM: PhotoIndex, gồm 4000 cập nhật đồng thời và bộ đếm ghim. Python AST, YAML phiên bản.
- Đã thêm widget test Flutter cho đổi tên lặp lại và lưu phân loại lỗi khi bàn phím mở; chưa chạy do môi trường không có Flutter/Dart SDK. Chưa compile APK hoặc Kotlin report/backup với Android SDK. Lỗi màn hình đỏ được xử lý theo nguyên nhân khả dĩ từ lifecycle, chưa có stack trace đầy đủ và chưa xác nhận trên máy thật.
- Test trên công trình thử nghiệm: đổi tên 3 lần rồi đóng/mở; chạm dấu nhập Nhà xưởng, chọn hai PDF khác nhau và chụp từ ghim; xác nhận tên khu vực không đổi và số ảnh khớp ghim; chọn an toàn/chất lượng, mở bàn phím và lưu; đánh dấu cải thiện; thử lọc, đồng bộ 2 máy; thử nhập PDF/DXF từ Drive; xuất PDF.
