# Phim, phụ đề, YouTube và nghe chép

## Luyện theo phim

Mở **Kho bài → Theo phim** (`/#phim`). Kho mẫu có lời thoại gốc, bản dịch và mốc từ ước lượng. Kiểm tra [nguồn, điều khoản và chỉnh sửa của từng trích đoạn](../public/film-credits.txt) trước khi phân phối lại. Chỉ nhập tệp và phụ đề bạn có quyền sử dụng.

- Nhấn tên phim để chọn phim. Dùng danh sách **Lời thoại** để tìm câu và chọn đoạn.
- Chọn **Câu** để nghe trọn câu, **Cụm từ** rồi bấm từ đầu và cuối, hoặc **Từ** rồi bấm từ cần luyện. Có thể chạm trực tiếp vào từ khi đang ở chế độ câu.
- **Nghe thoại gốc** phát phần đã chọn. Nút hai mũi tên bật lặp, nút tải xuống xuất WAV. Đổi tốc độ chỉ tác động đến phát lại. Dùng **Chỉnh đoạn** để sửa điểm đầu và cuối bằng thanh kéo hoặc từng bước 0,05 giây. Việc chỉnh áp dụng cho lựa chọn hiện tại.
- Nhấn micrô để ghi âm rồi nghe lại. Nếu có Gemini, bạn có thể đánh dấu **Gửi kèm đoạn thoại gốc** trước khi yêu cầu nhận xét để AI đối chiếu hai đoạn âm thanh. Mặc định không gửi mẫu phim. Phụ đề được gửi khi yêu cầu nhận xét chỉ gồm phần đang luyện. OpenRouter chỉ xử lý văn bản. Lượt ghi âm theo phim được tính vào thống kê riêng.

### Nhập nội dung riêng

Chọn **Thêm phim** và chọn một tệp phim hoặc âm thanh bạn có quyền sử dụng, cùng phụ đề tiếng Anh SRT hoặc WebVTT (.vtt) UTF-8 tối đa 5 MB. Dùng cùng phiên bản phim. Ứng dụng ưu tiên đường tiếng có nhãn tiếng Anh và được trình duyệt hỗ trợ. Với phim dài nên dùng trình duyệt hỗ trợ WebCodecs, MP4 có AAC hoặc tệp âm thanh MP3. Không hỗ trợ luồng phát trực tuyến hoặc tệp bị khóa. Nếu không chọn lưu, tệp chỉ được đọc tại máy và bỏ khi thay tệp hoặc tải lại trang. Không cần key để tách, nghe, tải hoặc ghi âm.

- Có thể bật ghép các dòng liền nhau khi câu bị chia qua nhiều mốc. Trình đọc bỏ các chú thích trong ngoặc, các mốc sai hoặc dài hơn 60 giây.
- SRT thường chỉ có mốc cho từng dòng. Ứng dụng ước lượng theo độ dài từ rồi tìm khoảng có cường độ thấp gần điểm cắt. Mốc chèn giữa từ trong WebVTT được ưu tiên nếu có. Ví dụ `Would <00:00:01.300>you <00:00:01.520>mind?`.
- Nếu toàn bộ phụ đề đến sớm, tăng **Độ lệch** rồi nhấn **Áp dụng** để lấy tiếng muộn hơn. Giảm giá trị nếu phụ đề đến trễ. Tinh chỉnh riêng từng đoạn bằng **Chỉnh đoạn**. Cần nghe kiểm tra, nhất là khi nhân vật nói nhanh hoặc có nhạc nền.

### Thư viện cá nhân và nhập hàng loạt

- Trong **Thư viện** (`/#thu-vien`), chọn **Nhập hàng loạt**, sau đó chọn thư mục hoặc nhiều tệp. Ghép theo tên trong cùng thư mục, ưu tiên phụ đề `.en.srt`, `.eng.vtt` hoặc nhãn tiếng Anh tương đương, sau đó tới tệp phụ đề trùng tên. Khi không thể ghép duy nhất, ứng dụng báo để bạn rà soát. Ví dụ `Season 1/Episode 01.mp4` đi cùng `Season 1/Episode 01.en.srt`.
- Xem số cặp và dung lượng ước tính trước khi lưu. Khi nhập lại cùng thư mục, app nhận diện bản trùng qua đường dẫn tương đối, tên, kích thước và ngày sửa của cặp tệp nếu trình duyệt hỗ trợ Web Crypto. Thay đổi đường dẫn hoặc ngày sửa có thể tạo bản sao.
- Khi thêm từng phim hoặc link YouTube, bật **Lưu vào thư viện trên thiết bị** nếu cần dùng lần sau. Tệp cục bộ được sao chép nguyên tệp vào IndexedDB, kể cả phần hình. Với phim lớn, có thể dùng tệp chỉ có tiếng và phụ đề để tiết kiệm dung lượng. Với YouTube, trình duyệt lưu mã video, tên và lời thoại, vẫn cần mạng để phát.
- Tìm tên phim, từ hoặc cụm từ trên tất cả nguồn hoặc lọc theo một nguồn, rồi chọn một kết quả để mở đúng câu. Chỉ khi mở bài mới nạp tệp và mốc từ. Mở **Nghe chép** sau khi chọn phim riêng để sử dụng nguồn đó.
- Bản lưu phụ thuộc dung lượng, chính sách trình duyệt và địa chỉ trang. Không đồng bộ qua thiết bị. Trình duyệt có thể dọn dữ liệu. Giữ tệp gốc và dùng nút xóa để bỏ bản sao trên máy.

## Nghe chép chính tả

Mở tab **Nghe chép** hoặc đường dẫn `/#nghe-chep`. Chọn phim mẫu, nguồn vừa nhập hoặc luyện từ nhiều phim mẫu. Sau khi chấm, bấm **Luyện nói** cạnh những câu có mốc tương ứng để chuyển sang luyện phát âm. Chế độ hội thoại với nguồn tự nhập lấy 2–4 câu phụ đề liền nhau trong tối đa 22 giây, không xác định người nói. Nếu phụ đề thưa, chọn **Một câu**.

1. Nhấn phát, điều chỉnh tốc độ, tua hoặc lặp lại theo nhu cầu. Đáp án chỉ xuất hiện sau khi chấm.
2. Gõ lời nghe được, chọn **Chấm điểm** hoặc nhấn Ctrl/Command + Enter. Sau khi xem kết quả, bạn có thể sửa bài hoặc đổi đoạn. Bài được xáo trộn và không lặp trong cùng vòng.
3. Điểm = 100 × (1 − số thao tác sửa tối thiểu / số từ của bản dài hơn), làm tròn đến phần trăm. Một lần thay, thêm hoặc xóa một từ tính là một thao tác. Ví dụ thiếu một từ trong câu 5 từ sẽ được 80%. Không phân biệt chữ hoa, dấu câu hay xuống dòng. Từ viết tắt và dạng đầy đủ có thể được tính khác nhau. Điểm đo độ khớp văn bản với phụ đề, không đánh giá ngữ nghĩa.
4. Tất cả phép so sánh chạy trong trình duyệt. Thiết bị lưu điểm và kiểu luyện của 20 lượt gần nhất cùng danh sách lỗi cần ôn. Bài đang gõ không được lưu qua lần tải lại trang hoặc đổi nguồn.

## Thêm link YouTube

Trong **Nghe chép**, **Thư viện** hoặc **Theo phim**, bấm **YouTube** và dán link video. Hoặc bấm **Thử bài TED · Sleep Is Your Superpower** để điền link mẫu. Speakly chỉ gửi yêu cầu phụ đề đến Gemini khi bạn bấm **Tạo bài với Gemini**. Nếu trình phát nhúng gặp sự cố, dùng nút mở YouTube tại mốc đã chọn. Hỗ trợ watch, youtu.be, shorts, live và embed của video đã có bản phát lại. Chỉ dùng video công khai cho phép nhúng. Nguồn mới thay thế tệp hoặc link đã nhập trong phiên. Chỉ phần video ID của link được dùng để tạo URL gửi đi. Mốc t trong link điền sẵn giây bắt đầu.

- **Tự tạo với Gemini** gửi URL công khai đến API Gemini khi bạn yêu cầu. Dùng key Free Tier của dự án chưa bật thanh toán. Mỗi yêu cầu lấy tối đa 120 giây kể từ mốc đã chọn. Thay mốc và tạo lại để học phần khác. Tính năng [hiểu video YouTube của Gemini](https://ai.google.dev/gemini-api/docs/video-understanding) phụ thuộc mô hình, khu vực và hạn mức. Phụ đề AI và mốc thời gian có thể sai.
- **Nhập phụ đề** không cần key. Dán bản chép lời tiếng Anh có mốc như `0:03 Hello there.` hoặc chọn SRT/VTT/TXT. Có thể để mốc và lời ở hai dòng riêng. Nếu không có mốc kết thúc, ứng dụng dùng thời gian của dòng kế tiếp và ước lượng dòng cuối dài 4 giây.
- Video được phát trực tuyến với [YouTube IFrame Player API](https://developers.google.com/youtube/iframe_api_reference). Trình duyệt kết nối trực tiếp đến YouTube. Hãy dùng HTTPS hoặc localhost, cho phép trình nhúng và tắt CC để tránh thấy đáp án khi nghe chép. Không tải hoặc xuất âm thanh YouTube thành WAV. Việc tua có thể sai lệch với từ ngắn. Không gửi đoạn âm thanh YouTube kèm bản ghi để so giọng.
- Khi không truy cập được YouTube, bạn vẫn có thể dùng phim mẫu hoặc nhập tệp phim có quyền sử dụng. Trong `Speakly.html`, dùng âm thanh đóng gói hoặc tệp trên máy để nghe ngoại tuyến.

Xem [hướng dẫn kiểm thử](../CONTRIBUTING.md#build-và-kiểm-thử), [cài đặt AI](ai-and-privacy.md) và [cách luyện](learning-guide.md).
