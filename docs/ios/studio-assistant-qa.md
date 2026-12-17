# iOS: tạo bài với AI và trợ lý

- **Tạo bài luyện với AI:** chọn dạng, trình độ A1–C2 và nhập chủ đề. Nghe–nói theo chủ đề nhận 1–50 mục, tối đa 10 mục mỗi yêu cầu; mọi nhóm phải hợp lệ trước khi có bài để xem. Để dùng lại, bấm **Lưu bài trên iPhone**. Có thể mở bản JSON một bài được tạo đúng cấu trúc hoặc bài đã lưu mà không cần AI.
- **Trợ lý ảo:** câu hỏi thao tác, một số phương pháp học và yêu cầu soạn bản nháp được xử lý trên máy. **Mở bản nháp** chỉ điền dạng bài, trình độ và chủ đề, chưa tạo bài. Nếu cần AI và nhà cung cấp đã sẵn sàng, chỉ câu hỏi mới được gửi; không gửi lịch sử, bản ghi hay trạng thái bài đang học. Phiên âm Anh–Mỹ của trả lời dịch từ là gợi ý của AI, không phải dữ liệu từ điển đã xác minh.
- App hiện tên máy chủ đích. Nếu dự phòng văn bản Gemini → Groq đã được bật trong cài đặt, cùng một yêu cầu có thể được gửi qua Groq. Hủy hoặc đổi cấu hình phải dừng lượt hiện tại; không gửi lại âm thanh từ hai màn hình này.
- Mười dạng trong phạm vi: nghe–nói theo chủ đề, tình huống nói, đọc hiểu, viết, ngữ pháp, phát âm, từ vựng, trắc nghiệm, nghe chép, bài hát. Nhạc đệm được tổng hợp trên máy, không hát. Bài phát âm chỉ hướng dẫn và phát mẫu, không tự chấm người học. Trình tạo hội thoại nhập vai nhiều lượt riêng của web không thuộc 10 dạng này; đừng gọi tình huống nói là trình tạo hội thoại nhiều lượt.
- Kho bài AI cục bộ chỉ lưu bài đã chọn. Không nhập hàng loạt từ một tài khoản web, không đồng bộ với TiDB, và không gộp vào bản sao lưu tiến độ.

## Kiểm tra bằng fixture

`ios/Fixtures/studio-v60-wire.json` là nội dung giả lập. `node ios/scripts/check-studio-fixtures.mjs` kiểm tra cả 10 dạng với validator web; nếu cần đối chiếu bản Site chính xác, đặt `SPEAKLY_WEB_SOURCE_ROOT` tới checkout v60. `swift test --package-path ios/Packages/SpeaklyKit --filter 'studio|assistant'` kiểm tra phiên âm, giới hạn, chuẩn hóa, quyền riêng tư, kho bài, lỗi, và dừng giữa các nhóm tạo bài. Kết quả Node không phải bằng chứng đã chạy app iOS.

## Cần quan sát trên iPhone

| Ca | Kỳ vọng |
| --- | --- |
| AI tắt / chưa cấu hình | Không có nút gửi giả; vẫn hỏi hướng dẫn lưu câu, phương pháp nghe, mở bản nháp và mở bài đã lưu. |
| Trợ lý: “Dịch từ resilient”; hỏi “Làm sao để lưu câu trong Luyện nói?” | Câu hỏi từ vựng có IPA hoặc thông báo thiếu IPA; hướng dẫn lưu câu chạy trên máy, không chèn trạng thái app không liên quan. |
| “Tạo 8 thành ngữ B1 về công việc” | Có nút mở bản nháp; không có request đến khi bấm Tạo bài. Kiểm tra 8 mục được tạo, không tự lưu. |
| 1, 10, 11, 50 và 51 mục; model trả trùng, JSON sai; tắt AI giữa hai nhóm | Giới hạn đúng, tiến độ đúng, không hiện/lưu bài dở, không bắt đầu nhóm mới sau khi hủy. |
| Từng dạng ở Việt/Anh, cỡ chữ lớn, VoiceOver | Nhãn và phản hồi rõ; nghe câu/từ mẫu, kiểm tra câu hỏi và chép lời, kiểm tra cloze, chuyển màn dừng âm thanh. |
| Sinh bài, hoặc mở bài JSON từ Files; hủy hoặc nhập sai; lưu, mở lại, xóa | Không tự lưu sau khi chỉ xem trước. Tệp quá lớn hoặc không đúng cấu trúc không thêm bài. Đóng/mở app vẫn giữ bài đã xác nhận lưu. |
| Provider trả 429/503 hoặc mất mạng sau khi bấm | Không có thành công giả, không rơi vào lặp vô hạn; báo trạng thái an toàn và chỉ failover đã đồng ý. |

Mã định danh quan trọng: `studio.type`, `studio.count`, `studio.topic`, `studio.generate`, `studio.cancel`, `studio.preview`, `studio.save`, `studio.import`, `studio.status`, `assistant.question`, `assistant.ask`, `assistant.stop`, `assistant.openDraft`, `assistant.reply`, `assistant.ipa`, `assistant.status`.
