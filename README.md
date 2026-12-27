# HomeGesture-TS

Ứng dụng TrollStore gọn nhẹ viết bằng **Objective-C / UIKit** và biên dịch qua **Theos**, tập trung duy nhất vào việc bật/tắt **Home Gesture** an toàn trên iPhone có nút Home.

## Tính năng
- **Tự động nhận diện dòng máy (Allowlist)**:
  - **iPhone dòng Plus có nút Home** (`6 Plus`, `6s Plus`, `7 Plus`, `8 Plus`) → áp dụng cử chỉ **iPhone XS Max** (`ArtworkDeviceSubType = 2688`).
  - **iPhone thường có nút Home** (`6`, `6s`, `SE 1`, `7`, `8`, `SE 2`, `SE 3`) → áp dụng cử chỉ **iPhone X / XS** (`ArtworkDeviceSubType = 2436`).
  - **Các máy đời mới hơn** (iPhone X/XR/XS/11/12/13/14/15/16+, iPad...) → tự động nhận diện **Không hỗ trợ** và khóa nút bật.
- **Root Helper (`homegesturehelper`, UID 0)**:
  - Ghi trực tiếp `com.apple.MobileGestalt.plist` bằng quyền `root`, định dạng **Binary Plist** (`NSPropertyListBinaryFormat_v1_0`), giữ nguyên quyền `root:wheel` (`0644`) và kiểm tra toàn vẹn trước khi ghi đè nguyên tử (`rename`).
  - Khởi động lại cả `backboardd` và `SpringBoard` khi Respring.
- **Backup & Khôi phục nguyên bản**:
  - Tự động sao lưu tệp gốc `/var/mobile/HomeGestureTS/com.apple.MobileGestalt.plist.orig` (kèm SHA-256) một lần duy nhất trước khi chỉnh sửa và không bao giờ ghi đè.
  - Hỗ trợ nút **Khôi phục bản gốc (Restore Original)** để đưa hệ thống về trạng thái ban đầu.

## Cài đặt
Tải tệp `HomeGestureTS.tipa` từ mục **Actions** (Artifacts) và cài đặt bằng **TrollStore**.
