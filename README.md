# Sitecam Flutter V7.2 – Camera2 + camera hệ thống

## Cap nhat GitHub
Giai nen goi cap nhat, upload cac thu muc assets, lib, scripts va pubspec.yaml, README.md vao ROOT repository. Giu nguyen .github/workflows/build.yml hien tai. Commit vao main; Actions tu chay. Tai artifact sitecam-flutter-android-debug, giai nen APK. Neu Android bao chu ky khong khop, ban debug GitHub moi co the dung khoa khac. Sao luu anh/du lieu can giu truoc khi go ban pilot cu. Khong go Sitecam Web.

## Thay doi
- Flutter camera_android (Camera2), thay CameraX tren Android; iOS/web van dung plugin mac dinh.
- Native Android diagnostic: model, OS, camera ID public, physical-only, focal length, sensor size, logical camera and zoom ratio range. Physical-only ID is diagnostic only: no direct open implemented.
- Giao dien camera nen trang, nut chup tron vien den, thanh ong kinh gon, thong bao luu anh tu an. Khung preview van theo camera, chua ep ti le 4:3.
- Cai dat ten cong trinh, vi tri, bat/tat dau anh; luu local, STT local. Chup anh hoac chon anh tu thu vien, them logo Dong Hui, ngay gio xu ly, STT va noi dung; luu anh co dau PNG; khong dau giu anh goc. Ngay gio nhap anh la ngay gio xu ly, khong phai EXIF goc.
- Ban web chi xem truoc anh moi nhat; luu thu vien chi mobile.

## Kiem thu
1. Mo camera, chon cac camera sau, thu zoom toi thieu; khong gan nhan 0.5x gia neu khong duoc ho tro. Neu thay ong kinh phu, chup cung vi tri de so sanh truong nhin.
2. Bam i, sao chep toan bo chan doan Camera2. Can biet model va public/physical-only ID de quyet dinh cach tiep theo.
3. Thu luu anh co dau va khong dau, xoay ngang/doc, thu nhap anh va khoi dong lai de kiem tra cau hinh. PNG co the lon/cham hon JPEG.
4. Chua co Flutter SDK/Android SDK trong moi truong tao goi: chua chay flutter analyze/build, chua kiem thu thiet bi. Kiem tra Actions va log neu loi.

## Gioi han va lo trinh
Day la ban pilot, khong thay the Sitecam V6.9.2. Chua chuyen quan ly nhieu cong trinh, PDF/DXF, ghim, ghi chu/anh cai thien, loc to doi, bao cao/in PDF, Drive/OAuth/dong bo, offline hang doi, ngon ngu, dau mat bang. Khong doc/ghi Drive; khong sua repository Sitecam web. Camera2 khong dam bao truy cap ong kinh bi OEM gioi han. Can xac nhan camera truoc, sau do port chuc nang va kiem thu tuong thich du lieu cu.

## V7.2 - Camera may (Android)
- Nut Camera may - thu goc rong mo camera he thong qua image_picker; Sitecam nha camera truoc khi goi, nhan anh ve, dong dau va luu theo cai dat hien tai. Khong tao zoom 0.6x gia.
- Chon 0.5x/0.6x trong camera he thong neu co; tuy ROM, che do chup qua intent co the khong cho phep ong kinh phu. Neu khong co, mo camera goc tu man hinh chinh, chup sieu rong, quay lai Sitecam va chon anh tu may.
- Kiem thu ca thao tac huy, quay lai preview, chon anh, dong dau, va khoi phuc anh neu Android huy Activity khi thieu RAM (retrieveLostData). Chua kiem thu SDK hoac dien thoai.
- Khong thay doi cau hinh build, package ID, hay Google Drive.

## V7.3 - Native Camera Engine (pilot)
- Cap nhat tat ca file trong ZIP vao thu muc goc repo, dac biet scripts/LegacyCameraActivity.kt moi. Giu workflow cu. Package ID khong doi.
- Bam i > Quet chuyen sau. Sitecam nha preview, thu Camera2 open tren tung ID cong khai, sau do Camera1 open tren tung ID ma API Camera1 liet ke; ghi HFOV/VFOV, tieu cu, loi. Physical-only ID van chi doc metadata, khong open truc tiep. Khong quet ID tuy y, khong gia mao package, khong vuot quyen OEM. Camera1 cu co the chi thay 2 camera giong Camera2.
- Nut Camera1 Native: lan dau quet, dong bao cao, bam lai nut, chon ID da OPEN OK. Mo man hinh chup native trong cung app; chup JPEG ve pipeline dong dau/luu V7.2. Man hinh thu nghiem co dinh doc, uu tien 4:3 neu driver ho tro, chua dong dau live tren man hinh Camera1. Chua xac nhan goc nhin driver bao la ong sieu rong; so sanh bang cach che tung ong kinh.
- Nut Camera may giu lai du phong. SDK Xiaomi chua tich hop, can tai lieu/SDK va quyen chinh thuc. Khong co nut 0.6x neu khong co ong kinh thuc.
- Neu ca hai API chi thay ID 0/1, co the dung ADB de so sanh camera dang mo cua Today Watermark Camera (khong can root). Tren PC cai Android SDK Platform Tools, bat USB debugging, ket noi dien thoai cua minh, chap nhan RSA. Mo Today Watermark Camera o 1x, chay `adb shell dumpsys media.camera > camera_1x.txt`, doi sang goc rong, chay `adb shell dumpsys media.camera > camera_wide.txt`. Chi chia se dong Active Camera Clients va ID lien quan, tranh thong tin rieng tu. Log co the khong hien physical ID tuy ROM. Tat USB debugging sau khi xong.
- Chua chay Flutter analyze/build hay test Android; chi kiem tra cu phap Python, goi ZIP va file cau hinh. Chua port chuc nang ban ve/Drive. Khong thay the ban cu.
