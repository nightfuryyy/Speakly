# Cài thử Speakly trên iPhone (iOS 17+)

Đây là thử nghiệm nội bộ, chưa phải bản App Store. Chưa có bằng chứng máy thật cho đến khi người thử hoàn tất checklist dưới đây.

1. Dùng giao diện [SideStore](https://docs.sidestore.io/docs/installation/prerequisites) chính thức và làm theo [hướng dẫn cài](https://docs.sidestore.io/docs/installation/install) đúng phiên bản iOS. Cần một máy tính cho lần đầu, ghép đôi, Developer Mode và LocalDevVPN. Không gửi cho ai tệp ghép đôi hay thông tin Apple Account.
2. Chỉ nhận bản A và B từ kênh giới hạn người nhận do chủ dự án xác nhận. Kiểm SHA-256 do người phát cung cấp. File IPA chưa ký không thể chạm để cài thẳng. Trong SideStore, mở My Apps, bấm **+**, chọn A từ Files, để SideStore ký lại bằng tài khoản của chính bạn.
3. Mở Speakly, chọn một số dễ nhớ khác 0; ghi số, phiên bản, build, bundle ID thực. Cài **đè** B cùng tài khoản, không xóa A. Kiểm lại các giá trị trong **Thông tin bản cài**. Nếu bundle ID thay đổi hoặc app mới cài song song, dừng thử, không xóa bản cũ.
4. Khi có Wi-Fi và LocalDevVPN, chọn bộ đếm ngày trong My Apps để gia hạn thủ công. Với tài khoản miễn phí, đặt nhắc trước hạn 7 ngày; không dựa vào tự động. Thử khi thiếu Wi-Fi hoặc VPN, khôi phục kết nối rồi gia hạn lại. Khi hết hạn, thử ký lại cùng bản trước khi nghĩ đến gỡ app. Gỡ app có thể xóa toàn bộ dữ liệu.

### Bản thử 0.3.0 (112)

- Kiểm tra cả lúc đang tải, khi kho bài không mở được, màn chọn ngày ôn và kết quả cuối buổi. Nền trang và thẻ nội dung phải theo cùng giao diện khi chuyển giữa sáng và tối.
- Hoàn tất lượt học tài liệu ở cỡ chữ lớn nhất và xoay ngang. Nếu thẻ không vừa chiều cao màn hình, cuộn được toàn bộ nội dung và vẫn bấm Đóng được.
- Kết thúc phỏng vấn có cả câu trả lời và câu bỏ qua. Kiểm tra số liệu, xem ghi chú, quay lại và thử luyện lại.

### Bản thử 0.3.0 (111)

- Trong Studio, mở danh sách mục từ thanh điều hướng khi đã cuộn xuống câu ví dụ. Kiểm tra hủy và chọn mục khác.
- Trong Tài liệu, chọn Nhập JSON trên thanh điều hướng. Khi đang đọc tệp, nút đổi thành Hủy nhập và tiến độ nằm cuối màn hình. Thử hủy, kiểm tra bộ cũ còn nguyên, rồi nhập lại.

- Cài đè bằng cùng tài khoản ký. Giữ tiến độ, câu đã lưu, quyền thử nghiệm và ngôn ngữ từ 109.
- Từ Kho bài mở Đọc, Theo phim, Bài hát, Nghe chép, Tài liệu. Kiểm tra nền giấy, màu chữ, đường viền và các nút khi vào sâu rồi quay lại.
- Mở Hội thoại, phỏng vấn nhanh và tùy chỉnh. Thử mở gợi ý, nhập câu trả lời, ghi âm, dừng, chuyển câu và xem tổng kết. Kiểm tra nút dừng khi bàn phím mở.
- Lặp lại với chế độ tối, tăng tương phản, chữ lớn, tiếng Anh và màn hình hẹp. Kiểm tra VoiceOver, vuốt danh sách dài, đổi bộ lọc và xoay máy.
- Đo thời gian mở Kho bài, độ trễ tìm kiếm và hiện tượng giật khi cuộn trên cùng máy, cùng dữ liệu với 109. Chưa có kết quả đo trên thiết bị.

### Bản thử 0.3.0 (109)

- **Ôn tập** → lưu câu đầu tiên, kiểm lại số trên Hôm nay. Thử đổi bộ thẻ và mở ôn từ Hôm nay.
- **Kho bài → Theo phim** → chọn một cụm rồi thu, kiểm lượt trong Tiến độ. Khi nghe chép YouTube, chỉnh độ lệch và kiểm nội dung đang gõ.
- **Kho bài → Tài liệu → Kho riêng Speakly** → đăng nhập bằng tài khoản chủ kho. Thử bài chữ, bài nghe, khóa màn hình và đăng xuất. Không chia sẻ tài khoản với tester khác.
- **Hội thoại → Hội thoại Live** → dùng khóa Gemini cá nhân. Chỉ xác nhận khi đồng ý truyền mic trực tiếp và sử dụng hạn mức. Có thể hủy bất cứ lúc nào. Bấm gửi riêng nếu muốn nhận câu trả lời. Kiểm tra không cộng trùng khi thu lại.
- **Đọc → câu có âm mẫu** → thu dưới 30 giây, bật chế độ máy bay rồi chấm từng âm. So sánh mẫu rõ với im lặng. Điểm mô hình chỉ là ước lượng.

IPA arm64 chưa ký. Kiểm SHA-256 do người phát cung cấp rồi ký lại bằng SideStore. Ghi rõ đời máy, bản iOS, build và kết quả từng bước. Không gửi bản ghi, thông tin đăng nhập hoặc nội dung kho riêng.

### Bản thử 0.3.0 (108) từ nhánh đối chiếu

Nhánh `ios/speakly-learning-parity` đóng gói build 108 chỉ sau khi Simulator chạy đúng hai luồng đã báo lỗi: ôn lại câu sai của video đã lưu và sửa/xóa flashcard thủ công qua lần mở lại app. Hai thao tác sửa và xóa có ca kiểm riêng. Đây không thay thế kiểm thử toàn bộ hay thử trên iPhone thật.

Bản cho chủ dự án là IPA iPhone arm64 **chưa ký**, không phải TestFlight. Quy trình nén IPA cùng tệp SHA-256 rồi mã hóa cho đúng người nhận đã dùng ở build 107. GitHub chỉ giữ gói `speakly-encrypted-ipa` (bên trong có `speakly.cms`) trong một ngày. Dùng quy trình nhận bản thử của chủ dự án, kiểm SHA-256 của IPA trước khi ký lại bằng SideStore; gói ZIP/CMS không cài trực tiếp. Không gửi khóa, thông tin Apple Account hoặc tệp ghép đôi cho ai.

### Đóng gói bản thử từ nhánh `ios/*`

1. Push commit có `[tester-ipa]` trong tiêu đề lên một nhánh `ios/...`.
2. Workflow **Speakly iOS** đóng gói bằng **Xcode 26** sau khi `core` (Ubuntu) và bộ Simulator (Xcode 26) đạt trên **đúng commit đó**. Job Xcode 27 chỉ để cảnh báo sớm, không chặn đóng gói. Nếu có `ios/ci-focused.json` (ghi kết quả lần chạy đủ trước đó), job Simulator chỉ chạy lại các ca lỗi và ca mới; xóa tệp này sau khi xong.
3. Build number = `112 + số lượt chạy workflow`, luôn tăng. Phiên bản lấy từ `MARKETING_VERSION` trong `ios/project.yml`.
4. Gói mã hóa chứa IPA, `*.dSYM.zip` (để giải mã crash report `.ips`) và tệp SHA-256. dSYM chỉ nằm trong gói mã hóa, không công khai.
5. **Đổi người nhận / chứng chỉ hết hạn:** thay `ios/Support/tester-recipient.crt` và ghi SHA-256 fingerprint mới vào `ios/Support/tester-recipient.sha256` (`openssl x509 -in tester-recipient.crt -noout -fingerprint -sha256`). Không cần sửa workflow. `ios/scripts/check-recipient.sh` báo lỗi khi chứng chỉ hết hạn và cảnh báo trước 3 ngày.

## Kênh đóng gói

Trên repo công khai, CI chỉ tạo và kiểm chứng IPA tạm trên runner. Không đưa IPA, dSYM, tệp ghép đôi hoặc log nhạy cảm lên Release, Pages hoặc artifact công khai. Bản thử có thể lấy từ GitHub Actions **trong repo private** do chủ dự án kiểm soát, có cùng mã đã rà, push vào `ios-main`; tệp hết hạn sau 3 ngày. Kiểm hạn mức của repo riêng trước khi build. Không cần đăng nhập ChatGPT trong app.

## Phiếu nghiệm thu (chưa thực hiện)

- [ ] Model máy, bản iOS 17.x, ngày thử, SHA, build A và B, bundle ID sau ký.
- [ ] Số kiểm tra còn nguyên sau cập nhật A → B; trong bản B, xem Cài đặt → Chẩn đoán → Kiểm tra cập nhật. App mở sau gia hạn thủ công.
- [ ] Đã thử thiếu Wi-Fi/VPN, khôi phục thành công; không mất dữ liệu.
- [ ] Nếu cập nhật lỗi: giữ app đang cài; dùng bản cuối đã xác nhận và cùng danh tính ký. Không xóa dữ liệu để “sửa” lỗi.

## Bản B · Tự luyện ngoại tuyến

Bản **A** (0.1.0) chỉ hiện số kiểm tra, thông tin bản cài và ngôn ngữ. Bản **B** (0.2.0) mở thẳng “Tại quán cà phê”; vào **Cài đặt → Chẩn đoán → Kiểm tra cập nhật** để xem lại số kiểm tra. Đóng gói A và B trong cùng lần chạy để so sánh cùng nguồn và cùng bundle ID. Bản A không sử dụng microphone.

- [ ] Cài B rồi bật chế độ máy bay trước lần mở đầu. Có đủ 8 câu, nghĩa, IPA và lời nhắc. Nghe mẫu bằng giọng máy khớp câu. Khi có mạng và khóa Groq hoặc Gemini, nghe mẫu đổi sang giọng AI. Đổi ngôn ngữ, kiểm VoiceOver, Dark Mode và chữ lớn.
- [ ] Bấm **Nghe mẫu → Ghi âm → Dừng ghi → Nghe bản của tôi**. Không có yêu cầu cấp mic trước lúc bấm ghi. Thử từ chối, tiếp tục nghe và chuyển câu; sau đó cấp lại quyền trong Cài đặt iOS.
- [ ] Thử ở chế độ im lặng, mic Bluetooth, rút tai nghe, cuộc gọi, màn hình khóa, 45 giây, khoảng im lặng và ghi lại nhiều lần. Không tự khởi động lại mic. Nếu lượt ghi mới bị ngắt hoặc không đủ tiếng nói, vẫn nghe được bản tốt trước đó trong câu này.
- [ ] Đến câu 3, nghe mẫu, đóng rồi mở lại. Thử cài đè bản B cùng danh tính ký với build cao hơn, kiểm tra lại vị trí. Không lưu giọng nói dài hạn: nếu đang chờ nghe lại thì khi mở lạnh sẽ trở về bước ghi cùng câu.
- [ ] Đi đến câu 8, kết thúc và luyện lại từ đầu. Nếu thao tác bị lỗi, chỉ gửi mã lỗi, SHA, build và thao tác tái hiện; không gửi âm thanh hay dữ liệu Apple Account.

- [ ] Khi chưa có bản thu, thử **Đối chiếu từng từ** bằng cách gõ. Sau khi ghi, thử **Chép và đối chiếu trên máy** ở chế độ máy bay; đối chiếu bản chép trước/sau khi sửa, thử lượt ghi mới và câu trả lời mở không có %. Lần lượt kiểm tra từ chối, cấp quyền, máy thiếu hỗ trợ và đổi câu giữa lúc đang chép. Không gửi âm thanh qua mạng; nếu không chép được, bản ghi vẫn nghe được.
- [ ] Dùng bài và thẻ giả để [chuyển dữ liệu](review-transfer-qa.md), thử [nhắc ôn cục bộ](review-reminders.md), kiểm tra tắt AI rồi cập nhật bằng cùng danh tính ký. Nếu đã chọn Keychain, thử trạng thái không mở được khóa sau đổi chữ ký mà không xuất bí mật.

Đừng dựa vào bản thử như bản lưu duy nhất. Bản sao lưu chỉ gồm những nhóm được liệt kê, không phải toàn bộ dữ liệu app. Xem [phạm vi và nguồn](parity.md).

## 0.3.0 (107) · bản thử riêng

- Nền ứng dụng d719206, tích hợp 3b872bd, cùng bundle ID com.nightfuryyy.speakly. Gói B chưa ký. Dùng lại cùng tài khoản, cấu hình ký và ID ứng dụng khi cập nhật. Sao lưu trước, không xóa ứng dụng cũ để thử cài đè.
- Hôm nay → ghi → dừng → Chép và đối chiếu trên máy. Cấp quyền Speech nếu muốn. Cài đặt → Phát âm và chép lời có tốc độ và tùy chọn tự chép các câu đọc theo. Mặc định tắt. Câu tự do không chấm theo câu hỏi. Tỉ lệ khớp phản ánh bản chép, không phải điểm âm vị.
- AI văn bản tùy chọn. Nhập mã mời riêng hoặc mở tệp mời. Bản chép Speech và câu mẫu không được điền vào ô AI. Chỉ câu nhập riêng mới được gửi khi bạn xem trước và xác nhận. Không có khóa nhà cung cấp trong IPA. AI nghe bản thu và giọng đọc trực tuyến cần cấu hình cá nhân. Quyền máy chủ hiện tại có thời hạn.
- Chưa xác nhận bằng iPhone thật. Cần kiểm cài đè giữ dữ liệu, mở lại khi mất mạng, quyền Speech và mic, tai nghe, gián đoạn khi thu, nghe đối chiếu, ghi dài, chuyển câu khi đang xử lý, thẻ tạo từ lỗi, nâng cỡ chữ, VoiceOver và kích hoạt qua máy chủ thật.

### Kiểm tra media sau cài trên iPhone thật (chưa xác nhận bằng Simulator)

- Nhập hai tệp âm thanh có cùng một câu phụ đề, lưu chúng riêng, đổi độ lệch một câu và mở lại qua tìm kiếm sau khi thoát app. Xóa một nguồn trong Speakly phải giữ nguồn kia và hai tệp gốc. Thu hồi quyền Files: chỉ chọn lại đúng tệp mới khôi phục được câu.
- Ở câu phim hoặc tệp cá nhân, ghi và nghe lại trên loa và tai nghe, từ chối quyền mic, chuyển nền khi đang ghi. Đóng màn hình không được lưu bản ghi. Tạo thẻ từ câu, mở thẻ qua Ôn tập và quay về đúng nguồn, câu, độ lệch; nếu nguồn bị xóa phải báo thay vì mở câu khác.
- Dán SRT/VTT có quyền dùng; đối chiếu mốc đầu/cuối và lặp khi video đang phát. Không tải iframe cho đến khi người học bấm tải. Thử khi mất mạng, bị chặn nhúng hoặc sai mốc; phụ đề/nghe chép vẫn dùng cục bộ. Không gửi phụ đề, bản thu hoặc tệp cá nhân trong báo cáo.
- Mở bài hát đã chọn gần nhất; khi không mạng hoặc không có âm gốc, phân biệt giọng đọc và nhạc đệm. Luyện nghe chép với bàn phím và chữ lớn, kiểm lại lặp/dừng và lượt ôn lỗi sau khi sửa đúng.

### Phạm vi nhánh đồng bộ 23 luồng (chưa ký nghiệm thu iPhone)

Không dùng kết quả Swift/Linux hay Simulator thay chữ ký thiết bị. Từ một phiên mới, người kiểm thử cần kiểm 375×667/402×874/440×956 tương ứng trên thiết bị khả dụng, Việt/Anh, sáng/tối và chữ lớn. Dùng dữ liệu tổng hợp. Kiểm tiếp tục đúng câu khi từ chối mic, nhập/hủy tệp Files, Bluetooth vào/ra giữa lượt, nghe đủ điểm cuối của 90s và 4–3–2, thiếu quyền Speech, hai câu phụ đề trùng nội dung ở hai nguồn, sửa lỗi nghe chép 1→0, và nhắc lịch khi khóa màn hình. Ghi phiên bản iOS, build, kích thước và đạt/trượt, không ghi bản thu, bản chép hay dữ liệu riêng trong biên bản. [Chi tiết theo luồng](learning-parity-23.md).

### Kiểm tra Micro Voca trên iPhone — chưa xác nhận

- [ ] Bật chế độ máy bay trước lần mở đầu. Nghe ship/sheep, một câu luyện phát âm và một thẻ chủ đề.
- [ ] Đổi tốc độ, nhấn nghe liên tiếp, dừng và chuyển sang ghi âm. Xác nhận không phát chồng.
- [ ] Đo độ trễ lần đầu, lần phát lại và bộ nhớ trên thiết bị. Kiểm tra giọng dự phòng với câu ngoài catalog.
