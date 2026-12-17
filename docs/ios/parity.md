# Đối chiếu Speakly iOS với web v60

**Chưa ngang tính năng web.** Bảng này mô tả nhánh [ios/offline-first-p01](https://github.com/nightfuryyy/Speakly/pull/19) ở mốc P0–P1. “Có mã” không đồng nghĩa đã chạy được trên iPhone. [Bắt đầu](../../ios/README.md) · [Phiếu nghiệm thu SideStore và âm thanh](install-sidestore.md).

## Chốt nguồn

| Nguồn | Dùng để làm gì |
|---|---|
| [GitHub 7e14a48](https://github.com/nightfuryyy/Speakly/tree/7e14a487702e16faa30a490b0cdbb3ea3c8505f1) | Nền tạo `ios-main`. Script xuất chỉ đọc dữ liệu công khai có trong GitHub. |
| Site v60 `afe790a66aa61b02d1a8b12a451ece6d38711f66` | Mã nguồn đối chiếu riêng, **không** phải commit để checkout từ GitHub. 14 màn trong `src/main.jsx` và các tính năng liên quan bên dưới là từ bản này. |

Đã so sánh tệp tại hai mốc: `src/lessons.js`, `src/lessons-en.json` và 8 MP3 của chủ đề đầu trùng từng byte. `src/builtinIds.js` ở v60 thêm quy tắc riêng cho IPA và từ, không thay đổi ID chủ đề. GitHub có **24** cặp IPA, v60 có **26**. Không dùng số liệu GitHub thay v60. Các con số là nội dung đóng gói ở mốc đó, **không** phải tổng nội dung cá nhân hoặc máy chủ.

## Xác minh theo từng lớp

| Mốc | Mã hiện có | Phải kiểm thêm |
|---|---|---|
| P0 · Cài thử | A và B cùng bundle ID trước khi ký lại, có số kiểm tra, SHA, phiên bản và build. Script kiểm cấu trúc IPA. | Job macOS trên đúng SHA; máy iOS 17 cài A → B, giữ số, gia hạn và mở lại B. |
| P1 · Học ngoại tuyến | Một chủ đề `topic:topic-0`, 8 câu, 8 MP3, IPA, nghĩa và mẹo VI/EN; nghe mẫu, ghi tối đa 45 giây, nghe lại, tự so sánh. | UI trên simulator dùng audio giả. Cần máy thật để kiểm mic, route audio, chế độ máy bay, gián đoạn và từ chối quyền. |
| P1 · Giữ vị trí | Lưu ID bài, ID câu và bước vào tệp cục bộ. Không ghi giọng nói xuống đĩa. Không đưa người học tới nút phát không có dữ liệu sau khi mở lại. | Đóng/mở lại và cập nhật trên máy thật; chữ lớn, VoiceOver và chế độ tối. |
| P2 · Mở rộng kho, backup | Chưa có trong P0–P1. | So sánh từng ID và trường, sao lưu web ↔ iOS hai chiều, lỗi tệp và phục hồi nguyên tử. Không gửi tệp cá nhân lên CI. |

[Bằng chứng ở f041965](https://github.com/nightfuryyy/Speakly/actions/runs/50016506265/job/154178908586): 7 kiểm thử Swift và 5 kiểm thử Python trên Ubuntu thành công. Các kiểm thử Python dùng ZIP giả, **không phải** IPA đã build. Không suy ra kết quả SwiftUI, AVFoundation hay thiết bị thật từ kiểm tra này. Kiểm tra lại khi SHA thay đổi.

## Các màn của v60 cần đối chiếu

| Màn / route web | Thử hành vi nào khi port | Phạm vi P0–P1 |
|---|---|---|
| Luyện nói · trang đầu | Chọn chủ đề, nghe, ghi, tự so sánh, lưu câu và quay lại | Chỉ chủ đề cà phê, chưa chọn chủ đề hay đánh dấu |
| Hội thoại · `#hoi-thoai` | Đổi vai, trả lời, chuyển lượt, khôi phục đúng câu | Chưa có |
| Phỏng vấn · `#phong-van` | Đổi chủ đề, bảo toàn hồ sơ khi mất mạng, trả lời và nhận xét | Chưa có |
| Buổi 5 phút · `#nam-phut` | Mở buổi, giữ bước khi chuyển màn, đổi ngày đúng | Chưa có |
| Thư viện · `#thu-vien` | Tìm, lọc, nhập nội dung hợp lệ và mở lại đúng nguồn | Chưa có |
| Luyện đọc · `#luyen-doc` | Đọc, kho bài nói, tài liệu cá nhân; nguồn trả chậm không ghi đè | Chưa có |
| Theo phim · `#phim` | Chọn cảnh, phụ đề, nguồn riêng; không ghép nhầm khi đổi bài | Chưa có |
| Nghe chép · `#nghe-chep` | Nghe, nhập câu, phân tích chỗ thiếu, luyện lại | Chưa có |
| Bài hát · `#bai-hat` | 6 bài mặc định ở v60; chọn dòng, điền từ, nghe giai điệu | Chưa có |
| Ôn tập · `#on-tap` | Câu lưu, lịch đến hạn, đổi múi giờ, trùng lặp | Chưa có |
| Flashcard · `#flashcard` | Tạo thẻ, ôn, nhập và xuất tệp | Chưa có |
| Tiến độ · `#tien-do` | Thống kê, tùy chọn đồng bộ và xử lý xung đột | Chỉ có vị trí học cục bộ, chưa có màn thống kê |
| Nâng cao · `#nang-cao` | Nghe chỗ dễ sót, ý chính và chi tiết, phân biệt âm, shadowing, kể 4–3–2, tìm thông tin thiếu | Chưa có |
| Tiếng Anh công việc · `#tieng-anh-cong-viec` | Kiểm nguồn riêng và khả dụng từng bản nghe; không kèm dữ liệu thật | Chưa có |

### Tính năng dùng chung cần kiểm riêng

- **P3–P5:** v60 có 26 cặp IPA, 130 từ đã duyệt, 42 câu trọng âm + 42 âm cuối + 42 nối âm và 16 bài Nhịp câu riêng. Không tính 16 bài này hai lần. Kiểm cả hướng dẫn khẩu hình, ví dụ và phát âm mẫu, không chỉ số lượng. Pronunciada cần thử nghiệm riêng; khớp bản chép không phải điểm âm vị.
- **P4 iOS:** nhắc ôn cục bộ là phần bổ sung. Kiểm đồng ý/từ chối, thay đổi giờ, hủy, không tạo trùng và mở đúng màn khi chạm. Không tự ngắt lượt ghi âm để chuyển màn.
- **P6:** giữ đầy đủ Cài đặt AI, trợ lý, tạo bài và quyền dự phòng riêng cho chữ/bản ghi. Chưa gọi API ở P1. Kiểm hủy trước khi gửi, không lộ khóa hoặc phiên, không chuyển khóa sang máy chủ khác khi đổi đích.
- **P7–P8:** chỉ bật media, đăng nhập, kho riêng hay đồng bộ khi xác minh đúng quyền và hợp đồng. Không giả phiên trình duyệt hoặc đưa nội dung riêng vào bản cài.
- **P9:** chưa có TestFlight, bản ký phát hành hoặc nguồn cập nhật công khai. Không kết luận đạt từ simulator.

## Nguồn và quyền

- Bài gốc từ `src/lessons.js`; mẹo tiếng Anh từ `src/lessons-en.json`; âm thanh chỉ lấy `public/audio/0-0.mp3` đến `0-7.mp3`. Các ID câu là ID chủ đề nối với chỉ số cố định. Không thêm nội dung cá nhân.
- Required Notice: Copyright (c) 2026 QuanNDbk98
- [PolyForm Noncommercial 1.0.0](https://polyformproject.org/licenses/noncommercial/1.0.0/). Âm thanh có sẵn tạo bằng Piper en_US-lessac-medium theo [ghi chú nguồn](../../public/licenses.txt) và [model card](https://huggingface.co/rhasspy/piper-voices/blob/main/en/en_US/lessac/medium/MODEL_CARD). Chỉ dùng thử cá nhân; rà quyền bản ghi trước khi phân phối cho bên khác. Không gói giọng máy, phim hay tài nguyên khác.
- Fixture `ios/Fixtures/cafe-a1.json` chốt 8 ID, SHA-256 văn bản, bản dịch và âm thanh riêng. Chỉ thay bằng PR nêu rõ lý do, sau khi đối chiếu độc lập, không cập nhật tự động.
