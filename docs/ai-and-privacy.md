# Cài đặt AI, chi phí và dữ liệu

AI là tùy chọn. Bạn có thể nghe mẫu, thu âm, nghe lại và ôn tập mà không cần khóa API. Kiểm tra giá, hạn mức, khu vực và chính sách dữ liệu của dịch vụ trước khi dùng. Speakly không xác minh được gói cước của dự án.

## Chọn dịch vụ

| Dịch vụ | Dùng để làm gì? |
| --- | --- |
| **Gemini** | Chép lời từ âm thanh, góp ý bài luyện, tạo bài và đọc văn bản. Dùng key Free Tier của dự án chưa bật thanh toán. Xem [bảng giá](https://ai.google.dev/gemini-api/docs/pricing) và [hạn mức](https://aistudio.google.com/docs/rate-limits). |
| **Groq** | Trợ lý và nhận xét văn bản với Qwen; Whisper chép lời nếu bạn chọn hoặc cho phép dự phòng bản ghi. Giọng Orpheus cần tổ chức chấp thuận điều khoản. |
| **OpenRouter** | `openrouter/free` sửa câu và cách dùng từ. Không nhận âm thanh. |
| **OpenAI-compatible** | Văn bản qua Base URL HTTPS và model bạn chọn. Chỉ dùng địa chỉ đáng tin cậy, cho phép gọi từ trình duyệt và có chi phí bạn đã kiểm tra. Không gửi âm thanh, không tự chuyển dịch vụ và không dùng key OpenAI tiêu chuẩn trực tiếp trong trình duyệt. |

### Nạp key và dùng trên máy cá nhân

- Mở **Cài đặt AI** để chọn dịch vụ và nhập khóa. **Giọng đọc và khóa Gemini, Groq** cho nhập từng key hoặc **Nạp tệp khóa** theo [mẫu .env](../.env.example). Xác nhận điều kiện gói, chọn giọng rồi bấm **Dùng cấu hình này**. Key nhập tay chỉ nằm trong phiên; tải lại cần nhập lại. Tệp từ **Tải tệp khóa** chứa key dạng văn bản, không được mã hóa.
- Trên site có cấu hình máy chủ Gemini, **Key máy chủ** có thể được chọn sẵn. Chọn **Key Gemini riêng** để dùng key của bạn. Khi dùng key riêng, yêu cầu đi từ trình duyệt đến Google, không qua Render hay máy chủ Speakly. Chỉ nhập key giới hạn quyền trên bản tin cậy; tiện ích trình duyệt hoặc người có thể sửa mã trang có khả năng tiếp cận dữ liệu trong phiên.
- Máy cá nhân tin cậy: đặt `.env` cạnh `package.json`, chạy `npm ci` rồi `npm run local`, mở **http://127.0.0.1:4174**. Máy chủ chỉ phục vụ cấu hình cá nhân trên loopback; bản tĩnh và bản HTML không tự đọc `.env`. `personal.js` chỉ dành cho bản xem trước có lớp xác thực của chủ môi trường hoặc kiểm thử loopback. Không đưa bản này lên Internet công cộng.
- Giọng AI gửi văn bản cần đọc đến Gemini hoặc Groq. Tự đọc câu phỏng vấn tiếp theo cũng có thể gửi văn bản. Muốn giới hạn Orpheus vào một key, chọn **Key dùng cho Orpheus** hoặc đặt `GROQ_TTS_KEY_INDEX`. Không commit, chụp màn hình hay chia sẻ key, tệp cấu hình, dữ liệu tuyển dụng hoặc bản thu.

### Kiểm tra model và hạn mức

**Kiểm tra model** liệt kê các model được app cho phép mà dự án thấy được. **Thử model đã chọn** gửi một câu mẫu và dùng một lượt. Kết quả không đảm bảo còn hạn mức hoặc model xử lý được âm thanh. Danh sách giới hạn của app nằm trong [gemini.js](../src/gemini.js).

Lỗi 429 có thể là giới hạn mỗi phút, token hoặc hạn mức ngày. App tôn trọng thời gian chờ dịch vụ gửi, mặc định 60 giây nếu không có chỉ dẫn. Key cùng dự án Gemini hoặc tổ chức Groq dùng chung hạn mức; thêm key cùng nhóm không tăng quota. Chỉ cho thử key khác khi dùng dự án hoặc tổ chức độc lập. Khi chờ, vẫn có thể luyện bằng bài mẫu.

## Chép lời và góp ý bản thu

- **Kiểm tra từ đã đọc** hoặc **Chép lời với Gemini** gửi bản thu khi bạn bấm. **Nhận diện trực tiếp · Google** là trường hợp riêng: khi bật và bắt đầu thu, micrô gửi âm thanh đến Google ngay trong lúc ghi. Tính năng trực tiếp không áp dụng cho tệp nhập. Nếu cần mốc sau khi thu, chọn **Nhận diện lại từng từ**.
- Văn bản chép lời được đối chiếu trên trình duyệt với câu mẫu. Máy có thể nhận đúng từ dù bạn sai ngữ điệu hoặc trọng âm. **Nhận xét với Gemini** có thể gồm một lượt chép lời và một lượt gửi bản thu, ngữ cảnh để góp ý. Bản chép có sẵn được dùng lại. Kết quả chỉ là gợi ý luyện tập.
- **Dự phòng văn bản** độc lập với dự phòng bản ghi. Khi được bật, Gemini có thể thử lại đối với một số lỗi tạm thời, rồi Groq nhận văn bản và ngữ cảnh liên quan. Văn bản có thể gồm lời đáp, bản chép, mô tả hội thoại hoặc hồ sơ phỏng vấn. Groq không chấm phát âm từ văn bản.
- **Tự chuyển bản ghi sang Groq khi Gemini lỗi** mặc định tắt. Nếu đã lưu tùy chọn này và bấm **Nhận xét với Gemini hoặc Groq**, app có thể gửi bản thu sang Groq Whisper khi Gemini gặp lỗi phù hợp. Không gửi đoạn mẫu phim sang Groq. Nếu cần, chờ ít nhất 5 giây để thử Groq thêm một lần rồi thử Gemini lần cuối. Khi đã có bản chép, chỉ tiếp tục phần còn thiếu. Không tự gửi sau nếu phải chờ quá hai phút.
- Có thể chọn **Hủy nhận xét**, tắt AI hoặc đổi cấu hình để dừng lượt chưa gửi. Không thể thu hồi dữ liệu đã gửi. **Dùng Groq mặc định khi nhận xét bản ghi** không đổi chế độ nhận diện trực tiếp hay giọng đọc.
- Xem [xử lý lỗi Gemini theo khu vực](gemini-region.md). Nếu chỉ muốn so giọng mà không gửi bản thu đi, nghe mẫu rồi nghe lại, hoặc xem [Pronunciada chạy trên máy với bài hỗ trợ](on-device-pronunciation.md).

## Tạo bài và luyện phỏng vấn với AI

Mở **Tạo bài luyện với AI**, chọn dạng bài, trình độ A1–C2 và chủ đề. Dạng nghe–nói theo chủ đề tạo 1–50 mục có câu ví dụ và bản dịch. Bài nghe chép dùng giọng đọc tiếng Anh; bài học qua bài hát có lời, bài điền từ và nhạc đệm trên máy, không có giọng hát. Khi bấm tạo, AI nhận yêu cầu văn bản. **Bài của tôi** lưu bài trong trình duyệt này.

Trong **Hội thoại → Tạo hội thoại với AI**, nhập vai, tình huống, trình độ và 3–5 lượt. Xem bản nháp trước khi **Luyện không lưu** hoặc **Lưu hội thoại**. Hội thoại lưu chỉ có ở **Hội thoại của tôi** trên trình duyệt này, không nằm trong bản sao lưu tiến độ.

Trong **Phỏng vấn → Bối cảnh phỏng vấn**, mô tả công việc hiện tại, vị trí ứng tuyển và kiểu phỏng vấn; có thể kèm JD đã bỏ thông tin nhận dạng. Bấm **Tạo câu hỏi với Gemini** để đổi bộ có sẵn. Bối cảnh được gửi khi bạn yêu cầu tạo hoặc góp ý. Chỉ bật lưu hồ sơ trên thiết bị riêng.

## Trợ lý Speakly

Trợ lý có thể trả lời thao tác bằng sổ tay nội bộ hoặc chuẩn bị bản nháp từ yêu cầu như “Tạo 12 thành ngữ về làm việc nhóm, B1”. Xem bản nháp và bấm **Tạo bài** để gửi yêu cầu tạo.

Nếu cấu hình Groq, khi bạn gửi câu hỏi, Qwen có thể nhận câu hỏi và tối đa bốn tin nhắn liên quan. Chỉ gửi trạng thái giao diện khi cần cho câu hỏi. **Dùng thống kê học và lịch ôn để cá nhân hóa** là tùy chọn riêng: tắt để không chia sẻ số liệu học và xóa lịch sử trò chuyện đang giữ trong phiên. Trợ lý không tự gửi bản thu, bản chép, nội dung bài riêng hay tệp khóa. Đừng dán dữ liệu nhạy cảm vào câu hỏi.

Xem [ghi chú nghiên cứu về lựa chọn mô hình](../RESEARCH.md), [hướng dẫn luyện](learning-guide.md) hoặc [README](../README.md).
