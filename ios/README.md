# Speakly cho iPhone

**SwiftUI · iOS 17+ · đang thử nghiệm.** Bạn có thể bắt đầu bằng tám câu ở quán cà phê, nghe câu mẫu, tự ghi và đối chiếu ngay trên máy. Bản iOS chưa thay thế bản web, chưa có bản ký hay liên kết tải công khai.

[Nhánh đang làm](https://github.com/nightfuryyy/Speakly/tree/ios/offline-first-p01/ios) · [PR #19 → ios-main](https://github.com/nightfuryyy/Speakly/pull/19) · [Đối chiếu web v60](../docs/ios/parity.md) · [Cài thử và kiểm tra trên iPhone](../docs/ios/install-sidestore.md)

## Bắt đầu với bản thử

Khi được gửi **hai tệp cài qua kênh riêng**, dùng [hướng dẫn SideStore](../docs/ios/install-sidestore.md). Cần máy tính ở lần thiết lập đầu, không cần tự build. Nếu chưa có tệp, mã nguồn ở nhánh thử không phải bản cài.

1. Cài **A**, chọn một số kiểm tra khác 0. Cài đè **B** bằng cùng tài khoản, không gỡ A. Mở bánh răng **Cài đặt** ở B và kiểm tra số, ngôn ngữ và mã bản dựng.
2. Bật chế độ máy bay. Trong **Hôm nay**, chọn **Nghe mẫu → Ghi âm → Dừng ghi → Nghe bản của tôi**. Chỉ cấp mic nếu muốn ghi. Đổi câu rồi mở lại app để kiểm tra vị trí.
3. Mở **Đối chiếu từng từ**, gõ lại câu hoặc chọn chép trên máy nếu thiết bị hỗ trợ. Sửa bản chép trước khi đối chiếu. Đây là so sánh **chữ**, không phải điểm phát âm. Bản ghi gần nhất chỉ giữ trong bộ nhớ cho câu hiện tại, tối đa 45 giây. Ở phần đọc hiểu và phỏng vấn, bạn có 90 giây cho mỗi lượt ghi.

## Tìm tính năng

| Mục | Có thể thử |
|---|---|
| **Hôm nay** | Nghe và ghi âm; đánh dấu câu; nhấn **Trợ lý ảo** để hỏi cách học hoặc chuẩn bị một đề bài. |
| **Kho bài** | Tạo bài với AI, luyện nói và nghe theo chủ đề, phỏng vấn, IPA và 130 từ dễ nhầm, phim, nhạc, nghe chép, Tài liệu của tôi (`speakly-study-1`), tệp và phụ đề của bạn. |
| **Ôn tập** | Mở câu đã lưu, lật thẻ, xếp lịch ôn; [nhập và xuất dữ liệu](../docs/ios/review-transfer-qa.md) qua ứng dụng Tệp. |
| **Tiến độ** | Xem số liệu trên máy. [Đăng nhập và đồng bộ tài khoản chưa bật](../docs/ios/native-account-gates.md). |
| **Nâng cao** | Nghe chỗ dễ sót, nghe hai lượt, phân biệt âm, shadowing, kể 4–3–2 và hội thoại tìm thông tin. |
| **Cài đặt** | Tiếng Việt hoặc Anh, [nhắc ôn cục bộ](../docs/ios/review-reminders.md) và Cài đặt AI. |

**Tập phỏng vấn?** Chọn bộ câu hỏi trong **Kho bài → Phỏng vấn**. Có thể trả lời bằng giọng nói, xem gợi ý STAR rồi xuất ghi chú TXT qua Tệp. Nếu chọn AI góp ý, chỉ câu hỏi và phần bạn gõ ở lượt đã xác nhận được gửi đi. Hồ sơ, lượt trước và bản ghi không đi cùng.

**Muốn thêm bài?** Vào **Kho bài → Bài học công khai**, chọn nhóm rồi bấm tải. Chỉ mục này dùng GET ẩn danh để đọc sáu loại: chủ đề kèm hỏi đáp, luyện trả lời, tình huống, đọc hiểu, phỏng vấn và từ vựng công việc. Không gửi hồ sơ, khóa hay phiên đăng nhập. Danh sách tải thêm chỉ nằm trong phiên; tiến độ lưu riêng. Khi mất mạng, dùng lại kho đã mở hoặc kho cài sẵn.

**Dữ liệu và quyền riêng tư.** Chỉ chủ đề mở đầu có 8 MP3 kèm theo. Các bài dùng giọng máy phụ thuộc giọng tiếng Anh đã cài; không kèm phim hoặc MP3 riêng. Không có Pronunciada trong bản này. Khi bạn chọn nhận xét bằng AI ở **Hôm nay** hoặc khi luyện nói theo chủ đề cài sẵn, hãy kiểm tra nơi nhận và xác nhận trước khi gửi bản thu. Chép trên máy và gửi bản ghi đến AI là hai thao tác riêng. Video YouTube và dịch vụ AI cần mạng. AI dùng khóa cá nhân, mặc định tắt. Chỉ chọn lưu trong Keychain nếu muốn dùng tiếp; không đưa khóa vào bản sao lưu học tập. Kiểm tra [các giới hạn và tiêu chí nghiệm thu](../docs/ios/parity.md) trước khi giao dữ liệu thật.

## Nếu bạn phát triển

Mã web vẫn ở `master`. Với bản iOS hiện tại, lấy **nhánh thử**, không tải `master` rồi tìm Xcode project:

```sh
git clone --branch ios/offline-first-p01 --single-branch https://github.com/nightfuryyy/Speakly.git
cd Speakly
bash ios/scripts/check-content.sh
```

Lệnh cuối chỉ xác minh dữ liệu và quy tắc đóng gói bằng mẫu thử; dùng Bash, Node 22.22.0 và Python ≥3.9. Không cần khóa dịch vụ hay dữ liệu máy chủ. Kết quả sinh ở `ios/Generated/`, không commit. [Cấu hình XcodeGen](project.yml) thay cho project sinh tự động.

- [GitHub Actions](../.github/workflows/ios-ci.yml) chạy khi push nhánh `ios/**`, `ios-main` hoặc mở/cập nhật PR vào `ios-main`. Mở **Checks** trên PR để xem đúng SHA. `core` chạy trên Ubuntu, kiểm dữ liệu, cấu trúc và Swift độc lập; không kiểm SwiftUI hay AVFoundation.
- `ios` dùng XcodeGen 2.49.1. Nhánh thử và PR dùng macOS 15 / Xcode 26.3 / simulator iOS 26.2; khi push `ios-main`, kiểm lại trên macOS 26 / Xcode 26.5 / simulator iOS 26.5. [Kịch bản CI](scripts/ci.sh) tạo dữ liệu, kiểm kiến trúc, lint và test package, sinh project, chạy UI test với dịch vụ mô phỏng, build A/B cho iPhone và kiểm ZIP. Đầu ra chưa ký. Không phát IPA hoặc log thiết bị từ repo công khai. GitHub Actions chạy kiểm thử tự động, không thay thế việc cài, gia hạn và thử mic trên iPhone thật.
- Thêm chức năng ở [SpeaklyKit](Packages/SpeaklyKit); lắp dịch vụ trong [App](App). Đối chiếu lại dữ liệu và giấy phép trước khi mở rộng kho. Không thay đổi API web để làm test iOS qua.
- **Báo lỗi:** ghi phiên bản iOS, mã commit, bước thao tác và mã lỗi hiển thị. Không đính kèm bản ghi, Apple Account, tệp ghép đôi, mã đăng nhập hoặc khóa API. Nếu khôi phục có vấn đề, giữ nguyên app và dữ liệu thay vì gỡ cài đặt.
