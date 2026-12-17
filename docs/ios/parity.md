# Đối chiếu Speakly iOS · P0/P1

Phạm vi **subset**. Nguồn bài: GitHub `7e14a487702e16faa30a490b0cdbb3ea3c8505f1`; mốc chức năng web: Site v60 `afe790a66aa61b02d1a8b12a451ece6d38711f66`. SHA thứ hai chỉ để so sánh, không phải nguồn build. Không coi hai bản giống nhau.

| Chức năng | iOS | Kiểm tra tự động | Chứng cứ iPhone |
|---|---|---|---|
| Cài A, cập nhật B | cùng bundle ID trước khi ký lại, số kiểm tra trong UserDefaults | script kiểm device package, phiên bản và SHA | Chưa thử |
| Luyện nói → Tại quán cà phê | `topic:topic-0`, 8 câu, 8 MP3, IPA, nghĩa và mẹo VI/EN | exporter đối chiếu ID và SHA-256; Swift Testing kiểm hợp đồng | Chưa thử |
| Nghe → ghi → nghe lại | nghe tự so sánh; không chấm âm vị, không kết nối mạng | UI smoke với dịch vụ giả; kiểm giới hạn bộ đệm và ngắt ghi | Chưa thử mic, tai nghe, loa, ngắt quãng |
| Tiếp tục học | ID bài + câu + bước lưu cục bộ; không ghi âm xuống đĩa | lưu và mở lại; từ chối mic; quay lại khi không còn bản thu | Chưa thử cập nhật trên máy |
| Các chủ đề khác, 26 cặp IPA, 130 từ, 126 câu luyện âm, 16 bài Nhịp câu | Chưa đưa vào bản thử | Không tuyên bố ngang web | Chưa thử |
| AI, nhận dạng giọng nói, backup, đồng bộ, kho riêng, video, đăng nhập | Ngoài P0/P1 | Không gọi dịch vụ | Không áp dụng |

## Nguồn và quyền

- Bài gốc từ `src/lessons.js`; mẹo tiếng Anh từ `src/lessons-en.json`; âm thanh chỉ lấy `public/audio/0-0.mp3` đến `0-7.mp3`. Các ID câu là ID chủ đề nối với chỉ số cố định. Không thêm nội dung cá nhân.
- Required Notice: Copyright (c) 2026 QuanNDbk98
- [PolyForm Noncommercial 1.0.0](https://polyformproject.org/licenses/noncommercial/1.0.0/). Âm thanh có sẵn tạo bằng Piper en_US-lessac-medium theo [ghi chú nguồn](../../public/licenses.txt) và [model card](https://huggingface.co/rhasspy/piper-voices/blob/main/en/en_US/lessac/medium/MODEL_CARD). Chỉ dùng thử cá nhân; rà quyền bản ghi trước khi phân phối cho bên khác. Không gói giọng máy, phim hay tài nguyên khác.
- Fixture `ios/Fixtures/cafe-a1.json` chốt 8 ID, SHA-256 văn bản, bản dịch và âm thanh riêng. Chỉ thay bằng PR nêu rõ lý do, sau khi đối chiếu độc lập, không cập nhật tự động.

## Quy trình build

GitHub Actions chạy trên nhánh iOS, tạo dữ liệu có kiểm soát rồi chạy guard, Swift Testing, UI smoke bằng simulator với dịch vụ âm thanh giả. Đóng gói Release thiết bị thật trước khi ký lại. Không đưa IPA hoặc dSYM lên repo công khai. Xem [cài đặt](install-sidestore.md) để phân biệt trường hợp đã kiểm bằng CI và điều cần thử bằng thiết bị thật.
