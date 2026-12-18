# Kiểm tra sao lưu trên iOS

Từ **Ôn tập → Sao lưu và khôi phục**, chuyển dữ liệu qua ứng dụng **Tệp** (Files). Trên web dùng chức năng sao lưu/khôi phục của Speakly hoặc nhập/xuất thẻ ôn. Hai loại JSON có cách nhập khác nhau:

- **Bản sao lưu** (`speakly-backup-1`): xem trước và chọn nhóm; chỉ nhóm được xác nhận mới thay thế. Chọn “Cho phép nhập hồ sơ phỏng vấn” trước khi chọn tệp nếu muốn đưa nhóm này vào bản xem trước. Khi xuất, phải chọn lại hồ sơ nếu cần. Bản mặc định không có hồ sơ.
- **Tệp thẻ ôn** (`speakly-cards-1`): gộp thẻ mới và lịch ôn chưa có. Không ghi đè thẻ trùng hay lịch hiện tại. Chọn đúng chức năng thay vì đổi đuôi tệp.
- Đây là bản chuyển nhóm dữ liệu học, không phải bản sao toàn bộ iPhone, TiDB hoặc dữ liệu trên web. Không xuất khóa API của app, bản ghi/chép lời tự động, cấu hình AI hoặc phiên đăng nhập. Nội dung người học tự nhập vào thẻ hoặc hồ sơ có thể nhạy cảm; chọn nơi lưu phù hợp. iCloud Drive sẽ do hệ thống quản lý.

**Phạm vi thực tế:** tám nhóm đã nối vào màn hình tương ứng: câu đã lưu, lịch ôn câu, thẻ kèm lịch thẻ, số liệu luyện nói, tốc độ nghe mẫu, kết quả nghe chép, vị trí từ chép sai và hồ sơ phỏng vấn (tùy chọn). Hai nhóm nghe chép chỉ chứa tối đa 20 kết quả và 12 mục ôn theo mã bài có sẵn. Không lưu câu trả lời, tệp cá nhân hoặc địa chỉ do người dùng nhập. Danh sách lỗi chỉ có bài ngoài kho sẽ bị bỏ qua, không làm rỗng danh sách cũ. Bộ đọc JSON biết cấu trúc web rộng hơn nhưng không để chọn các nhóm mà màn hình iOS chưa dùng chung: Buổi 5 phút, bài luyện riêng, bộ lọc. Các nhóm đó không được xuất hoặc áp dụng lên thiết bị. Mã thẻ người dùng trùng nhau hoặc trùng tiền tố dành riêng `starter-` làm tệp bị từ chối trước khi thay dữ liệu.

## Minh chứng (không dùng dữ liệu cá nhân)

Chạy `swift test --package-path ios/Packages/SpeaklyKit --filter 'files'` cho chuẩn bị/áp dụng bản xem trước, chọn nhóm, hồ sơ, gộp thẻ, đổi tiến độ giữa hai bước, hủy và giới hạn tệp. Chạy `bash ios/scripts/check-review-contract.sh` trên macOS cho phép đối chiếu các trường web ↔ iOS bằng fixture có sẵn. Các ca dưới đây chỉ đánh dấu sau khi đã thật sự chạy:

| Ca | Kỳ vọng |
| --- | --- |
| Web → Tệp → iPhone: `ios/Fixtures/review-web.json`, hủy ở trình chọn hoặc ở bản xem trước | Không đổi câu đã lưu, thẻ hay lịch. Không hiện thành công giả. |
| Chỉ chọn “Câu đã lưu”; hủy hộp xác nhận lần đầu, xác nhận ở lần thứ hai | Chỉ danh sách câu đã lưu được thay thế; tốc độ nghe, thẻ và mọi nhóm bỏ chọn vẫn còn. |
| Bản sao có hồ sơ: nhập/xuất mặc định; sau đó chọn rõ nhóm hồ sơ ở cả hai phía | Không có hồ sơ trong bản mặc định. Bản chọn chủ động có đúng trường; không hiển thị nội dung thô trên bản xem trước. |
| Xuất dữ liệu từ iPhone qua Tệp; thử hủy lưu; sau đó lưu và nhập sang web | Tệp JSON chỉ xuất hiện khi chọn nơi lưu. So sánh giá trị nhóm đã chọn, không chỉ việc web nhận tệp. |
| Nhập một bộ thẻ hai lần, đã có lịch ôn khác trước đó | Lần 1 báo đúng số thẻ/lịch mới, lần 2 không đổi gì; lịch đã có không đổi. |
| JSON sai định dạng hoặc không hoàn chỉnh; tệp >20 MB (sao lưu) hoặc >10 MB (thẻ); nhà cung cấp chưa tải tệp | Báo lỗi dễ hiểu, không lộ đường dẫn/nội dung tệp và không đổi dữ liệu. Với tệp iCloud còn tải, “Dừng chờ” không áp dụng dữ liệu kể cả khi quá trình tải hệ thống hoàn thành muộn. |
| iPhone màn hình nhỏ, cỡ chữ lớn nhất, tiếng Việt/Anh, VoiceOver và Reduce Motion | Cuộn đến được các nút, đọc được tiêu đề/nhóm/trạng thái/hộp xác nhận, không phải phân biệt chỉ qua màu, không có hiệu ứng chuyển động cưỡng bức. |

Mã định danh UI: `review.transfer.import.study`, `review.transfer.import.flashcards`, `review.transfer.import.profile`, `review.transfer.export.study`, `review.transfer.export.flashcards`, `review.transfer.group.<tên nhóm web>`, `review.transfer.restore`, `review.transfer.replace`, `review.transfer.merge`, `review.transfer.save`, `review.transfer.cancel`, `review.transfer.progress`, `review.transfer.stop`, `review.transfer.status`. Tên nút trong Tệp do iOS quyết định.
