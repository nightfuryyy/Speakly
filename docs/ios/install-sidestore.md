# Cài thử Speakly trên iPhone (iOS 17+)

Đây là thử nghiệm nội bộ, chưa phải bản App Store. Chưa có bằng chứng máy thật cho đến khi người thử hoàn tất checklist dưới đây.

1. Dùng giao diện [SideStore](https://docs.sidestore.io/docs/installation/prerequisites) chính thức và làm theo [hướng dẫn cài](https://docs.sidestore.io/docs/installation/install) đúng phiên bản iOS. Cần một máy tính cho lần đầu, ghép đôi, Developer Mode và LocalDevVPN. Không gửi cho ai tệp ghép đôi hay thông tin Apple Account.
2. Chỉ nhận bản A và B từ kênh giới hạn người nhận do chủ dự án xác nhận. Kiểm SHA-256 do người phát cung cấp. File IPA chưa ký không thể chạm để cài thẳng. Trong SideStore, mở My Apps, bấm **+**, chọn A từ Files, để SideStore ký lại bằng tài khoản của chính bạn.
3. Mở Speakly, chọn một số dễ nhớ khác 0; ghi số, phiên bản, build, bundle ID thực. Cài **đè** B cùng tài khoản, không xóa A. Kiểm lại các giá trị trong **Thông tin bản cài**. Nếu bundle ID thay đổi hoặc app mới cài song song, dừng thử, không xóa bản cũ.
4. Khi có Wi-Fi và LocalDevVPN, chọn bộ đếm ngày trong My Apps để gia hạn thủ công. Với tài khoản miễn phí, đặt nhắc trước hạn 7 ngày; không dựa vào tự động. Thử khi thiếu Wi-Fi hoặc VPN, khôi phục kết nối rồi gia hạn lại. Khi hết hạn, thử ký lại cùng bản trước khi nghĩ đến gỡ app. Gỡ app có thể xóa toàn bộ dữ liệu.

## Kênh đóng gói

Trên repo công khai, CI chỉ tạo và kiểm chứng IPA tạm trên runner. Không đưa IPA, dSYM, tệp ghép đôi hoặc log nhạy cảm lên Release, Pages hoặc artifact công khai. Bản thử có thể lấy từ GitHub Actions **trong repo private** do chủ dự án kiểm soát, có cùng mã đã rà, push vào `ios-main`; tệp hết hạn sau 3 ngày. Kiểm hạn mức của repo riêng trước khi build. Không cần đăng nhập ChatGPT trong app.

## Phiếu nghiệm thu (chưa thực hiện)

- [ ] Model máy, bản iOS 17.x, ngày thử, SHA, build A và B, bundle ID sau ký.
- [ ] Số kiểm tra còn nguyên sau cập nhật A → B; app mở sau gia hạn thủ công.
- [ ] Đã thử thiếu Wi-Fi/VPN, khôi phục thành công; không mất dữ liệu.
- [ ] Nếu cập nhật lỗi: giữ app đang cài; dùng bản cuối đã xác nhận và cùng danh tính ký. Không xóa dữ liệu để “sửa” lỗi.
