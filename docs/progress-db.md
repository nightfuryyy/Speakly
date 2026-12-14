# Tiến độ cá nhân và TiDB

**Tải lại trong cùng thẻ** không cần máy chủ. Luyện nói, Theo phim, Bài đọc và Tài liệu có sẵn khôi phục vị trí theo mã bài trong lịch sử trình duyệt khi bài còn khả dụng. Lộ trình 5 phút, dấu trang, lịch ôn và thống kê vẫn dùng bộ nhớ cục bộ. Không ghi bản thu, nội dung đã nhập, khóa API hoặc cuộc trò chuyện vào lịch sử. Mở một thẻ mới không phải thao tác khôi phục vị trí.

**Lưu tiến độ trên TiDB** là tính năng riêng, không phụ thuộc lựa chọn nguồn giáo trình. Không dùng tài khoản đọc giáo trình để ghi dữ liệu người học. Bản ngoại tuyến và máy chủ danh mục độc lập không tự nhận diện người dùng và không bật đồng bộ.

## Cấu hình trên ChatGPT Sites

1. Dùng TiDB Cloud tương thích MySQL và [trình điều khiển HTTP cho Workers](https://docs.pingcap.com/tidbcloud/integrate-tidbcloud-with-cloudflare/). Tạo cơ sở dữ liệu riêng, chẳng hạn `speakly_progress`, ngoài cơ sở dữ liệu [giáo trình](content-db.md). Trong phiên quản trị bảo mật, xác nhận đúng đích rồi chạy [002_learner_progress.sql](../db/migrations/002_learner_progress.sql) **trên kho tiến độ**. Nếu bảng đã tồn tại, kiểm tra lược đồ thay vì ghi đè.
2. Tạo tài khoản SQL riêng với mật khẩu mới. Chỉ cấp `SELECT, INSERT, UPDATE` trên `speakly_progress.learner_progress`. Kiểm tra quyền kế thừa: không DDL, không truy cập giáo trình, không cấp quyền toàn cụm. Không dùng mật khẩu từng gửi qua chat; thay mật khẩu đã lộ ở nơi quản trị.
3. Trong **bí mật máy chủ** của Site, đặt `TIDB_PROGRESS_DATABASE_URL` theo mẫu `mysql://<user>:<encoded-password>@<cluster>.tidbcloud.com/speakly_progress`. Không đưa chuỗi kết nối thật vào trình duyệt, tệp cấu hình xuất bản, Git, lệnh shell hay log. Không chấp nhận người dùng root, kho test, liên kết không đúng miền, hoặc trùng kho / người dùng với kho giáo trình trên cùng máy chủ.
4. Chỉ tại điểm vào **được ChatGPT Sites xác thực**, lấy ID ổn định mà nền tảng gắn vào yêu cầu. Thêm import và nhánh sau vào Worker hiện có, trước xử lý AI và tệp tĩnh. Giữ cấu hình build `ssr: { target: 'webworker', noExternal: ['@tidbcloud/serverless'] }`.

```js
import { progressResponse } from './progress.js'

// Trong fetch(request, env), sau khi tạo url:
if (url.pathname === '/__speakly/progress')
  return progressResponse(request, env, request.headers.get('oai-authenticated-user-id'))
```

Không sao chép cách đọc header này vào máy chủ độc lập. Với máy chủ khác phải xác minh danh tính phía máy chủ, rồi truyền ID đã xác minh làm đối số thứ ba. Không dùng email hoặc ID do giao diện cung cấp. Không cần thay đổi quyền truy cập của website công khai.

5. Phát hành lại sau khi cấu hình. Dùng hai tài khoản thử riêng: **Tiến độ → Kiểm tra bản lưu TiDB → Đăng nhập bằng ChatGPT** nếu cần, kiểm tra lại và **Bật tự lưu trong thẻ này**. Lưu một câu, chờ thông báo đã lưu, tải lại, kiểm tra từ trình duyệt khác cùng tài khoản và xác nhận tài khoản thứ hai không thấy bản lưu. Không có biến kết nối thì nút kiểm tra chỉ báo chưa bật, không tự tải dữ liệu lên. Khi không đồng bộ được, xuất bản sao lưu JSON trước khi xóa dữ liệu trình duyệt.

## Phạm vi và an toàn

- Tùy chọn trong từng thẻ, xác minh lại sau mỗi lần tải trang. Không tự khôi phục hoặc ghi đè khi dữ liệu hai bên khác nhau. **Dùng bản trên máy** thay thế bản TiDB sau xác nhận. **Khôi phục từ TiDB** chỉ thay các nhóm tương ứng trên máy sau xác nhận và tắt tự lưu. **Tắt tự lưu** dừng lượt chờ, không xóa bản đã lưu.
- Chỉ 7 nhóm: thống kê, câu đã lưu, lịch ôn câu, tốc độ nghe, điểm nghe chép, mã bài hoàn tất và lộ trình 5 phút. Không đồng bộ hồ sơ, flashcard tự nhập, từ gõ sai, câu trả lời, khóa API, tệp, bản thu hay nội dung phim. Không đồng bộ khi có nhóm hỏng, mã cũ chứa tiêu đề riêng hoặc bản ghi vượt 96 KiB. Các nhóm trong trình duyệt gắn với thiết bị, không tự tách theo tài khoản: tránh bật tự lưu trên trình duyệt dùng chung.
- Một hàng mỗi người, tìm bằng khóa chính băm SHA-256 từ ID riêng của Site. Mỗi bản lưu mang phiên bản UUID ngẫu nhiên để chặn cập nhật từ thẻ cũ. Dừng khi có xung đột, đổi tài khoản hoặc lỗi. Giới hạn yêu cầu theo mỗi Worker, không thay thế kiểm soát lưu lượng toàn hệ thống. Chốt chính sách lưu giữ và xóa dữ liệu với quản trị viên trước khi mở rộng.
- Kiểm thử: `node --test tests/progress.node.js tests/content.node.js` và `npm test -- tests/progress.spec.js tests/lesson-position.spec.js`. Các kiểm thử dùng dữ liệu giả, không thay cho xác minh trên TiDB Cloud đã cấu hình.
