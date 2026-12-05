# Sitecam V8.0 - kiem thu truoc trien khai

Ban thu nghiem on dinh Android. Khong phai ban phat hanh da kiem dinh.

## Chuan bi
- Sao luu cong trinh va anh len Drive; kiem tra mot ban ve va mot anh tu thiet bi thu hai.
- Dung cong trinh thu rieng, khong dung du lieu dang thi cong de thu force-stop.
- Khong go APK cu hay xoa du lieu ung dung. Cap nhat APK cung package va cung khoa ky.
- Giu workflow build.yml hien co. Co the sao chep setup/verify-v8.yml vao .github/workflows/verify-v8.yml, vao Actions > Verify Sitecam V8 (manual) > Run workflow. Day la workflow kiem thu, APK debug co the khac khoa ky; khong cai de len du lieu that neu khac khoa.

## Bang kiem tra tren thiet bi
| STT | Thao tac | Tieu chi dat |
|---|---|---|
| 1 | Build APK va cai cap nhat | Giu nguyen danh sach cong trinh, ban ve, ghim va anh |
| 2 | Chup 20 anh Sieu nhanh | Du 20 anh, khong trung ID, dong dau dung |
| 3 | Force-stop khi con anh cho xu ly; mo lai | Anh da duoc ghi nhat ky va con raw duoc xu ly tiep |
| 4 | Force-stop khi dong dau hoac luu thu vien | Kiem tra anh noi bo va thu vien, ghi lai neu trung anh |
| 5 | Tat mang, chup anh, mo mang lai | Anh van xem duoc, dong bo khi ket noi lai |
| 6 | Hai thiet bi cap nhat hai ghim | Khong mat anh hay ghi chu |
| 7 | Web V7.16 va Android V8 sua cung ghim | Phat hien xung dot, khong ghi de im lang |
| 8 | Zoom PDF A0/A1, doi trang, xem ghim | Dung toa do ghim, khong treo |
| 9 | Xuat bao cao Trung-Viet | Anh, thong ke, noi dung dung |
| 10 | Dashboard chat luong | Dem dung so ghim, qua han, tai pham |
| 11 | Chan doan camera | Ghi capture P50/P90, stage P50, process P50; so sanh cung chat luong voi V7.19 |

## Gioi han
- Khong dam bao phuc hoi neu bi dung tien trinh truoc khi ghi intent hoac nguon cache da bi xoa. Thu muc cu thieu nhat ky duoc bao cao va giu nguyen, khong tu gan sai vao cong trinh. Khong xoa cache/du lieu de sua loi.
- Khong dam bao chong trung MediaStore neu dung dung luc insert thanh cong nhung chua luu URI. JPEG noi bo van la nguon phuc hoi.
- Khong dam bao chong mat du lieu khi mat dien vat ly. Hai lan ghi nhat ky va fsync khi sao chep co the tang do tre; do tren may that.
- Nhap anh Drive, iOS, Web dashboard, dong bo Drive thuc te chua duoc thu nghiem trong dot nay.
