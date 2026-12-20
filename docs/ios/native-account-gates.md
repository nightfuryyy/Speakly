# P8 · Điều kiện đăng nhập và đồng bộ tiến độ iOS

**Bản hiện tại chỉ lưu tiến độ trên thiết bị.** Vào **Ôn tập** để xuất bản sao lưu. Đăng nhập trên web không tự kết nối app. Không có yêu cầu đồng bộ đang chờ, kể cả khi nâng cấp. Hai cờ `NativeAccountGate.canSignIn` và `canSync` đều tắt. Đây là mô tả giao thức và tiêu chí kiểm thử, **không phải hướng dẫn cấp quyền hoặc xác nhận đã đăng nhập**.

## Đã kiểm tra gì?

Mốc so sánh: Speakly Site **v60** (`afe790a66aa61b02d1a8b12a451ece6d38711f66`). Ngày 17/12/2026, hai lần đọc công khai tại [Site chính](https://speakly-redesign.vigilanthibiscus32.chatgpt.site/), không cookie, không nhận diện tài khoản, không tự theo chuyển hướng:

| GET | Kết quả quan sát | Kết luận giới hạn |
| --- | --- | --- |
| `/__speakly/progress` với `x-speakly: progress` | HTTP 200, JSON `{"status":"disabled"}` | Máy chủ tắt kho tiến độ trước khi xét người dùng. Không đồng nghĩa với chưa đăng nhập; không nói gì về kho bài hay MP3. |
| `/.well-known/apple-app-site-association` | HTTP 404 | Chưa có bằng chứng miền này nhận Universal Link. Có thể dùng miền khác có quyền quản trị, nhưng phải kiểm lại. |

[Worker tiến độ](../../worker/progress.js) và [kiểm tra cấu hình](../../worker/tidb.js) cho biết `disabled` xuất hiện nếu thiếu hoặc sai `TIDB_PROGRESS_DATABASE_URL`, hoặc trùng cơ sở dữ liệu **hay** người dùng với kho bài trên cùng máy chủ. Không thể phân biệt các trường hợp ấy từ hai GET. Người quản trị kiểm tra cấu hình **phía máy chủ**, tách riêng cơ sở dữ liệu và tài khoản, không dùng `root`, `test` hay DB hệ thống; chỉ cấp SELECT/INSERT/UPDATE cần thiết trên `learner_progress`. Không đưa chuỗi kết nối vào app.

## Vì sao không thể lấy nguyên đăng nhập của web?

> Mã worker của Site v60 cho kho riêng (`privateAuth.js`, `privateText.js`, `privateLibrary.js`) **chưa có trong repo này**; các tên tệp dưới đây chỉ để đối chiếu. Mã cổng AI thử nghiệm nằm ở nhánh `probe/render-gemini-singapore` (`render-probe/mobile.mjs`). App lấy địa chỉ cả hai dịch vụ từ `ServiceHosts` trong SpeaklyCore.

- [Giao diện web](../../src/ProgressSync.jsx) điều hướng trình duyệt đến `/signin-with-chatgpt?return_to=/%23tien-do`. [Bộ định tuyến v60](../../worker/index.js) dựa vào danh tính do môi trường Sites cung cấp. Đó không phải API đăng nhập native. App không tự điền header nhận diện, giả lập nguồn web, sao chép cookie hay dùng `scope` làm chứng thực.
- Kho bài công khai, tiến độ người học, phiên chủ kho (`worker/privateAuth.js` của Site v60) và quyền AI máy chủ là bốn luồng khác nhau. `owner-auth` có GET `status/settings` và POST `login/enroll/reset/logout` dành cho web; văn bản (`worker/privateText.js`) và âm thanh (`worker/privateLibrary.js`) kiểm quyền riêng. Các POST `config/provider/captions` ràng buộc nguồn web và có thể chỉ mở cho chủ site; số khóa bằng 0 không chứng minh người dùng đã đăng nhập hay thiếu khóa. Không gọi các luồng này để dò quyền.
- Có khóa AI riêng không cấp quyền tài khoản, đồng bộ hoặc truy cập kho riêng. Không gộp khóa vào tệp sao lưu hay tiến độ.

## Điều kiện phải đạt trước khi thử tài khoản thật

1. **Quyền dịch vụ.** Theo [OpenAI: cấp client ID](https://developers.openai.com/siwc/request-client-id), Sign in with ChatGPT còn giới hạn đối tác. Chủ tổ chức OpenAI Platform hoặc người có `OAuth apps → Manage` xác nhận có client dùng được, miền và URL chuyển hướng HTTPS chính xác. Nếu chưa được cấp, giữ tắt. Tách staging và production. Tài khoản thử trong giai đoạn xét duyệt phải thuộc tổ chức Platform đăng ký client; cùng workspace ChatGPT chưa đủ. Được duyệt không đồng nghĩa đã phát hành.
2. **Miền và chữ ký.** Theo [OpenAI: ứng dụng native](https://developers.openai.com/siwc/native-mobile) và [Apple: Associated Domains](https://developer.apple.com/documentation/xcode/supporting-associated-domains), kiểm tra định danh ứng dụng thực sau ký, quyền `applinks:` và `webcredentials:` của miền nhận kết quả, tệp AASA qua HTTPS đúng đường dẫn `applinks` và danh sách `webcredentials.apps`. Đối chiếu với [khả năng của tài khoản ký](https://developer.apple.com/help/account/reference/supported-capabilities-ios/). Sau khi SideStore ký lại hoặc chuyển TestFlight phải kiểm tra lại entitlement trong bản đã cài và thử trên thiết bị; không suy ra từ bundle ID trong mã nguồn.
3. **Kết nối được máy chủ xác thực.** Nếu dùng phương án backend, trình duyệt hệ thống qua `ASWebAuthenticationSession` mở phiên mới; backend xác thực `state`, `nonce`, PKCE S256, ID token và URI đã đăng ký theo [quy trình web](https://developers.openai.com/siwc/website). URL trả về app **khác** callback web; chỉ mang mã ngắn hạn dùng một lần, gắn với phiên app khởi tạo và tiêu thụ nguyên tử qua HTTPS. Khớp đúng host và path cuối cùng. Không nhúng bí mật, token hay phiên trình duyệt trong link. Không dùng WebView đăng nhập hay scheme tự tạo để thay HTTPS.
4. **Ánh xạ đúng người.** Backend chứng minh liên kết giữa `issuer` đã xác minh, client ID, `sub` và tài khoản Speakly trên web; không đồng nhất với ID Sites bằng suy đoán hay chỉ dựa vào email. Cần đường xác thực được backend chấp nhận cho iOS, tách quyền thường và chủ kho. Không chỉ bật cờ iOS rồi gọi thẳng route web.
5. **Phiên bản.** Cách nhận HTTPS trên yêu cầu **iOS 17.4+**. iOS 17.0–17.3, thiếu entitlement hoặc chưa kiểm chứng một điều kiện trên: vẫn học cục bộ, dùng tệp sao lưu và khóa riêng ở những tính năng hỗ trợ. Ẩn thao tác đăng nhập/đồng bộ, giải thích lý do. Không nâng mức tối thiểu của app. Trên 17.4+ vẫn tắt cho đến khi hoàn thành kiểm thử.

## Hợp đồng tiến độ web v60

Đối chiếu [định dạng](../../src/progress.js), [quy tắc dữ liệu](../../src/backup.js), [giao thức](../../worker/progress.js). Đây là quy tắc của **web**, không phải cách xác thực cho app.

- Đường dẫn `/__speakly/progress` không query; GET hoặc PUT với `x-speakly: progress`. PUT cần `Origin` cùng nguồn; GET kiểm tra nếu có. `Sec-Fetch-Site` nếu có phải là `same-origin`. Phản hồi riêng tư, không cache.
- GET 200 trả `{"status":"disabled"}`, `{"status":"sign-in"}`, hoặc đúng ba trường `scope`, `revision`, `data`. Nếu chưa có bản lưu, cả hai trường cuối là `null` rõ ràng. `scope` gồm 64 chữ số hex thường, chỉ giúp phát hiện đổi tài khoản. `revision` có giá trị phải là UUID v4 chữ thường.
- `data` không rỗng, **≤ 98.304 byte** JSON UTF-8 dạng gọn; chỉ chấp nhận tập con của `speakly-stats`, `speakly-stars`, `speakly-review`, `speakly-rate`, `speakly-dictation`, `speakly-drills` và `speakly-five-minute`. ID bài ở drills và mọi vị trí trong năm phút phải khớp `^[a-z0-9][a-z0-9_-]{0,119}(?:#[0-9]{1,4})?$`. Không gửi hồ sơ, thẻ, danh sách lỗi nghe chép, bộ lọc, nội dung tự nhập, bản ghi âm hay tệp cá nhân.
- PUT `application/json` có đúng ba trường trên, toàn bộ thân yêu cầu tối đa 98.560 byte. Chỉ tạo lần đầu với `revision:null`; cập nhật phải khớp người dùng và phiên bản hiện tại. Thành công chỉ trả `scope` và `revision` mới; không dùng bộ đọc GET cho phản hồi PUT.
- `401 sign_in_required` hoặc `409 account_changed`: dừng và tách phiên. `409 revision_changed`: đọc lại, cho chọn, không tự ghi đè. `429 busy`: chờ, không tạo vòng lặp. `400 invalid_snapshot`, `403 same_origin_only`, `503 not_configured`, `502/504 unavailable`: giữ bản cục bộ, không báo đã lưu. Worker giới hạn theo từng isolate (60 lượt/người, 300 tổng/phút), thời hạn DB 5 giây. Web hẹn lưu sau 1 giây và chờ mạng tối đa 9 giây.
- **Không tự đồng bộ khi vừa đăng nhập.** Hỏi riêng trước khi bật lưu; hiển thị phạm vi bảy nhóm, xem trước sự khác nhau và xác nhận riêng cho khôi phục hoặc thay thế dữ liệu. Đọc lại đúng tài khoản và phiên bản trước khi khôi phục. Mất mạng giữa lúc gửi và nhận xác nhận phải đọc lại trước khi cân nhắc ghi lần nữa. Khi tắt, đổi tài khoản hoặc thu hồi quyền, hủy yêu cầu còn chờ và bỏ qua phản hồi muộn.

## Nghiệm thu trước khi mở cờ

- [Bộ đọc ngoại tuyến](../../ios/Packages/SpeaklyKit/Sources/SpeaklyCore/NativeProgressContract.swift) và [bảy kiểm thử](../../ios/Packages/SpeaklyKit/Tests/SpeaklyCoreTests/NativeProgressContractTests.swift) dùng JSON giả lập. Kiểm tra trạng thái, ranh giới 98.303/98.304/98.305 byte, nhóm và ID bị loại, xung đột, thông báo hai ngôn ngữ. Không có bộ gửi, truy cập kho thiết bị hoặc phiên đăng nhập.
- **Còn phải thử trên staging được phép:** hai tài khoản, hai thiết bị, chủ kho so với người thường; chấp nhận, hủy, hết hạn, quyền bị thu hồi, đổi tài khoản giữa GET và PUT, hai bên cùng ghi, khôi phục bị thay đổi, mất mạng sau ghi, không phát sinh bản gửi khi chưa đồng ý, không hiện dữ liệu người trước. Không dùng dữ liệu học thật để thử.
- **Còn phải thử trên iPhone:** iOS 17.0–17.3 giữ chế độ cục bộ, 17.4+ nhận đúng link khi app đóng và đang mở, thiếu quyền ký, ký lại, cài nâng cấp, tự động khóa máy và trở về sau hủy. Kiểm tra không có mã/token trong log. Chỉ tính đạt sau khi đối chiếu tiến độ trên web và iOS của cùng người dùng, không chỉ vì đã đăng nhập được.
