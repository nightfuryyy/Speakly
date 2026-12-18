# iOS: ca mô phỏng Tạo bài, Trợ lý và Sao lưu

`FeatureFixtureTests` chạy bằng XCUITest trong job macOS/iOS Debug. Đối chiếu mã ca trong [ma trận nghiệm thu](parity-acceptance.md). Không dùng khóa, tài khoản, tệp người học hay gọi nhà cung cấp thật.

| Ca | Phần được kiểm trong suite |
| --- | --- |
| W06, W07 | Xem trước bản sao lưu, chọn nhóm, hủy ở trình chọn tệp hoặc hộp xác nhận, rồi mới thay thế; dữ liệu sao lưu chọn riêng, xuất/hủy lưu, tệp sai, loại hồ sơ theo mặc định; đối chiếu các nhóm đã xuất. |
| W06 | Nhập/gộp tệp thẻ, xuất ra 1 thẻ, nhập lại không ghi đè. |
| W02, G04 | Trợ lý tiếng Anh; mở trang sao lưu EN ở cỡ chữ Accessibility 3 và tới được nút hủy. Không thay cho kiểm tổng thể nhiều kích thước, màu và VoiceOver trên máy thật. |
| W29, C18 | Câu hỏi lưu câu và tạo bản nháp khi chưa có khóa; mở bản nháp không tự gửi; phiên âm IPA với phản hồi giả; không chèn trang hiện tại. |
| C18, C19 | Từ trợ lý mở bản nháp 8 thành ngữ, bấm tạo chủ động, mở bài, lưu, rồi mở lại sau chạy app mới. |
| C15, C20 | 503 giả: không có bài hỏng, bấm lại tạo được. Dừng trong lúc provider giả chờ: không ghi nhận bài thành công. Kiểm giới hạn và chặn batch kế tiếp có thêm test Swift Core. |

## Cách cô lập

- `-uiTesting -mockStudio` dùng actor `SimulatorStudioAI`, không có HTTP transport hay Keychain. Theo ca, `-mockStudioNoKey`, `-mockStudio503` hoặc `-mockStudioSlow` điều khiển trạng thái.
- `-uiTesting -reviewFilesFixture -fixtureRun <UUID>` dùng trình chọn/lưu giả. Tệp JSON tổng hợp được tạo trong thư mục tạm riêng, sau đó có cùng đường xử lý giới hạn/đọc/xem trước/áp dụng như thật. Export chạy thật phần tạo tệp JSON, ghi và đọc lại đúng byte, với trình lưu giả. Tiến độ mô phỏng nằm dưới `Smoke/<UUID>`. `-reviewFixtureLargeText` chỉ hoạt động khi đủ cờ trên.
- Tất cả tệp và điểm nối giả phải ở trong `#if DEBUG && targetEnvironment(simulator) && !INSTALL_A` (hoặc khi đã lồng trong `#if !INSTALL_A`). Job đóng gói Release chạy thêm `python3 scripts/verify-no-ui-fixtures.py out/*.ipa` sau hai bước `package.sh`; nếu executable có dấu hiệu nhánh giả, CI phải thất bại. Không cần xuất bản các IPA này.
- Chỉ báo “đã chạy” khi có kết quả XCUITest thực. Thử Files/iCloud hàng thật, ký/cài iPhone, VoiceOver và gọi AI thật (chỉ với sự đồng ý riêng và dữ liệu mẫu) vẫn là những cổng khác.
