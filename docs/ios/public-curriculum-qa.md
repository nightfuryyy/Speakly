# Kho bài công khai trên iOS

**Kho bài → Duyệt kho trực tuyến** tải danh mục khi người học bấm **Tải nhóm này**. Ứng dụng chỉ lưu lựa chọn nguồn trên thiết bị; dữ liệu máy chủ nằm trong RAM. Không gửi yêu cầu khi mở màn hình, đổi tab, khởi động lại, nối mạng hoặc chỉ đổi danh mục. Nút **Nội dung có sẵn** đổi lại nguồn và xóa nội dung tải tạm.

| Nhóm | Nội dung dùng trong app | Giới hạn |
| --- | --- | --- |
| Chủ đề và hỏi đáp, bài nói, đọc, tình huống, phỏng vấn, từ vựng | Các màn học dùng bài tải tương thích và bài có sẵn; trang tải cho xem riêng bài không tương thích. | ID và câu đã lưu không đổi nếu bản máy chủ sửa nội dung của một vị trí cũ. Lối đến bài gốc/nhắc ôn dùng bản gốc. |
| Film | Lời Anh/Việt, mốc câu, trang nguồn và phần ghi công. | Không phát phim hoặc MP3 gốc từ API; giọng trên máy đọc câu. |
| Dialogue | Nghe chép đoạn hội thoại bằng giọng trên máy. Nếu đã tải phim cùng ID, dùng tên phim; nếu chưa có, vẫn hiện hội thoại với nhãn chung. | Bản tải mới có điểm trong lượt, không đẩy vào lịch ôn các ID có sẵn. Không suy đoán phim từ thứ tự máy chủ. |
| Song | Lời bài, cụm từ, điền từ, giai điệu tổng hợp trong giới hạn khi có, ghi công và liên kết bản thu gốc khi hợp lệ. | Không tải giọng hát, không biến tên MP3 thành URL. |
| Watch | Thẻ luyện xem, nhiệm vụ và liên kết nguồn được phép, mở bằng thao tác riêng. | Không mở trước, phát trong app, lấy phụ đề tự động hay trộn với YouTube/tệp riêng. |
| IPA, từ phát âm, trọng âm, âm cuối, nối âm | Các màn phát âm vẫn dùng bản đã kiểm trong app. | Không yêu cầu loại này từ API. Chưa có nối đầu ra làn âm/điểm đọc phù hợp bản native. |

Kiểm chứng không dùng dịch vụ thật: `node ios/scripts/check-public-curriculum.mjs` tạo fixture từ manifest gốc và chính hàm xuất của Worker (8 phim, 24 hội thoại, 6 bài hát, 24 nguồn xem). Swift kiểm ID, giới hạn, liên kết, chọn nguồn, hủy yêu cầu, ghép theo ID và bài dự phòng; Simulator kiểm mở lại bài qua thư viện và trở về kho có sẵn.

Ca trên máy thật: tải một nhóm chủ đề rồi mở hỏi đáp; tải riêng hội thoại và chấm bằng giọng trên máy; kiểm trang nguồn và ghi công của phim, bài hát và nguồn xem. Tắt mạng và khởi động lại: ứng dụng vẫn mở bài đầu, không tự tải. Thử lỗi làm mới sau một lượt tốt và thử VoiceOver/cỡ chữ lớn. Cần xác nhận endpoint thật, hành vi giọng nói và trình duyệt hệ thống trước phát hành; fixture không chứng minh các mục này.
