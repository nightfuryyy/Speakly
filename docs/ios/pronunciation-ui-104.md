# Màn phát âm sau build 104

Nhánh này đối chiếu gói iOS 104 (0cec485) và web master (7e14a48). Nó đổi cách tìm và luyện IPA, Từ dễ nhầm, Trọng âm, Âm cuối, Nối âm và Nhịp câu. Không thêm nhận dạng tự động, điểm âm vị hoặc mô hình. Không thay quyền mic, trình gửi AI hay Cài đặt AI.

- IPA: chia Nguyên âm đơn, Nguyên âm đôi, Phụ âm; hai từ mẫu bấm nghe trực tiếp; chọn Nghe phân biệt hoặc Nói theo. Chỉ chấm đáp án nghe khi mẫu đã phát hết thành công. Có thể luyện lại cặp chọn nhầm trong phiên.
- Phần nói giữ hướng dẫn môi, lưỡi và luồng hơi; ghi, dừng, nghe lại hoặc nghe mẫu nối tiếp bản thu. Không giữ bản thu khi đổi nội dung/rời bài. Chuyển tốc độ không thay đổi bản thu.
- Tốc độ mẫu dùng đúng tùy chọn cục bộ của Hôm nay: 0,5×, 0,75×, 1× hoặc 1,25×. Khi đã ở 0,5× sẽ không có nút “nghe chậm” giả. Trạng thái lỗi và nút dừng hiện ngay cạnh nhóm đã bắt đầu phát hoặc ghi, không lặp cùng một lỗi.
- Nguồn hiển thị dựa trên tệp âm thanh thực sự đi kèm, không dựa vào đường dẫn trong danh mục. Với gói device-voice, dùng giọng Anh–Mỹ trên máy; không tải bộ MP3 hay dùng dịch vụ AI. Thiếu giọng hoặc gián đoạn thì vẫn đọc hướng dẫn.

## Nghiệm thu tiếp trên Xcode và iPhone

1. Trên Simulator nhỏ và lớn, thử sáng/tối, VI/EN, chữ lớn và xoay ngang: mở nhóm cặp âm, nghe hai mẫu, không trả lời khi phát chưa xong, sang Nói theo, thu/dừng/nghe lại, đổi mục. Kiểm 44 pt cho hai mẫu, nút nói và bộ chọn, không cắt chữ. Các ca PronunciationCoverageUITests dùng âm thanh giả, không chứng minh phát thật.
2. Trên iPhone, thay tốc độ từ Hôm nay và xác nhận IPA dùng đúng lựa chọn sau khi mở lại; mẫu chậm không làm chậm bản thu khi so sánh. Thử loa/tai nghe, bỏ quyền mic hoặc thiếu giọng Anh–Mỹ; nghe VoiceOver thông báo lỗi đúng một lần cho đúng thao tác. Kiểm chuyển bài/rời bài khi đang thu không lưu lại bản thu.
3. Khi có gói bản mẫu được phép dùng, thử tệp có sẵn và tệp không có riêng; phiên không có tệp phải ghi nguồn “Giọng Anh–Mỹ trên máy”, không hiện “Bản mẫu đi kèm”.
