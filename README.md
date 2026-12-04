# Sitecam Flutter V7.1 – Camera2 + camera UI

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
