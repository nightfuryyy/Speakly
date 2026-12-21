# Đối chiếu Speakly iOS với web v60

**Gần ngang tính năng web, chưa nghiệm thu trên iPhone.** Bảng này mô tả nhánh `ios/plan-completion` (21/12/2026), gồm các nhánh trước đó đã gộp từ [ios/offline-first-p01](https://github.com/nightfuryyy/Speakly/pull/19). “Có mã” không đồng nghĩa đã chạy được trên iPhone. [Bắt đầu](../../ios/README.md) · [Phiếu nghiệm thu SideStore và âm thanh](install-sidestore.md).

[Ma trận từng luồng v60](parity-acceptance.md) · [Phiếu kiểm tra chức năng và thiết bị](functional-device-checklist.md) · [Bảo mật và điều kiện phân phối](release-readiness.md)

## Chốt nguồn

| Nguồn | Dùng để làm gì |
|---|---|
| [GitHub 7e14a48](https://github.com/nightfuryyy/Speakly/tree/7e14a487702e16faa30a490b0cdbb3ea3c8505f1) | Nền tạo `ios-main`. Dùng mã GitHub cùng bản chụp văn bản đã duyệt của v60; không chép cả kho Site. |
| Site v60 `afe790a66aa61b02d1a8b12a451ece6d38711f66` | Mã nguồn đối chiếu riêng, **không** phải commit để checkout từ GitHub. 14 màn trong `src/main.jsx` và các tính năng liên quan bên dưới là từ bản này. |

Đã so sánh tệp tại hai mốc: `src/lessons.js`, `src/lessons-en.json` và 8 MP3 của chủ đề đầu trùng từng byte. `src/builtinIds.js` ở v60 thêm quy tắc riêng cho IPA và từ, không thay đổi ID chủ đề. GitHub có **24** cặp IPA, v60 có **26**. Không dùng số liệu GitHub thay v60. Các con số là nội dung đóng gói ở mốc đó, **không** phải tổng nội dung cá nhân hoặc máy chủ.


## Đọc trạng thái đúng cách

[Ma trận 78 mục](parity-acceptance.md) là danh sách **phải kiểm**, không phải 78 mục đạt. Các hàng dưới đây nêu mã đã ghép, không suy ra kết quả trên thiết bị. Xem **Checks** trên PR theo đúng SHA. Bản cũ đã qua kiểm tra không bảo đảm cho thay đổi mới:

- [2f3ad55 · macOS](https://github.com/nightfuryyy/Speakly/actions/runs/50017266576/job/154181483234): chủ đề đầu qua kiểm thử simulator với âm thanh giả; tạo và kiểm hai gói thiết bị A/B chưa ký. Không phải bằng chứng cài được bằng SideStore.
- [e27a36f · macOS](https://github.com/nightfuryyy/Speakly/actions/runs/50020338379/job/154191920592): 57 kiểm thử lõi và kiểm tra hai chiều Swift ↔ Node cho bản sao lưu đã qua. Bước biên dịch iOS sau đó lỗi trong trình biên dịch; đã đổi cách khai báo Binding ở bản tiếp theo.
- [4832da2 · Ubuntu](https://github.com/nightfuryyy/Speakly/actions/runs/50021564500/job/154196087691): 101 kiểm thử Swift lõi, không dùng dịch vụ thực.
- [fb61458 · Ubuntu](https://github.com/nightfuryyy/Speakly/actions/runs/50021044473/job/154194381673): 87 kiểm thử Swift bằng dữ liệu mẫu. Không dùng kết quả trên Ubuntu để kết luận SwiftUI, mic, mạng hay iPhone hoạt động.
- [72a2140 · Ubuntu](https://github.com/nightfuryyy/Speakly/actions/runs/50025668866/job/154210114102): 142 kiểm thử lõi. [Cùng SHA trên macOS](https://github.com/nightfuryyy/Speakly/actions/runs/50025668866/job/154210113485): 142 kiểm thử Swift lõi và đối chiếu hai chiều Swift ↔ Node đạt; mã iOS biên dịch được. Simulator chỉ đạt **20/29**: 2 bài nâng cao không mở kịp, 6 luồng Trợ lý/Studio/sao lưu và 1 luồng phỏng vấn chưa qua. Lượt này bị chặn trước khi tạo gói. Không dùng kết quả cũ để suy ra bản mới đạt.
- [b7e000a · Ubuntu](https://github.com/nightfuryyy/Speakly/actions/runs/50032822578/job/154234705687): 158 kiểm thử Swift và 8 kiểm tra hợp đồng đóng gói. [Cùng SHA trên macOS](https://github.com/nightfuryyy/Speakly/actions/runs/50032822578/job/154234706225): 158 kiểm thử Swift lõi, đối chiếu hai chiều và khởi động ngoại tuyến đạt. Mô phỏng **28/29**, không bỏ qua: 2 bài nâng cao, 6 trường hợp Trợ lý/Studio/sao lưu đã qua. Phỏng vấn đã mở được gợi ý nhưng chưa tìm thấy lựa chọn khi xác nhận rời bài (`InterviewBankTests.swift:36`). Chưa tạo gói.

## Đối chiếu theo màn hình

| Web v60 | Đường vào trên iOS, phần đã có trong mã | Điểm cần kiểm hoặc chưa hỗ trợ |
|---|---|---|
| Luyện nói | Hôm nay: 8 câu mở đầu, MP3, IPA, bốn tốc độ giọng mẫu, ghi và tự nghe, giữ vị trí, gõ hoặc nhận dạng cục bộ để so chữ. Kho bài: 22 chủ đề, 176 câu và 104 câu hỏi. | Kiểm gián đoạn, từ chối mic, nhận dạng không hỗ trợ, bookmark và khả năng mở đúng câu sau cập nhật. Không phải điểm âm vị. |
| Hội thoại | Kho bài → Luyện nói và nghe: 3 tình huống, đổi vai và tự đặt tình huống. | Hội thoại theo kịch bản không phải đối thoại AI thời gian thực. |
| Phỏng vấn | Kho bài → Phỏng vấn: 4 bộ × 6 câu; chọn 3 hoặc 6, ghi âm, gợi ý STAR, nhận xét câu gõ và xuất ghi chú TXT. | Chỉ nhớ hồ sơ khi chọn. Có thể nhờ AI (khóa riêng hoặc mã mời) tạo 3 hoặc 6 câu từ thông tin bạn gõ cho lượt đó; không gửi hồ sơ đã lưu, ghi âm hay lịch sử. Chưa xác minh với dịch vụ thật. |
| Buổi 5 phút | Kho bài → Luyện nói và nghe: 14 tình huống và 60 gợi ý. | Cần đối chiếu bước dở, qua ngày và đổi múi giờ. |
| Thư viện | Kho bài: danh mục, luyện theo chủ đề, 24 nguồn xem ngoài, nội dung tự tạo, chọn kho có sẵn hoặc tải thủ công 15 nhóm công khai (gồm IPA, từ dễ nhầm, trọng âm, âm cuối và nối âm), có nhãn theo nguồn thực dùng. Giới hạn 30 giây cho một nhóm; mở bài có sẵn sẽ hủy lượt tải. | Phát âm dùng hướng dẫn tải về khi khớp bài có sẵn, giữ mẫu nghe và dùng bài có sẵn nếu tải lỗi. Không tải MP3/video hoặc kho riêng. Không ánh xạ lại ID dùng cho đánh dấu và lịch ôn. |
| Luyện đọc | 16 bài đọc, 24 bài nói, đoạn tự nhập và Tài liệu của tôi (`speakly-study-1`). | Đọc tệp cá nhân và giữ đúng lựa chọn giữa các lần khởi động cần kiểm riêng. |
| Theo phim | 8 phim, 78 câu; YouTube khi người dùng mở; tệp trên máy + phụ đề SRT/VTT, chỉnh tốc độ và mốc nghe. | Không đóng gói phim. Phụ đề YouTube: chọn/dán SRT/VTT, hoặc nhờ Gemini bằng khóa riêng tạo từng đoạn 2 phút (chỉ gửi link và mốc; không dùng relay `/captions` vì cần đăng nhập). Trình phát nhúng cần thử sau ký lại. |
| Nghe chép | 24 đoạn, đối chiếu từng từ và luyện lại. Giữ tối đa 20 kết quả và 12 mục cần ôn kèm vị trí từ sai, không giữ câu người học nhập. | Mẫu bằng giọng máy không tương đương chất giọng gốc. |
| Bài hát | 6 bài, chọn dòng và điền từ; 4 nhạc nền tạo trên máy. | Không phải bản thu giọng hát. |
| Ôn tập | Câu lưu, lịch ôn, nhắc hằng ngày hoặc hẹn một lần theo hạn sớm nhất của câu, thẻ và Buổi 5 phút. | Kiểm thông báo khi mở lạnh, đang ghi âm, đổi múi giờ và tắt quyền. |
| Flashcard | Ôn tập: 28 thẻ mẫu, thêm/sửa/xóa thẻ, đổi chiều, nghe giọng máy, gõ và tự chấm; thẻ đến hạn trước thẻ mới. Tìm từng trang 40 thẻ, mở lại ngữ cảnh gốc với thẻ mẫu và câu đã lưu có ID khớp. Xuất/nhập riêng và chuyển từ web. | Kiểm trùng, sai tệp và xung đột khi đang sửa. |
| Tiến độ | Thống kê cục bộ. | Chưa đồng bộ tài khoản. [Điều kiện P8](native-account-gates.md). |
| Nâng cao | 6 bài, từ nghe chỗ dễ sót đến hội thoại tìm thông tin. | Đồng hồ 4–3–2 không kéo dài bản ghi tạm 45 giây thành bản thu trọn 4 phút. |
| Tiếng Anh công việc | 7 nhóm từ vựng, 42 mục. | Không phải kho MP3 riêng. Không đóng gói dữ liệu tài khoản. |

## Tính năng dùng chung

- **P0–P1:** [Thử cài và cập nhật](install-sidestore.md) trên iPhone iOS 17, kiểm tra trên máy thật: quyền mic, tai nghe, cuộc gọi, khóa màn hình, giữ dữ liệu và gia hạn. Đo VoiceOver, cỡ chữ lớn, chế độ tối, VI/EN. Đối chiếu phát âm trên thiết bị hỗ trợ và không hỗ trợ [nhận dạng bắt buộc tại máy](https://developer.apple.com/documentation/speech/sfspeechrecognitionrequest/requiresondevicerecognition). Không âm thầm đổi sang nhận dạng qua mạng.
- **P2–P4:** [Sao lưu](review-transfer-qa.md) chuyển 11 nhóm: câu, thẻ, lịch ôn câu, số liệu luyện nói, tốc độ, điểm/vị trí chép sai, Buổi 5 phút, bài nói đã hoàn thành, bộ lọc kho bài nói và hồ sơ tùy chọn. Tên hồ sơ, tệp media, cấu hình, tiến độ nội bộ và dữ liệu web không phải cùng một kho. [Nhắc ôn](review-reminders.md) là tính năng iOS riêng, không đòi hỏi thông báo đẩy máy chủ.
- **P5:** 26 cặp âm × 3 lượt, 37 hướng dẫn, 130 từ, 42 câu trọng âm + 42 câu âm cuối + 42 câu nối âm và 16 bài nhịp câu. Không đóng gói bộ MP3 từ web khi chưa chốt quyền. Luyện đọc có "Chấm từng âm trên máy" (Pronunciada · ZIPA · CMUdict chạy trong WebKit, không gửi âm thanh); chưa đo RAM và độ trễ trên iPhone iOS 17, đây là tiêu chí dừng của spike P5. Hướng dẫn 5 nhóm phát âm có thể tải từ máy chủ chung, bài và ID vẫn theo kho có sẵn.
- **P6:** [Trợ lý và Studio](studio-assistant-qa.md) có luồng chuẩn bị bài, 10 dạng và xác nhận trước khi lưu. Giữ Cài đặt AI với 4 lựa chọn nhà cung cấp. Gửi văn bản bằng khóa cá nhân trực tiếp; khóa trong phiên hoặc Keychain nếu chọn. Không cấp khóa máy chủ. Giọng AI yêu cầu bật riêng và bấm đọc mẫu. Ở Hôm nay và chủ đề có sẵn: sau khi thu, xem nơi nhận và xác nhận riêng trước khi chép/nhận xét trực tuyến. Dự phòng chữ và bản ghi là hai quyền riêng. Tổng thời gian mỗi lượt gửi bản ghi, bao gồm chờ và thử lại, tối đa 120 giây. Không cho gửi lại bản trước khi lượt mới lỗi. Kết quả nhận xét chỉ lưu trong RAM cho lượt đang xem. Bằng chứng giả lập không thay kiểm tra dịch vụ thật. [Gemini Live](live-byok.md) đã có giao diện hội thoại và nối mic (dừng khi đổi tai nghe hoặc bị gián đoạn); chưa thử với dịch vụ thật trên iPhone. Trợ lý nhận câu hỏi bằng giọng nói qua nhận dạng trên máy (`requiresOnDeviceRecognition`), chữ hiện trong ô để sửa, chỉ gửi khi bấm Hỏi. Cần rà tờ khai dữ liệu và chính sách của bên nhận giọng nói trước khi phân phối.
- **Ngoài web:** phím tắt Siri/Shortcuts (Bài hôm nay, Luyện 5 phút, Ôn tập) chờ app rảnh mới mở; báo cáo crash/treo của iOS (MetricKit) chỉ ghi thành mã đóng trong Chẩn đoán. Chưa có Now Playing: mẫu nghe chỉ vài giây, không đáng thêm quyền chạy nền.
- **P7–P9:** kiểm ứng dụng video và media sau ký lại. Không giả phiên web, không xem đăng nhập web là đăng nhập app. Không mở quyền TestFlight hoặc nguồn cập nhật công khai.

## Nguồn và quyền

- Bài gốc từ `src/lessons.js`; mẹo tiếng Anh từ `src/lessons-en.json`; âm thanh chỉ lấy `public/audio/0-0.mp3` đến `0-7.mp3`. Các ID câu là ID chủ đề nối với chỉ số cố định. Không thêm nội dung cá nhân.
- Required Notice: Copyright (c) 2026 QuanNDbk98
- [PolyForm Noncommercial 1.0.0](https://polyformproject.org/licenses/noncommercial/1.0.0/). Âm thanh có sẵn tạo bằng Piper en_US-lessac-medium theo [ghi chú nguồn](../../public/licenses.txt) và [model card](https://huggingface.co/rhasspy/piper-voices/blob/main/en/en_US/lessac/medium/MODEL_CARD). Chỉ dùng thử cá nhân; rà quyền bản ghi trước khi phân phối cho bên khác. Không gói mô hình giọng, phim hoặc tài nguyên cá nhân. Các mục ngoài chủ đề này dùng dữ liệu văn bản và siêu dữ liệu đã kiểm.
- Fixture `ios/Fixtures/cafe-a1.json` chốt 8 ID, SHA-256 văn bản, bản dịch và âm thanh riêng. Chỉ thay bằng PR nêu rõ lý do, sau khi đối chiếu độc lập, không cập nhật tự động.
