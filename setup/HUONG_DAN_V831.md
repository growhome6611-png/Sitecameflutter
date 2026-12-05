# SITECAM FLUTTER V8.3.1 - HUONG DAN CAP NHAT VA KIEM THU

## Cap nhat
- Chi Flutter thay doi (Android). Dung goi Sitecam_Flutter_V8.3.1_Full_Source.zip; Web V8.3 giu nguyen. Goi FULL co ca hai repository, khong tron hai thu muc.
- GitHub Desktop > Sitecameflutter > main > Repository > Show in Explorer. Sao chep noi dung ZIP da giai nen, dan de va giu `.git`, `.github/workflows/build.yml` cu, cau hinh OAuth va khoa ky. Workflow `sitecam-v83-verify.yml` la workflow kiem thu thu cong, co the cap nhat; khong thay build.yml.
- Changes > Summary: Update Sitecam Flutter V8.3.1 > Commit to main > Push origin. Vao Actions kiem tra build APK. APK debug cua workflow kiem thu co the khac khoa ky. Khong go ung dung dang co du lieu de cai APK khac chu ky.
- Kiem thu tren cong trinh thu nghiem rieng. Sao luu truoc khi nang cap.

## Kiem thu tren Android
1. Cham vao cum dau tren camera, bat/tat logo, ten cong trinh, khu vuc, noi dung thi cong, nguoi phu trach, nguoi giam sat, ghi chu, thoi gian, STT va mat bang. Sua noi dung, Luu. Kiem tra camera va anh luu. Tat mat bang neu muon; bat lai va chup tu ghim. Khong thay doi toa do ghim.
2. Mo Mau dau nang cao, thu nen dam/ban trong suot/trong suot, chieu rong, logo, chu, mau va keo vi tri. Luu hai mau. Chon mau dau nhanh de doi mot cham. Khi da chon cong trinh/ghim, doi mau khong doi ID cong trinh/ghim; noi dung vi tri tu ghim duoc giu.
3. Chup thu anh thuong co STT 10. Mo PDF trang 2, zoom, tao hoac chon ghim 1. Bam Chup loi. Kiem tra camera hien 1 va JPEG cung 1; tu dong quay lai trang 2, ghim 1, dung khung zoom/pan neu cung huong man hinh.
4. Chon Chup anh cai thien cua ghim 1, JPEG van hien 1. Chup nhieu anh tren cung ghim; khong ghi de anh cu. Sang ghim 2 va kiem tra so 2. Quay ve camera thuong, STT tu bo dem rieng. Khong sua STT cua anh da chup tu phien ban cu.
5. Ngat mang, chup anh tu ghim, kiem tra tro lai mat bang sau khi nhan vao hang doi; xem lai sau khi xu ly xong. Neu luu loi, bam Luu lai, khong roi camera truoc khi tiep nhan duoc anh. Kiem tra dong bo sau khi co mang.
6. Thu tieng chup khi bat/tat, che do im lang, camera truoc/sau va chup lien tiep. Anh thuong van o man hinh camera. Kiem tra khong co am thanh kep do driver.
7. Chup ngang/doc o 1x, zoom, flash, xuat PDF, dashboard, backup/restore, dong bo Web V8.3. Chay Verify Sitecam V8.3.1 (manual) tren Actions neu muon analyze/test va build debug.

## Gioi han
- Day la ma nguon thu nghiem, chua co Flutter SDK de build APK hoac chay Dart test. Kiem tra JVM va Camera2 patch da dat. Khong co benchmark tren dien thoai, chua test Drive that.
- Dau moi va tieng chup chi duoc sua o Android. Co the co sai khac hien thi do font, chieu ngang/dai, driver. Mau poster khong che anh, GPS va thoi tiet chua them. Khong thay doi cau truc dong bo, khong tu an mat bang dinh vi.
