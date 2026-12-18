# Nhắc ôn trên iPhone

Trong **Cài đặt → Ôn tập**, chọn giờ địa phương, chọn cách nhắc rồi bật **Nhắc ôn**. Mặc định tắt; chỉ xin quyền khi bạn bật. Nếu đã từ chối, mở **Cài đặt thông báo**, cấp quyền rồi trở lại Speakly và bật lại. Tắt công tắc để gỡ thông báo ôn đang chờ và đã hiện. Bạn vẫn học bình thường khi không cấp quyền.

- **Hằng ngày**: một lời mời luyện tập theo giờ địa phương, kể cả khi chưa có bài đến hạn.
- **Chỉ khi có bài đến hạn**: lấy hạn sớm nhất của **câu đã lưu, thẻ đã chấm và Buổi 5 phút đã hẹn**. Không dựa vào số thẻ mẫu chưa học. Chỉ hẹn một lần vào khung giờ đầu tiên không sớm hơn hạn thật. Ví dụ bạn chọn 19:00, thẻ đầu tiên đến hạn lúc 19:05: hẹn 19:00 ngày mai. Chưa có lịch thì không gửi.
- Mở lại ứng dụng, chấm thẻ, bỏ lưu, nhập nhóm dữ liệu được hỗ trợ hoặc hẹn lại Buổi 5 phút để cập nhật lịch. Không có tác vụ nền tự lập chuỗi lời nhắc. Giữ nguyên hạn ôn thực. Thông báo không nêu nội dung, tên bài hoặc số thẻ. Tập trung và Tóm tắt theo lịch của iOS có thể làm chậm thời điểm hiển thị.

**Chạm thông báo:** Speakly đợi tải dữ liệu rồi mở danh sách phù hợp. Nếu đang ở màn hình sao lưu mà chưa nhập hoặc xuất, ứng dụng quay về Ôn tập. Khi bạn đang chọn tệp, xem trước, xác nhận, sửa thẻ, ghi âm hay luyện trong màn hình con, ứng dụng chờ đến lúc bạn hoàn tất hoặc thoát. Nếu mục không còn, ưu tiên màn Ôn tập thay vì mở lại dữ liệu cũ. Không tự bật mic.

## Lưu ý kỹ thuật

Bản B giữ một mô hình duy nhất và đăng ký delegate trong ứng dụng. Bản A chỉ kiểm tra cài đặt. Không dùng APNs, định danh người dùng, tài khoản, badge hay âm thanh. Lời nhắc hằng ngày dùng giờ/phút không buộc múi giờ; chế độ theo hạn dùng một thời điểm có ngày và múi giờ xác định, tính lại khi ứng dụng hoạt động. Chuyển giờ mùa hè: bỏ qua khung giờ không tồn tại; lấy lần đầu nếu giờ lặp. Kiểm trên máy thật trước khi kết luận. Không đưa lịch nhắc vào bản sao lưu web.

## Hợp đồng và nghiệm thu

- Giờ đề xuất 19:00. Tiếp nhận cấu hình cũ dưới dạng hằng ngày, không tự đổi quyền.
- Chỉ xin quyền khi bật trực tiếp. Không cấp quyền, quyền bị thu hồi hoặc chỉ cho phép tạm thời: tắt và gỡ lịch. Không bật lại ngầm sau khi người học chỉnh quyền trong Cài đặt iOS. Không nhập lịch nhắc từ file backup web hay đồng bộ tài khoản.
- Định danh duy nhất `speakly.review.daily.v1`. Chỉ thay lịch của tính năng này. Chỉ báo đã đặt sau khi khớp yêu cầu đang chờ và kiểm tra lại quyền. Giữ lịch ở `speakly.review.reminder.v1` trong vùng tùy chọn của app (manifest hiện có CA92.1). Không lưu trạng thái quyền iOS làm nguồn quyết định.
- Swift Testing: `ReviewReminderTests.swift` dùng fake service và vùng tùy chọn kiểm thử riêng. Chạy trong GitHub Actions cùng gói SpeaklyKit. Xác minh mặc định không hỏi, từ chối/hạn chế, thu hồi, khởi động lại, mất lịch, thay giờ/ngôn ngữ, tắt ngay lúc cấp quyền hoặc ghi lịch, lỗi ghi, dữ liệu hỏng, mốc ngay trước và sau hạn, hủy khi không còn lịch, định tuyến, thay đổi múi giờ và thời điểm đổi DST.
- **Chưa thể nghiệm thu chỉ bằng test giả.** Trên iPhone iOS 17 thật: dùng bản cài mới, từ chối rồi cấp lại, lên lịch sau 2 phút ở chế độ máy bay, đưa app về nền, chạm khi app đang chạy và sau khi thoát. Kiểm tra vào đúng Ôn tập, không ngắt ghi âm, đổi giờ không có hai thông báo, tắt không ảnh hưởng lịch khác. Lặp lại khi đổi VI/EN, múi giờ, cỡ chữ lớn, VoiceOver và chế độ Tập trung. Ghi phiên bản/thiết bị và kết quả; không lưu ảnh chứa dữ liệu cá nhân.

Tham chiếu Apple: [lịch cục bộ](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app), [đăng ký delegate đúng lúc](https://developer.apple.com/documentation/usernotifications/unusernotificationcenter/delegate), [thay yêu cầu cùng ID](https://developer.apple.com/documentation/usernotifications/unnotificationrequest/identifier).
