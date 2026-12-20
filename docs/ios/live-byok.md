# Hội thoại Live với Gemini cá nhân

Build 109 mở Live trong Hội thoại và Nhập vai. Người học xác nhận từng lượt trước khi ghi. Sau khi chốt, có thể gửi câu hỏi và lời vừa nói tới Gemini bằng một thao tác riêng. Giọng máy đọc phản hồi. Không dùng khóa quản trị hoặc dùng quyền của kho tài liệu cho Live. Chưa xác nhận bằng mic thật và dịch vụ thật.

## Phần đã chuẩn bị

- Chỉ Gemini được người dùng chọn với khóa cá nhân. Mỗi lần bắt đầu cần đồng ý mới, một LiveInput mới và một phiên cài đặt AI chưa đổi. Không gửi câu gợi ý, lịch sử hay hồ sơ. Không dùng khóa quản trị, relay, chuyển dịch vụ hoặc tự nối lại.
- Theo Site v60, src/transcription.js tại afe790a66aa61b02d1a8b12a451ece6d38711f66: xin token một lần bằng POST v1beta/auth_tokens, chỉ cho models/gemini-transcribe-live-1, TEXT, en-US. Khóa chính chỉ nằm trong header x-goog-api-key của yêu cầu này.
- Đích WSS cố định là BidiGenerateContentConstrained v1beta của Google. Khác WebSocket trình duyệt, bản native dùng header Authorization với dạng Token như SDK Python; không dùng khóa hoặc token trong URL. Nếu bắt tay thất bại thì dừng, không thử gửi bằng URL. Session tạm, không lưu cache/cookie, chặn redirect. Không ghi request, transcript, thông tin thiết bị hoặc lỗi thô vào log.
- 13 giây cho cả bước xin token và nhận setupComplete. Sau đó mới nhận PCM mono 16 kHz, signed 16-bit little endian. Mỗi gói tối đa 6.400 byte. Tối đa 1 MiB gồm dữ liệu đang gửi, chi phí base64 và phần bọc JSON; tối đa 512 gói chờ. Một lệnh gửi và một lệnh đọc cùng lúc. Tối đa 45 giây luyện câu, 90 giây bài đọc/phỏng vấn. Vượt giới hạn phải dừng, không xếp hàng vô hạn.
- finish: ngừng thu tại máy, gửi nốt gói đã nhận và audioStreamEnd một lần. Chờ tối đa 5,5 giây. Chỉ trả phần ổn định; không dùng bản dự thảo làm kết quả. abort: hủy ngược lại, bỏ hàng đợi và đóng socket. Nếu lỗi, bản tốt đã có trên máy vẫn do bộ ghi quản lý; chỉ gửi lại dưới dạng bản ghi nếu người dùng chủ động chọn và xác nhận.

## Kiểm tra trên thiết bị

1. Màn hình phải đang hoạt động, có quyền mic, cảnh báo rõ rằng Google nhận âm thanh **ngay trong lúc nói**, thiết bị dùng khóa của chính người học và tính vào quota. Giữ ghi tại máy làm mặc định. Cập nhật lời giải thích mic song ngữ. Không tái dùng công tắc nhận xét bản ghi.
2. Chỉ sau xác nhận, chụp AIState, tạo LiveInput với confirmedLiveSending và bài tập thích hợp. Chuẩn bị route mic đang hoạt động, chưa chuyển tiếng ra ngoài. Chạy LiveTranscriptionClient.transcribeLive với permitted kiểm tra lại màn hình foreground, cùng ID bài và lượt thu, quyền gửi và đúng route trong suốt phiên. Dịch vụ iOS kiểm tra thêm quyền mic, input UID và sample rate thực trước từng lượt gửi.
3. Chỉ khi nhận listening mới cho worker chuyển giọng ra mạng. Dùng một producer tuần tự bên ngoài audio tap. Đọc những frame mới đã publish một chiều từ bộ đệm thu có hạn; chuyển mẫu bằng bộ đệm PCM chuyên dụng giữ phần lẻ xuyên các khối âm thanh. Truyền từng gói 20–100 ms bằng await appendPCM. Không tạo Task cho từng tap, không cấp phát trên callback thời gian thực. Giới hạn backlog tính cả bộ đệm trước LiveInput. Không nạp bản thu cũ hoặc file.
4. Hiển thị riêng chữ tạm và chữ đã chốt. Nút Kết thúc phải dừng mic ngay, gửi nốt các khung còn lại, gọi finish, giữ route đã xác minh tới khi kết thúc. Nút Hủy, đổi bài, rời cảnh foreground, khóa màn hình, mất quyền, đổi thiết bị hoặc bị gián đoạn: dừng nguồn mic, hủy task của lượt, gọi abort, xóa chữ tạm. Khi quay lại không tự bật mic. Mọi thay đổi AI và xóa khóa đã hủy công việc tại PersonalAI.
5. Kiểm tra trên thiết bị thật trước khi phát hành. Kiểm tra 8/16/44,1/48 kHz, loa và Bluetooth, mạng yếu, thông báo xen ngang, app vào nền, 429/503, xóa khóa giữa chừng, kiểm tra URL và log không chứa token. Cần phê duyệt riêng trước bất kỳ cuộc gọi thật nào. Nếu header không hoạt động, giữ tắt và xem lại hỗ trợ của nhà cung cấp.

## Kiểm tra

- ios/scripts/check-ai-contract.mjs đối chiếu tĩnh cả offline và với checkout Site v60 khi truyền đường dẫn. Cờ uiConnected phản ánh kết nối trong mã nguồn.
- LiveTranscriptionTests.swift: chỉ dùng token, socket và PCM mô phỏng. Kiểm tra điều kiện cho phép, một lượt duy nhất, hàng đợi tính theo byte, sai PCM, từ chối token relay, chặn phản chiếu khóa, hủy trong lúc thu, chặn gửi khi xóa khóa, không chốt chữ tạm, timeout và 429. Đây là test cần chạy bằng Swift CI, không phải bằng chứng API thật đã hoạt động.

Tham khảo: [Google về token tạm](https://aistudio.google.com/docs/live-api/ephemeral-tokens), [SDK Python chính chủ, nhánh xác thực constrained](https://github.com/googleapis/python-genai/blob/main/google/genai/live.py), [Apple URLSessionWebSocketTask](https://developer.apple.com/documentation/foundation/urlsessionwebsockettask).
