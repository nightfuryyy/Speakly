# Đưa giao diện web di động của Speakly sang iPhone

**Mục tiêu:** khi mở app, người đang dùng web nhận ra ngay Speakly: nền giấy ấm, tiêu đề chữ có chân, điểm nhấn đỏ đất, khung bài có minh họa quán cà phê, nhãn “Trợ lý ảo” luôn dễ tìm và năm mục điều hướng. Giao diện chạy bằng SwiftUI, không phụ thuộc vào WebView, đăng nhập web hay kết nối mạng.

**Mốc so sánh:** [web đang phát hành](https://speakly-redesign.vigilanthibiscus32.chatgpt.site/), Sites v60 (`afe790a…`); [ảnh màn hội thoại](../screenshots/mobile-conversation.webp), [ảnh kho bài](../screenshots/mobile-library.webp). Đây là **ảnh web minh họa**, không phải ảnh app sau sửa. Đối chiếu màn đang chạy và tìm ảnh chụp theo kích cỡ trong [hướng dẫn so sánh web/Simulator](mobile-visual-parity.md). Mã React/CSS trong [web GitHub](https://github.com/nightfuryyy/Speakly/tree/7e14a487702e16faa30a490b0cdbb3ea3c8505f1/src) cho biết cách các khu vực co giãn: `style.css`, `today.css`, `guide.css` và các trang học. Không đồng nhất commit Sites với commit GitHub.

**Nền iOS:** đúng [commit đã dùng đóng gói IPA](https://github.com/nightfuryyy/Speakly/commit/7781a18af8ca78f6b88271684cfe3ed612b93bea). Tách nhánh `ui/ios-web-mobile-parity` cho thay đổi; `qa/ios-web-mobile-parity` để chạy CI trên đúng nội dung sắp bàn giao. Không sửa `master`, `ios-main`, nhánh đóng gói hoặc bản IPA cũ; không phát hành app từ hai nhánh này.

| Hạng mục | Đối chiếu và cách làm | Tiêu chí kiểm tra |
|---|---|---|
| Khung ứng dụng | Màu nền `#f8f6f1`, mặt thẻ `#fdfcf9`, chữ `#282820`, nút đỏ `#ab432d` khi sáng. Một lớp thiết kế dùng chung ở App và Features; chữ hệ thống co giãn, tiêu đề serif, nhãn nhỏ mono. Thanh công cụ và thanh tab vẫn là điều khiển iOS. | Năm tab đúng thứ tự, có nhãn; Trợ lý và Cài đặt mở đúng chức năng; không làm mất ngữ cảnh điều hướng hoặc vô tình kích hoạt AI. |
| Hôm nay và Trợ lý | Màn “Luyện phát âm” có ba lối tắt vào thẳng bài IPA, từ dễ nhầm và nhịp âm. Đưa cảnh cà phê và tên bài vào đầu thẻ; gắn nhãn trình tự nghe, nói, nghe lại với trạng thái bài thật. Nút học tiếp mở đúng luồng, không thêm mục giả cho giống ảnh. Trợ lý có nhãn và phân biệt hướng dẫn cục bộ với nội dung phải gửi. | Mở mới khi ngoại tuyến; nghe mẫu, ghi, nghe lại, lưu; mở/đóng Trợ lý, chuyển tab và quay lại bài. Khi đang ghi không mở lối tắt làm gián đoạn. |
| Kho bài | Bố cục theo nguồn và loại bài; thao tác chính cho Studio/YouTube, tìm nội dung và quay lại; dùng nội dung công khai đi kèm hoặc mở đúng màn hình cho nguồn trực tuyến. | Thao tác thực sự dẫn đến nội dung phù hợp; tìm không thấy có cách quay lại; không gửi nội dung tìm kiếm, không tự tải kho riêng. |
| Ôn tập, Tiến độ, Nâng cao | Đưa các khu vực học thành thẻ và nhóm hành động, giữ dữ liệu, nút chỉnh sửa và cách xử lý nhắc ôn của app. Không dùng con số minh họa cho tiến độ cá nhân. | Mở đủ ba tab, chọn bài/kiểu ôn, trở lại trang chính; dữ liệu đã lưu và mốc ôn không đổi. |
| Co giãn và khả năng tiếp cận | Nhóm nút tự xuống dòng hoặc xếp dọc khi thiếu chỗ; không ép một hàng bằng cỡ chữ quá nhỏ. Tôn trọng vùng an toàn, bàn phím, chế độ tối, cỡ chữ trợ năng và chạm tối thiểu 44 pt cho thao tác chính. | Thử màn hẹp/rộng, dọc/ngang, sáng/tối, chữ mặc định/lớn; kiểm tra nhãn tiếng Việt dài, nút cuối trang và trường nhập khi bàn phím mở. Nêu rõ cấu hình nào chưa chạy. |

**Quy trình nghiệm thu**

1. Kiểm tra phạm vi diff so với IPA gốc, đầu mối điều hướng, khai báo target, tài nguyên ngoại tuyến và bản dịch Việt/Anh. Chạy lại hợp đồng nội dung, phân lớp, danh mục test. Các bài kiểm thử dùng dữ liệu mô phỏng, không có mã mời thật, khóa hoặc bản ghi cá nhân.
2. Trên nhánh QA: biên dịch app và test bằng Xcode; mở mới ở Simulator; chạy nhóm test mới/bị ảnh hưởng trước để tìm lỗi. Kiểm tra cấu hình màn hình và cỡ chữ với hình học nút/đích đến, không thay bằng kết luận từ CSS.
3. Chạy một lượt đầy đủ trên ứng viên cuối; bộ đối chiếu phải khớp đúng tên từng test, không bỏ qua. Ghi SHA, thiết bị/runtime, trạng thái và số ca thực sự chạy. Không tải lên log thô, dữ liệu người dùng, khóa hay IPA.
4. Khi xem kết quả, phân biệt **test giao diện/điều hướng đã qua** với **hình ảnh đã kiểm tra bằng mắt**. Chỉ gọi là đã kiểm trên iPhone thật hoặc iOS 17 khi thực sự có bằng chứng. Mic, đường âm thanh, thông báo khi khóa và độ phản hồi trên máy thật vẫn cần kiểm riêng.

**Phạm vi giữ nguyên:** hành vi kích hoạt bằng tệp mời, chọn Gemini/Groq cho văn bản, xác nhận trước khi gửi, khóa cá nhân và lưu trữ cục bộ. Không sao chép các nút tải lên/chia sẻ hay kết nối dịch vụ nếu iOS chưa có luồng thật. Hệ thống chọn tệp, xin quyền mic và màn hình cấu hình chuyên sâu vẫn dùng giao diện iOS. Mục tiêu là các màn chính và lối vào nhất quán, không phải mọi bài con giống web từng điểm ảnh.
