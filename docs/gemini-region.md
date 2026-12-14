# Khi Gemini từ chối chép lời theo khu vực

`gemini-transcribe-1` dùng `POST /v1beta/interactions` với WAV và `store: false`. Đây là đường gọi trong [hướng dẫn Google](https://aistudio.google.com/docs/transcribe). [Danh sách Google](https://aistudio.google.com/docs/available-regions) có Việt Nam, nhưng không cho biết một yêu cầu cụ thể được Google nhận diện xuất phát từ đâu. Không mặc định mọi HTTP 400 hoặc `failed_precondition` là lỗi khu vực: sai tham số, yêu cầu bật thanh toán, hạn mức và quyền dự án là các nhóm khác nhau ([mã lỗi](https://aistudio.google.com/docs/api-errors)).

## Tiếp tục học

- Khi có lỗi khu vực rõ ràng, giữ bản thu, không xoay key để thử né lỗi. **Chép lời và nhận xét bằng Groq** là lựa chọn riêng. Audio chỉ gửi khi bấm nút này. Groq chép lời, sau đó nhận xét văn bản; không chấm phát âm.
- Để không gọi Gemini trước cho mỗi bản thu, mở **Cài đặt AI → Dùng Groq mặc định khi nhận xét bản ghi → Lưu cài đặt**. Chỉ lưu lựa chọn trên thiết bị, không lưu API key. Tắt lựa chọn để dùng lại Gemini. Tính năng này không đổi Gemini Live, TTS hay Pronunciada.
- Nếu cần tải lại hoặc đổi thiết bị, tải bản ghi WAV trước. Bản thu đang luyện không được tự đồng bộ.

## Xác minh khi lỗi tái diễn

1. Ghi thời điểm, thao tác và mã đối chiếu lỗi nếu có. Không ghi API key, chủ đề bài học, âm thanh hay nội dung trả lời.
2. Xác định yêu cầu dùng cấu hình máy chủ (`/__speakly/provider`) hay key nhập tay gọi Google trực tiếp. Không suy IP máy chủ hay nơi ở của người dùng từ chữ “khu vực” trong thông báo.
3. Với một WAV giọng tổng hợp ngắn, kiểm tra lại cùng thao tác qua đường gọi bị lỗi. Nếu cần đối chứng đường trực tiếp, dùng dự án được phép, key riêng lưu an toàn và mạng được Google hỗ trợ. Không dùng vòng lặp đổi key/model hoặc VPN để vượt điều kiện khu vực.
4. Nếu đường máy chủ lỗi lặp lại trong khi đường trực tiếp cùng dự án hoạt động, lưu mã yêu cầu và kiểm tra phân loại mạng ra với nhà cung cấp hosting hoặc Google. Một lần thành công không loại trừ lỗi gián đoạn. Không thay hệ thống hosting, dự án, vùng dữ liệu hoặc gói thanh toán mà chưa chọn rõ phương án.
