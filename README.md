# Speakly

Speakly là ứng dụng web luyện giao tiếp tiếng Anh cho người Việt. Nghe câu mẫu, ghi âm và nghe lại để biết mình muốn sửa gì. Có thể bắt đầu ngay mà không cần tài khoản hay khóa API.

**[Dùng thử Speakly](https://speakly-redesign.vigilanthibiscus32.chatgpt.site/)** · **Tác giả:** [QuanNDbk98](https://www.linkedin.com/in/nguyenquan3007/)

## Bạn có thể luyện gì?

- **Luyện nói:** nghe mẫu, tập từng từ, luyện IPA hoặc hoàn thành một buổi 5 phút.
- **Hội thoại và phỏng vấn:** nói hoặc gõ câu trả lời theo tình huống có sẵn.
- **Luyện nghe và đọc:** nghe chép, luyện theo phim, đọc từng câu hoặc chọn bài trong mục Nâng cao.
- **Ôn tập:** lưu câu, tạo flashcard, hẹn lịch ôn và sao lưu tiến độ.

Giao diện mặc định dùng tiếng Việt. Chọn **English** ở đầu trang nếu muốn đổi ngôn ngữ.

## Học không cần AI

Bài có sẵn, ghi âm, nghe lại, flashcard và ôn tập không cần khóa API. Bản HTML đóng gói cho phép học ngoại tuyến với nội dung có sẵn; giọng đọc thiết bị còn tùy trình duyệt. YouTube và dịch vụ AI cần kết nối mạng.

AI là tùy chọn cho chép lời, góp ý và tạo bài mới. Xem [cài đặt AI và dữ liệu được gửi](docs/ai-and-privacy.md) trước khi thêm khóa.

## Chạy trên máy

Cần **Node.js 22.12 trở lên** và npm. Trong thư mục dự án, chạy:

```sh
npm ci
npm run dev
```

Nếu chỉ muốn phục vụ trên máy này hoặc môi trường hạn chế mạng, dùng `npm run dev -- --host 127.0.0.1`.

Mở **http://localhost:3000**. Cho phép micrô khi bấm ghi âm. Nếu dùng điện thoại, mở bản HTTPS trong một tab riêng; địa chỉ HTTP của máy khác trong mạng nội bộ thường không được cấp quyền micrô.

### Build web hoặc bản HTML ngoại tuyến

| Mục đích | Lệnh |
| --- | --- |
| Tạo web tĩnh trong `dist/` | `npm run build` |
| Xem bản build trên máy | `npm start` sau khi build |
| Tạo tệp `Speakly.html` | `npm run portable` |

Một số tính năng cần chạy qua HTTPS hoặc localhost. Kiểm tra phát âm trên máy bằng Pronunciada cần [chuẩn bị thêm tệp mô hình](docs/on-device-pronunciation.md), không chạy trong tệp HTML mở trực tiếp.

## Tài liệu

- [Cách luyện, ôn tập và sao lưu](docs/learning-guide.md)
- [Cài đặt AI, chi phí và quyền riêng tư](docs/ai-and-privacy.md)
- [Phim, phụ đề, YouTube và nghe chép](docs/films-and-dictation.md)
- [Phát triển, kiểm thử và đóng góp nội dung](CONTRIBUTING.md)

## Giấy phép và nguồn tài nguyên

Mã ứng dụng Speakly thuộc quyền của QuanNDbk98 được cấp phép theo [PolyForm Noncommercial 1.0.0](LICENSE). Bạn có thể sử dụng, sửa đổi và chia sẻ cho mục đích phi thương mại theo các điều khoản đầy đủ. Khi phân phối, gửi kèm giấy phép hoặc URL ghi trong giấy phép và [thông báo bản quyền](NOTICE). Đây là mã công khai (*source-available*), không phải mã nguồn mở theo [định nghĩa của OSI](https://opensource.org/osd).

Với mục đích thương mại ngoài phạm vi giấy phép, liên hệ [ngquan3007@gmail.com](mailto:ngquan3007@gmail.com) để xin phép.

Giấy phép này chỉ áp dụng cho mã ứng dụng Speakly mà QuanNDbk98 có quyền cấp phép. Mã bên thứ ba, mô hình, âm thanh, văn bản và tư liệu nghe nhìn không được cấp phép lại theo điều khoản này. Xem nguồn và các điều khoản áp dụng:

- [Thư viện, phông chữ và bản thu](public/licenses.txt)
- [Nguồn và điều khoản sử dụng trích đoạn phim](public/film-credits.txt)
- [Mô hình và thư viện kiểm tra phát âm trên máy](public/pronunciation-licenses.txt)
