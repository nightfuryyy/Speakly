# Trước khi phân phối Speakly iOS

Bản thử là mã nguồn để xác minh kỹ thuật. **Chưa qua các điều kiện dưới đây, không phát IPA, bật nguồn cập nhật hoặc phát hành lên App Store.** Không dùng khóa thật, nội dung có thông tin cá nhân hoặc bản thu của người học trong CI. Tình trạng chức năng: [đối chiếu web v60](parity.md).

## Xem lại với từng nhà cung cấp

- **Gemini:** [điều khoản Gemini API](https://aistudio.google.com/docs/terms) quy định đối tượng từ 18 tuổi, sử dụng để phát triển cho mục đích nghề nghiệp hoặc kinh doanh, không phải ứng dụng tiêu dùng hoặc có khả năng được người dưới 18 tuổi sử dụng. Kiểm tra khu vực và gói dịch vụ trước bất kỳ lượt thử thật nào. Gói không trả phí có thể dùng nội dung gửi/nhận để cải tiến sản phẩm, bao gồm đánh giá bởi con người; không gửi thông tin cá nhân, bí mật hay nhạy cảm. Khóa cá nhân và nút xác nhận không thay thế các điều kiện này. Chưa đủ căn cứ để phát hành chức năng này cho người học đại trà. Nếu đối tượng không phù hợp, phải loại bỏ đường gọi tương ứng khỏi bản phân phối hoặc chọn dịch vụ phù hợp rồi kiểm thử lại.
- **Groq, OpenRouter, địa chỉ tương thích:** xác nhận điều khoản, cách lưu và nơi xử lý cho từng cấu hình. OpenRouter có thể chuyển tiếp yêu cầu sang nhà cung cấp khác. Đối chiếu quyền gửi chữ, tạo giọng và gửi bản ghi độc lập. Kiểm tra việc tắt AI, đổi nhà cung cấp, xóa khóa và thu hồi quyền trong lúc đang chờ đều ngăn lượt thử tiếp theo.
- **Video, máy chủ bài công khai:** xác minh lưu dữ liệu và thông tin định danh khi người học chủ động tải. Không mặc định rằng dùng một trình phát nhúng riêng tư đồng nghĩa bên nhận không xử lý dữ liệu.
- **Âm thanh và mô hình:** chốt quyền phân phối bản thu, giọng và mô hình theo từng tài nguyên. Không xuất bộ MP3 riêng, dữ liệu người dùng, khóa, bản ghi hoặc nội dung chưa được duyệt. Chưa có Pronunciada hoặc nhận xét âm vị trong ứng dụng.

## Dữ liệu, thiết bị và quyền riêng tư

| Tác vụ | Phạm vi cần đối chiếu trên bản đóng gói |
|---|---|
| Nghe, thu, so chữ cục bộ | Không tự gửi bản ghi. Mở mic từ thao tác người dùng; yêu cầu nhận dạng tại máy. Đổi quyền, thay tai nghe, gián đoạn, bản thu mới bị lỗi. Không tự dùng lại bản thu cũ để gửi. |
| Nhận xét trực tuyến | Chỉ gửi sau xác nhận đúng lượt thu. Kiểm tra host, model, nội dung, thời lượng và ai có thể nhận bản dự phòng. Một lượt tối đa 120 giây, gồm chờ và thử lại. |
| Dữ liệu lưu tại máy | Thử khóa/mở khóa khi đang nhập, cập nhật, chuyển tài khoản hoặc ký lại. Kiểm tra tệp thực tế trong Application Support và chính sách sao lưu của thiết bị; không suy từ bản xuất JSON. Xác minh Keychain chỉ trên máy và chỉ khi mở khóa. |
| Mở tệp | Thử hủy iCloud đang tải, JSON hỏng hoặc quá lớn, tệp có tên trùng, lỗi ghi đĩa. Không sửa tệp nguồn. Mở lại để kiểm tra cả danh mục và dữ liệu đã lưu. |
| Phân phối | Đối chiếu [hướng dẫn quyền riêng tư của Apple](https://developer.apple.com/app-store/app-privacy-details/), mục đích truy cập API, thư viện và bên nhận. `PrivacyInfo.xcprivacy` là cấu hình bản thử, không phải xác nhận không thu thập. Không đánh dấu “không thu thập” chỉ vì không có máy chủ Speakly trung gian. |

## Đo trên bản ký, không suy từ số bài test

Ghi phiên bản máy/iOS, mã commit, cấu hình và số đo tổng hợp; không lưu nội dung, địa chỉ cá nhân hay bản ghi. Những mục này **chưa có số đo thiết bị**:

1. Trên máy đời thấp nhất được hỗ trợ, thử 5 lần mở lạnh. Tách thời gian cài, khởi động và hiện câu đầu có thể bấm nghe. Mốc smoke trong CI tính cả cài vào simulator nên không phải thời gian khởi động trên iPhone.
2. Với dữ liệu tổng hợp, tìm liên tiếp trong gói thẻ gần giới hạn và 100 bài tự nhập. Đo thời gian đến kết quả cuối, kiểm tra thứ tự và hủy yêu cầu cũ. Ca `largeBackupSearchUsesOneOffUIIndexAndReturnsAPageOfStableHits` in thời gian tìm trong 17.200 thẻ mẫu (~19,49 MB); ca `studyPreindexSearchPreservesStableOrderingAndAllSixFieldsAtCapacity` kiểm từng cột trong 100 bài. Số đo Swift package không bao gồm thời gian SwiftUI hiển thị hay chờ gõ.
3. Đo bộ nhớ trước/sau 90 giây ghi ở đầu vào 48 kHz, nghe lại, đổi đường âm thanh, gỡ màn hình. Thử 10 chu kỳ mở/đóng trình phát YouTube sau khi xác nhận quyền truy cập; kiểm tra bộ nhớ và tài nguyên còn giữ. Không dùng dữ liệu thật của học viên.
4. Màn hình nhỏ, xoay ngang/dọc, cỡ chữ hỗ trợ lớn, tương phản cao, VoiceOver, VI/EN. Kiểm tra nút dừng, hội thoại phỏng vấn, chọn nhóm sao lưu, thẻ, từ sai và nhắc ôn khi đang nhập tệp.
5. Thử cài A rồi cập nhật B không xóa dữ liệu theo [phiếu kiểm](install-sidestore.md). Chưa bật tài khoản máy chủ; xem [điều kiện đăng nhập](native-account-gates.md).
