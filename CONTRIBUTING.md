# Phát triển Speakly

Cài Node.js 22.12 trở lên. Dùng `npm ci` và `npm run dev` để làm việc cục bộ. Xem [README](README.md) để biết cách chạy kiểm thử và tạo bản HTML.

## Thêm nội dung

- Bộ luyện nói nằm trong `src/lessons.js`. Khi thêm bài, giữ nguyên thứ tự cũ vì lịch ôn và tiến độ dùng chỉ số. Thêm âm thanh tương ứng trong `public/audio`.
- Bộ phỏng vấn nằm trong `src/interviewBank.js`. Mỗi nhóm có mã riêng và sáu câu, mỗi câu gồm tiếng Anh, tiếng Việt, gợi ý và ví dụ. Đặt tệp MP3 theo mẫu `public/audio/interview/<mã>-<chỉ số từ 0>.mp3`.
- Nếu chỉ dùng cá nhân, hãy nhập phim trên giao diện. Đối với nội dung phân phối lại, kiểm tra quyền sử dụng và ghi rõ nguồn, tác giả, giấy phép cùng các chỉnh sửa trong `public/film-credits.txt` và phần nguồn trong thư viện. Giữ nguyên thứ tự phim cũ trong `src/filmCatalog.js`. Dữ liệu câu mẫu ở `src/films.json` và `src/modernFilms.json`. Mốc thời gian dùng giây theo bản phim, `origin` là giây bắt đầu của tệp MP3 cắt từ phim. Từ có mốc gần đúng cần `estimated: true`.
- Ghi các đoạn hội thoại liên tục trong `src/dialogues.json`. Trường `film` là chỉ số phim bắt đầu từ 0. Đặt âm thanh trong `public/audio/dictation`. Kiểm tra cả thao tác chuyển từ nghe chép sang luyện phát âm.

## AI và dữ liệu

- Kiểm tra lại bảng giá, hỗ trợ âm thanh và hạn mức trước khi cập nhật danh sách Gemini. Giữ việc gọi AI theo thao tác chủ động, dùng dữ liệu mô phỏng trong kiểm thử.
- Không đưa key vào mã, URL, ảnh chụp, dữ liệu mẫu, báo lỗi hoặc nhật ký. Khi chia sẻ lỗi, bỏ thông tin tuyển dụng, phụ đề cá nhân và bản ghi thật.
- Trước khi gửi thay đổi, chạy `npm run portable` và `PORTABLE=1 npm test`. Thử giao diện màn hình nhỏ, từ chối micrô và tình huống hết hạn mức. Thử trên Safari iOS qua HTTPS khi có thiết bị.
- Chỉ đóng gói các tệp của dự án được phép chia sẻ. Các điều kiện sử dụng tài nguyên bên thứ ba nằm trong `public/licenses.txt` và `public/film-credits.txt`.

## Bài luyện từ tài liệu cá nhân

Gói JSON có `format` bằng `speakly-study-1` cùng mảng `lessons`, từ 1 đến 100 bài, tối đa 16 MB toàn gói. Mỗi bài gồm các chuỗi `title`, `question`, `text`, `tip`, `phrase` và `meaning`. Trường tùy chọn `audio` dùng data URL audio/mpeg mã hóa base64. Có thể thêm `source` mô tả nguồn và `url` HTTPS trên drive.google.com hoặc docs.google.com. Xem các bài tự soạn trong `src/Study.jsx`. Không đưa URL, bản ghi và nội dung riêng của người dùng vào bản phát hành.

Luôn tách máy chủ cá nhân khỏi bản tĩnh. `personal.js` chỉ dùng sau lớp xác thực của chủ môi trường Cloud hoặc khi kiểm thử trên loopback. Kiểm tra giới hạn nhà cung cấp trong tệp đó khi thêm model mới. Chỉ chạy `npm run local` trên máy cá nhân tin cậy. Cả hai chế độ tự dùng .env khi mở ứng dụng. Khi kiểm thử mặc định, dùng `npm run dev` hoặc `npm start` và key giả.
