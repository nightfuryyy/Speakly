# Khi Gemini từ chối chép lời theo khu vực

`gemini-transcribe-1` dùng `POST /v1beta/interactions` với WAV và `store: false`. Đây là đường gọi trong [hướng dẫn Google](https://aistudio.google.com/docs/transcribe). [Danh sách Google](https://aistudio.google.com/docs/available-regions) có Việt Nam, nhưng không cho biết một yêu cầu cụ thể được Google nhận diện xuất phát từ đâu. Không mặc định mọi HTTP 400 hoặc `failed_precondition` là lỗi khu vực: sai tham số, yêu cầu bật thanh toán, hạn mức và quyền dự án là các nhóm khác nhau ([mã lỗi](https://aistudio.google.com/docs/api-errors)).

## Tiếp tục học

- Khi có cả hai dịch vụ, vào **Cài đặt AI → Tự chuyển bản ghi sang Groq khi Gemini lỗi → Lưu cài đặt** để bật một lần trên trình duyệt (mặc định tắt). Sau đó, bấm **Nhận xét với Gemini hoặc Groq** một lần. Trường hợp Google từ chối theo khu vực, Speakly giữ bản thu và có thể gửi bản thu đó sang Groq Whisper để chép lời. Qwen nhận văn bản và ngữ cảnh, không chấm phát âm. Không gửi đoạn phim mẫu sang Groq.
- Nếu Groq cũng gặp lỗi tạm thời, ứng dụng chờ ít nhất 5 giây, thử Groq thêm một lần rồi thử lại Gemini lần cuối. Không đổi key trong thao tác này. Đã có bản chép thì các lần dự phòng chỉ nhận xét văn bản. Có thể bấm **Hủy nhận xét** trong lúc chờ. Khi thời gian cần chờ quá 2 phút, ứng dụng dừng và thông báo thay vì tự gửi sau đó.
- Khi tắt dự phòng bản ghi, không tự gửi âm thanh sang Groq. Sau lỗi khu vực, có thể chọn riêng **Chép lời và nhận xét bằng Groq**.
- Để không gọi Gemini trước cho mỗi bản thu, mở **Cài đặt AI → Dùng Groq mặc định khi nhận xét bản ghi → Lưu cài đặt**. Chỉ lưu lựa chọn trên thiết bị, không lưu API key. Tắt lựa chọn để dùng lại Gemini. Tính năng này không đổi Gemini Live, TTS hay Pronunciada.
- Nếu cần tải lại hoặc đổi thiết bị, tải bản ghi WAV trước. Bản thu đang luyện không được tự đồng bộ.

## Xác minh khi lỗi tái diễn

1. Ghi thời điểm, thao tác và mã đối chiếu lỗi nếu có. Không ghi API key, chủ đề bài học, âm thanh hay nội dung trả lời.
2. Xác định yêu cầu dùng cấu hình máy chủ (`/__speakly/provider`) hay key nhập tay gọi Google trực tiếp. Không suy IP máy chủ hay nơi ở của người dùng từ chữ “khu vực” trong thông báo.
3. Với một WAV giọng tổng hợp ngắn, kiểm tra lại cùng thao tác qua đường gọi bị lỗi. Nếu cần đối chứng đường trực tiếp, dùng dự án được phép, key riêng lưu an toàn và mạng được Google hỗ trợ. Không dùng vòng lặp đổi key/model hoặc VPN để vượt điều kiện khu vực.
4. Nếu đường máy chủ lỗi lặp lại trong khi đường trực tiếp cùng dự án hoạt động, lưu mã yêu cầu và kiểm tra phân loại mạng ra với nhà cung cấp hosting hoặc Google. Một lần thành công không loại trừ lỗi gián đoạn. Không thay hệ thống hosting, dự án, vùng dữ liệu hoặc gói thanh toán mà chưa chọn rõ phương án.
