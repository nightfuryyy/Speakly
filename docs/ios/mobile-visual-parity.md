# Đối chiếu giao diện iPhone với web di động

Ba loại chứng cứ khác nhau: **ca chức năng**, **ảnh hai giao diện thật đặt cạnh nhau**, **thử trên iPhone thật**. Ca Simulator xanh không chứng minh bố cục đã giống web; ảnh giống nhau cũng không chứng minh thu âm, VoiceOver hoặc API hoạt động.

## Chụp cùng một trạng thái

- **Web:** [Speakly đang chạy](https://speakly-redesign.vigilanthibiscus32.chatgpt.site/), tiếng Việt, sáng, cỡ chữ thường, không tài khoản, không tiến độ, không gửi dữ liệu đến API riêng. Nhà kiểm thử chạy `node ios/scripts/capture-web-parity.cjs <thư-mục-mới>` sau khi cài Playwright/Chromium theo lockfile; có thể truyền URL bản dựng local công khai làm đối số cuối. Tệp `reference.json` ghi thời điểm UTC, URL, tên các asset JS/CSS, phiên bản engine, viewport và tiêu đề quan sát được. Không gọi đây là Safari; không tự gắn nhãn v60/Git SHA nếu chưa chứng minh phiên bản. Bản web công khai ngày 19/12/2026 dùng `index-BRNPtl8p.js` và `index-Do0EzrAw.css`.
- **iOS trước:** đúng mã của IPA `7781a18af8ca78f6b88271684cfe3ed612b93bea`. Chỉ ghép ca chụp ảnh mới vào target UITest, không ghép view mới. **iOS sau:** nguồn ứng dụng của candidate. Bắt đầu mỗi ca với UUID fixture mới, AI và âm thanh mô phỏng, nội dung kèm ứng dụng, không mở cài đặt tài khoản. Các ảnh phải lấy từ cửa sổ app; chỉ xuất đúng sáu PNG có tên cố định.
- Sáu trạng thái: Hôm nay (câu đầu buổi cà phê), Kho bài (nội dung kèm ứng dụng), Ôn tập (hồ sơ trống), Tiến độ (chưa học), Nâng cao (danh sách), Trợ lý (mở từ Hôm nay, chưa gõ/chưa gửi). Hai nền tảng có thể khác nội dung/thống kê hoặc màn hình ôn mặc định. Ghi khác biệt đó, không seed tiến độ người thật hay trang điểm ảnh cho khớp.
- Chuẩn so trực tiếp: SE 3 **375×667 pt, @2x**, và 17 Pro Max **440×956 pt, @3x**, iOS 26.2, dọc, sáng, chữ Large thường. Thiết bị **402×874 pt, @3x** chỉ ghép nếu kích thước ảnh thật trùng; không tự thay model. Web dùng cùng viewport CSS chứ không giả thanh trạng thái/Safari. Giữ toàn bộ ảnh, cả mép an toàn, không crop/warp. Cỡ chữ trợ năng, nền tối, bàn phím và xoay ngang là kiểm khả dụng riêng, không phải ảnh mẫu sáng.
- Đặt sáu ảnh tên `today/library/review/progress/advanced/assistant.png` vào thư mục tương ứng. Lệnh dưới đây dùng Pillow, kiểm đủ ảnh, kích thước và DPR trước khi ghép. Xem PNG nguyên gốc để đọc chữ nhỏ.

```bash
python3 ios/scripts/compose-visual-parity.py --viewport compact \
  --web web/compact --before native-before-compact --ios native-after-compact --out compare-compact
python3 ios/scripts/compose-visual-parity.py --viewport large \
  --web web/large --ios native-after-large --out compare-large
```

## Tiêu chí ký duyệt bằng mắt

1. Nhìn ở kích thước thật: logo và cài đặt ở đâu? “Trợ lý ảo” còn chữ dễ nhận ra không? So thứ tự, tên, biểu tượng, trạng thái chọn của bốn tab. iOS dùng thanh điều hướng, thanh tab và sheet của hệ thống; Nâng cao nằm trong Kho bài. Nhãn Việt dài không bị cắt và điều khiển không che nhau.
2. So theo từng **hàng**, không chỉ so mã màu: nền giấy ấm, bề mặt thẻ, nét viền, chữ serif ở tiêu đề/câu học, nhấn đất nung, khoảng cách. Màn Hôm nay phải nhận ra các lối tắt, thứ tự nghe → nói → nghe lại, câu mẫu và hành động chính. Kho bài: nguồn bài, tìm/lọc, lối sang tài liệu; Ôn tập: lựa chọn ôn và trạng thái rỗng; Tiến độ: thống kê có nghĩa (không bịa chỉ số); Nâng cao: thẻ phương pháp; Trợ lý: giải thích, soạn, gửi và thoát.
3. Đối chiếu vùng thấy ngay **và sau khi cuộn**: nút cuối có thao tác được không, thanh tab/home indicator có che nội dung không? Đánh giá riêng máy nhỏ, máy có Dynamic Island, nền tối/chữ lớn, xoay ngang, bàn phím đang mở, các sheet. Cho phép chrome hệ thống, font và cách mở sheet của iOS khác trình duyệt khi vẫn nhận diện và thao tác được.
4. Mỗi trang ghi `web build · native SHA · thiết bị/runtime/theme/cỡ chữ · khác biệt cụ thể · chấp nhận/sửa/chưa có bằng chứng`. **Không** dùng một ngưỡng “% pixel giống” trên hai nền tảng có máy dựng chữ/chrome/dữ liệu khác nhau. Không đánh dấu đạt chỉ vì tìm được accessibility ID.

## Cổng chạy

Nhánh giao diện `ui/ios-web-mobile-parity` không tự chạy CI. Chỉ bản QA trên `qa/ios-web-mobile-parity` có workflow riêng, chỉ quyền đọc, không xuất IPA, không triển khai/merge. Bản trước là mốc cố định; riêng ca chụp ảnh có thể chạy ở cả hai bản. Khi sửa lỗi, chọn đúng cỡ máy và từng phương thức mới/lỗi trong `.github/speakly-visual-qa.json`; không tắt hoặc xóa test cũ. Lượt đầu chạy compact sáng, lớn sáng, compact tối + AX3. Đổi cấu hình QA thành duy nhất `{"mode":"full"}` khi candidate cuối đã sẵn sàng. Lúc đó: `bash ios/scripts/ci.sh prepare`, `compile`, `smoke`, `simulator`, rồi `python3 ios/scripts/check-functional-coverage.py --full`. Không có selector/skip ở lượt này. Cổng đầy đủ xác thực từng tên ca đúng **một lần**, không chỉ so tổng số; không dùng lượt focused thay full.

Các ca mới bấm tab/nút thật, kiểm khung và khả năng bấm, trở về đúng câu, hỏi trợ lý mà không gửi, mở bàn phím mềm và thoát, xoay màn hình và tìm hành động sau cuộn. Không thấy bàn phím mềm hoặc thiếu model/runtime đã chốt phải báo thiếu, không lấy kiểm trên macOS/Linux thay thế. Ảnh tổng hợp chỉ được sinh sau khi trạng thái kiểm thử đạt. Không đăng raw xcresult, log, camera roll, bản thu, key hoặc hồ sơ người dùng.

**Còn chờ iPhone thật:** VoiceOver thực (thứ tự đọc, focus, rotor), bàn phím tiếng Việt bên thứ ba, thao tác một tay và cảm ứng, độ phản chiếu/độ tương phản ngoài trời, mic/Bluetooth, hiệu năng/bộ nhớ và chất lượng phát, iOS 17 thật, nhận/đổi hướng khi đang ghi, cài và ký. Trên máy thật cũng cần thử zoom hiển thị và chuyển màu/cỡ chữ ngay giữa phiên. Chưa kiểm không có nghĩa là đạt.
