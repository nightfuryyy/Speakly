# Phát triển Speakly

Cài Node.js 22.12 trở lên. Dùng `npm ci` và `npm run dev` để làm việc cục bộ. Bắt đầu từ [README](README.md) nếu chưa chạy ứng dụng.

## Build và kiểm thử

```sh
npm run build
npm start
```

`dist/` có thể phục vụ từ đường dẫn gốc của máy chủ tĩnh HTTPS. `npm run portable` tạo `Speakly.html` chứa mã, phông chữ, hình và âm thanh đóng gói. Nếu trình duyệt hạn chế quyền khi mở tệp, dùng localhost hoặc HTTPS. Chỉ triển khai tệp đã kiểm tra, không kèm `.env`, dữ liệu học cá nhân hay khóa API.

```sh
node --test tests/*.node.js
npx playwright install chromium
npm run portable
PORTABLE=1 npm test
```

Nếu đã có Chromium, đặt `CHROME_BIN` thành đường dẫn chương trình. Playwright dùng micrô giả và phản hồi dịch vụ AI mô phỏng; không cần API key. Bài kiểm thử HTML nạp tệp độc lập và chặn tài nguyên phụ. Thử màn hình nhỏ và tình huống từ chối micrô, hết hạn mức; nếu có thiết bị, kiểm tra thêm Safari iOS qua HTTPS. Để chạy kiểm thử mô hình phát âm thật trên trình duyệt, xem [chuẩn bị tài nguyên Pronunciada](docs/on-device-pronunciation.md).

## Ngôn ngữ giao diện

Dùng `useUiText()` cho nhãn UI và thêm bản tiếng Anh vào [từ điển](src/ui-en.json). Dùng biến có tên như `{count}` để dịch câu chứa số liệu. Không đưa học liệu hoặc dữ liệu riêng vào từ điển.

## Thêm nội dung

- Bộ luyện nói nằm trong `src/lessons.js`. Khi thêm bài, giữ nguyên thứ tự cũ vì lịch ôn và tiến độ dùng chỉ số. Thêm âm thanh tương ứng trong `public/audio`.
- Bộ phỏng vấn nằm trong `src/interviewBank.js`. Mỗi nhóm có mã riêng và sáu câu, mỗi câu gồm tiếng Anh, tiếng Việt, gợi ý và ví dụ. Đặt tệp MP3 theo mẫu `public/audio/interview/<mã>-<chỉ số từ 0>.mp3`.
- Nếu chỉ dùng cá nhân, hãy nhập phim trên giao diện. Đối với nội dung phân phối lại, kiểm tra quyền sử dụng và ghi rõ nguồn, tác giả, giấy phép cùng các chỉnh sửa trong `public/film-credits.txt` và phần nguồn trong thư viện. Giữ nguyên thứ tự phim cũ trong `src/filmCatalog.js`. Dữ liệu câu mẫu ở `src/films.json` và `src/modernFilms.json`. Mốc thời gian dùng giây theo bản phim, `origin` là giây bắt đầu của tệp MP3 cắt từ phim. Từ có mốc gần đúng cần `estimated: true`.
- Ghi các đoạn hội thoại liên tục trong `src/dialogues.json`. Trường `film` là chỉ số phim bắt đầu từ 0. Đặt âm thanh trong `public/audio/dictation`. Kiểm tra cả thao tác chuyển từ nghe chép sang luyện phát âm.

## AI và dữ liệu

- Kiểm tra lại bảng giá, hỗ trợ âm thanh và hạn mức trước khi cập nhật danh sách Gemini. Giữ việc gọi AI theo thao tác chủ động, dùng dữ liệu mô phỏng trong kiểm thử.
- Không đưa key vào mã, URL, ảnh chụp, dữ liệu mẫu, báo lỗi hoặc nhật ký. Khi chia sẻ lỗi, bỏ thông tin tuyển dụng, phụ đề cá nhân và bản ghi thật.
- Chỉ đóng gói các tệp được phép chia sẻ. Xem [giấy phép và nguồn tài nguyên](README.md#giấy-phép-và-nguồn-tài-nguyên).

## Bài luyện từ tài liệu cá nhân

Gói JSON có `format` bằng `speakly-study-1` cùng mảng `lessons`, từ 1 đến 100 bài, tối đa 16 MB toàn gói. Mỗi bài gồm các chuỗi `title`, `question`, `text`, `tip`, `phrase` và `meaning`. Trường tùy chọn `audio` dùng data URL audio/mpeg mã hóa base64. Có thể thêm `source` mô tả nguồn và `url` HTTPS trên drive.google.com hoặc docs.google.com. Xem các bài tự soạn trong `src/Study.jsx`. Không đưa URL, bản ghi và nội dung riêng của người dùng vào bản phát hành.

Luôn tách máy chủ cá nhân khỏi bản tĩnh. `personal.js` chỉ dùng sau lớp xác thực của chủ môi trường Cloud hoặc khi kiểm thử trên loopback. Kiểm tra giới hạn nhà cung cấp trong tệp đó khi thêm model mới. Chỉ chạy `npm run local` trên máy cá nhân tin cậy. Cả hai chế độ tự dùng .env khi mở ứng dụng. Khi kiểm thử mặc định, dùng `npm run dev` hoặc `npm start` và key giả.

## Tài liệu vận hành

- [Kho giáo trình TiDB](docs/content-db.md) và [lưu tiến độ theo tài khoản](docs/progress-db.md)
- [Bản xem trước và các tình huống kiểm tra giao diện](docs/newcomer-preview.md)
- [Cấu hình AI và lưu ý quyền riêng tư](docs/ai-and-privacy.md)
