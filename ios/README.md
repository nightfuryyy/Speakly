# Speakly cho iPhone

**Bản thử SwiftUI · iOS 17 trở lên · chưa phát hành.** Mục tiêu đầu tiên: mở bài “Tại quán cà phê” khi không có mạng, nghe 8 câu, ghi âm và tự so sánh. Không cần tài khoản hay khóa API để thử bài này.

[Nhánh đang làm](https://github.com/nightfuryyy/Speakly/tree/ios/offline-first-p01/ios) · [PR #19 → ios-main](https://github.com/nightfuryyy/Speakly/pull/19) · [Đối chiếu web v60](../docs/ios/parity.md) · [Cài thử và kiểm tra trên iPhone](../docs/ios/install-sidestore.md)

## Nếu bạn thử trên iPhone

Bản thử chưa có đường dẫn tải công khai. Khi nhận hai tệp thử nghiệm qua kênh riêng, dùng [hướng dẫn SideStore](../docs/ios/install-sidestore.md). Lần cài đầu cần một máy tính, không yêu cầu tự build bằng Xcode.

1. **Bản A (0.1.0):** lưu một số bất kỳ khác 0. Cài đè **bản B (0.2.0)** bằng cùng tài khoản, không xóa A. Trong B, mở ⚙︎ và kiểm tra số, phiên bản, mã commit và ngôn ngữ.
2. **Bản B:** bật chế độ máy bay, bấm **Nghe mẫu → Ghi âm → Dừng ghi → Nghe bản của tôi**. Bạn có thể nghe luân phiên rồi bấm **Câu tiếp**. Nếu không cấp quyền mic, vẫn có thể nghe và đọc.
3. Đóng và mở lại để kiểm tra vị trí. Bản thu chỉ giữ trong bộ nhớ cho câu hiện tại, tối đa 45 giây. Sau khi thoát hẳn, bước cần bản thu cũ quay về **Ghi âm** của đúng câu đó. Chưa có sao lưu hay đồng bộ ở P1.

Đây là phần **tự nghe**, không phải chấm phát âm tự động. Khả năng thao tác với mic, tai nghe, cuộc gọi, cài đè và gia hạn cần xác nhận trên máy thật.

## Nếu bạn phát triển

Mã web vẫn ở `master`. Với bản iOS hiện tại, lấy **nhánh thử**, không tải `master` rồi tìm Xcode project:

```sh
git clone --branch ios/offline-first-p01 --single-branch https://github.com/nightfuryyy/Speakly.git
cd Speakly
bash ios/scripts/check-content.sh
```

Lệnh cuối chỉ xác minh dữ liệu và quy tắc đóng gói bằng mẫu thử; dùng Bash, Node 22.22.0 và Python ≥3.9. Không cần khóa dịch vụ hay dữ liệu máy chủ. Kết quả sinh ở `ios/Generated/`, không commit. [Cấu hình XcodeGen](project.yml) thay cho project sinh tự động.

- [GitHub Actions](../.github/workflows/ios-ci.yml) chạy khi push nhánh `ios/**`, `ios-main` hoặc mở/cập nhật PR vào `ios-main`. Mở **Checks** trên PR để xem đúng SHA. `core` chạy trên Ubuntu, kiểm dữ liệu, cấu trúc và Swift độc lập; không kiểm SwiftUI hay AVFoundation.
- `ios` dùng XcodeGen 2.49.1. Nhánh thử và PR dùng macOS 15 / Xcode 26.3 / simulator iOS 26.2; khi push `ios-main`, kiểm lại trên macOS 26 / Xcode 26.5 / simulator iOS 26.5. [Kịch bản CI](scripts/ci.sh) tạo dữ liệu, kiểm kiến trúc, lint và test package, sinh project, chạy UI test với mic mô phỏng, build A/B cho iPhone và kiểm ZIP. Đầu ra chưa ký. Không phát IPA hoặc log thiết bị từ repo công khai.
- Thêm chức năng ở [SpeaklyKit](Packages/SpeaklyKit); lắp dịch vụ trong [App](App). Đối chiếu lại dữ liệu và giấy phép trước khi mở rộng kho. Không thay đổi API web để làm test iOS qua.
- **Báo lỗi:** ghi phiên bản iOS, mã commit, bước thao tác và mã lỗi hiển thị. Không đính kèm bản ghi, Apple Account, tệp ghép đôi, mã đăng nhập hoặc khóa API. Nếu khôi phục có vấn đề, giữ nguyên app và dữ liệu thay vì gỡ cài đặt.
