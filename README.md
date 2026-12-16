# Speakly

Speakly là ứng dụng web luyện giao tiếp tiếng Anh cho người Việt. Nghe câu mẫu, ghi âm và nghe lại để biết mình muốn sửa gì.

**[Dùng thử Speakly](https://speakly-redesign.vigilanthibiscus32.chatgpt.site/)** · **Tác giả:** [QuanNDbk98](https://www.linkedin.com/in/nguyenquan3007/)

## Giao diện

**Desktop · Luyện phát âm**

[![Màn hình luyện phát âm trên desktop, có câu mẫu, phiên âm IPA và nút ghi âm](docs/screenshots/desktop-pronunciation.webp)](docs/screenshots/desktop-pronunciation.webp)

**Mobile · Luyện hội thoại và Kho bài**

<p>
  <a href="docs/screenshots/mobile-conversation.webp"><img src="docs/screenshots/mobile-conversation.webp" alt="Luyện hội thoại trên mobile, với nút Trợ lý ảo và thanh điều hướng dưới màn hình" width="260"></a>
  <a href="docs/screenshots/mobile-library.webp"><img src="docs/screenshots/mobile-library.webp" alt="Kho bài trên mobile, với lựa chọn nguồn bài học và thanh tìm kiếm" width="260"></a>
</p>

## Điểm nổi bật

- **Góp ý phát âm ngay trên máy.** Trong **Luyện đọc → Từng câu**, Pronunciada gợi ý từ hoặc âm cần luyện ở các câu mẫu được hỗ trợ, không gửi bản thu. Trong **Luyện nói**, **Luyện phát âm IPA** hướng dẫn khẩu hình và luyện từ âm đến câu.
- **Luyện các lỗi phát âm riêng.** Mục **Từ dễ nhầm** có 100 từ; **Nhịp và âm** có bài nghe chọn trọng âm, âm cuối và vị trí nối âm. Hai mục này không tự chấm bản ghi.
- **Học từ vựng theo chủ đề.** Trong **Kho bài → Thư viện**, luyện 42 cụm từ về giới thiệu bản thân, phỏng vấn, dev, data science, dẫn dắt đội nhóm, PM và quản lý công việc.
- **Tạo bài đúng chủ đề bạn muốn luyện.** Nhờ **Trợ lý Speakly** soạn một bản nháp, ví dụ “12 thành ngữ về làm việc nhóm, B1”. Bấm **Tạo bài** mới gửi yêu cầu tạo đến AI. Khi chưa bật AI, trợ lý vẫn chỉ cách dùng app từ sổ tay trên máy.
- **Biến lời thoại thành bài luyện.** Nghe lặp một câu, cụm từ hay từ trong phim. Nhập tệp phim kèm phụ đề có quyền sử dụng, hoặc nhập liên kết YouTube công khai có phụ đề phù hợp để luyện nghe chép.
- **Luyện ngắn hoặc tập sâu.** Buổi 5 phút dẫn bạn qua nghe mẫu, ghi âm, tự trả lời và hẹn ôn. Mục **Nâng cao** có bài nghe chép chỗ dễ sót, nói đuổi theo mẫu và kể lại cùng một chuyện trong 4, 3 rồi 2 phút.

Giao diện mặc định dùng tiếng Việt. Chọn **English** ở đầu trang nếu muốn đổi ngôn ngữ.

## Học hiệu quả hơn với AI

1. **Chọn mục tiêu.** Nhờ Trợ lý gợi ý bài vừa trình độ hoặc soạn bài theo tình huống bạn sắp gặp.
2. **Tự luyện trước.** Nghe, nói hoặc viết câu trả lời. Khi muốn đối chiếu, dùng chép lời và góp ý để tìm một điểm cần sửa.
3. **Thử lại và ôn sau.** Luyện lại câu vừa sửa, rồi lưu câu hoặc thẻ để ôn.

Các dịch vụ AI trực tuyến là tùy chọn và cần mạng; bạn có thể dùng khóa API riêng. Xem [cài đặt AI và dữ liệu được gửi](docs/ai-and-privacy.md) trước khi thêm khóa. Pronunciada xử lý bản thu ngay trên thiết bị sau khi tải mô hình.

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
