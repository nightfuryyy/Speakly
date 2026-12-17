# Speakly iOS · Ma trận nghiệm thu so với web v60

[Bản đồ mã và ca tự động theo 78 ID](test-coverage.md) · Kiểm chính xác tên ca ở lượt đầy đủ; không thay biên bản iPhone hay dịch vụ thật.

Đây là **đặc tả kiểm thử**, không phải báo cáo đã chạy trên iOS. Đọc cùng [phạm vi từng bản](parity.md). Bản chỉ có một chủ đề là `subset`. Chỉ được nói “đủ tính năng web” khi mọi dòng **W** và **C** đạt, không có dữ liệu hay đường đi bị bỏ qua. Nếu khả năng của máy chủ hoặc giấy phép còn thiếu, ghi rõ phần **chưa có**. Không cộng điểm tính năng thêm để bù cho tính năng thiếu.

- **W:** hành vi web cần mang sang iOS. **C:** hành vi web phụ thuộc cấu hình, tài khoản hoặc phần cứng; cần thử cả khi có và khi thiếu điều kiện. **N:** phần riêng của iOS. **G:** điều kiện phát hành.
- **U:** kiểm thử tự động logic và hợp đồng với bộ dữ liệu cố định; **S:** mở và thao tác app trên iOS Simulator; **D:** iPhone thật; **E:** tích hợp với dịch vụ thật được cấp phép, dùng dữ liệu thử. Các chữ trong cột cuối là **yêu cầu**, không phải kết quả. Mô phỏng không thay D hoặc E.
- Với mỗi ID, ghi vào biên bản: `ID · SHA native + hash manifest · bản iOS/máy/cách ký · ngôn ngữ · thiết lập/quyền · thao tác · kết quả thực tế/đối chiếu · U/S/D/E · chứng cứ đã lọc · người kiểm · ngày · lỗi còn mở`. Mặc định **CHƯA CHẠY**. Nếu bị chặn, ghi nguyên nhân và bước cần mở khóa. Một ID chỉ **ĐẠT** sau khi mọi biến thể liên quan qua hết.
- Mốc: [Site v60](https://speakly-redesign.vigilanthibiscus32.chatgpt.site/) `afe790a66aa61b02d1a8b12a451ece6d38711f66`, đã đối chiếu **mã nguồn và tài nguyên**, không suy ra số bài đang phục vụ từ xa. [GitHub gốc](https://github.com/nightfuryyy/Speakly/tree/7e14a487702e16faa30a490b0cdbb3ea3c8505f1) chỉ là nền nhánh, có 24 thay vì 26 cặp IPA. Đường dẫn dưới đây chỉ **mã Site tại SHA đã chốt**, không giả định có trên GitHub.

## 1. Mốc dữ liệu để phát hiện thiếu nội dung

| Nhóm | Dữ liệu đóng gói ở v60 | Nguồn đối chiếu trong `src/` |
|---|---|---|
| Nói, ôn | 22 chủ đề, 176 câu mẫu, 104 câu hỏi; 14 tình huống riêng cho Buổi 5 phút; 28 thẻ mẫu | `lessons.js`, `situations.js`, `studyLessons.js` |
| Hội thoại, phỏng vấn | 3 kịch bản nhập vai; 4 nhóm phỏng vấn × 6 câu hỏi | `Roleplay.jsx`, `studyLessons.js`, `interviewBank.js` |
| Đọc, thư viện | 16 bài đọc, 24 bài nói, 24 nguồn xem ngoài | `passages.js`, `studyLessons.js`, `watchSources.js` |
| Phát âm | 26 cặp âm × 3 cặp từ, **khác** 37 mục dạy âm; 130 từ dễ nhầm × 3 mẫu ghi âm | `ipaPractice.js`, `ipaTeacherData.js`, `wordTrapData.js`, `wordTrapAudio.json` |
| Nhịp và âm | 42 trọng âm + 42 âm cuối + 42 nối âm, **ngoài ra** 16 bài nhịp câu | `soundDrills.json`, `sentenceRhythm.js` |
| Từ vựng công việc | 7 nhóm × 6 mục, không phải kho MP3 riêng | `workVocabularyData.json` |
| Media | 8 phim (2 + 6), 78 câu; 24 đoạn nghe chép, 6 bài hát | `films.json`, `modernFilms.json`, `dialogues.json`, `songs.json` |
| Nâng cao, sáng tạo | 6 bài luyện nâng cao; 10 loại bài do Studio tạo. Không đếm bài người dùng tự tạo vào kho có sẵn | `AdvancedPractice.jsx`, `advanced-*-data.js`, `studio.js` |

`public/audio/` có **728 MP3**: word-traps 390, words 119, topics 72, modern 64, films 14, interview 24, dictation 24, reading 19, songs 2. Đây là **kiểm kê**, không phải số file bắt buộc chép vào app, giấy phép phân phối hay số MP3 đọc được từ kho riêng. Mỗi ID phải nối đúng nội dung, audio, lời và thời gian. Loại tài nguyên chưa có quyền, nêu chênh lệch; không đổi giọng máy thành “bản thu gốc”.

## 2. Cài đặt, nền tảng và dữ liệu

| ID | Ca thao tác → điều kiện đạt | Thử |
|---|---|---|
| G01 | Build CI với công cụ được ghim, kiểm Swift 6, sinh dự án, chạy test, build Release cho thiết bị. Thiếu runtime iOS đã chọn thì ghi thiếu, không thay bằng kết quả macOS. Kiểm bundle, quyền, tài nguyên, hash, kích thước. PR không nhận khóa ký hoặc dữ liệu người học. | U S |
| G02 | [SideStore](https://docs.sidestore.io/docs/installation/prerequisites): máy tính cho lần đầu, ghép đôi, Developer Mode theo [hướng dẫn cài](https://docs.sidestore.io/docs/installation/install), Wi-Fi + LocalDevVPN. Nhập IPA chưa ký để ký lại, cài A → lưu dấu + tiến độ → cài đè B → gia hạn thủ công → mở lại. Thử thiếu VPN, mất mạng và gần hết hạn; ghi bundle ID và quyền thực. Không xóa app trước khi có backup. | D |
| G03 | Nếu chuyển TestFlight: cần chủ dự án đồng ý Apple Developer trả phí và [ký phân phối hợp lệ](https://developer.apple.com/help/account/provisioning-profiles/create-an-app-store-provisioning-profile/); API key upload không thay thế chữ ký. Xuất, đọc lại backup, cài mới, khôi phục, kiểm mic, Keychain, đăng nhập và YouTube. Không hứa giữ sandbox sau đổi chữ ký. | D E |
| N01 | Mở lần đầu ở chế độ máy bay, không có tài khoản/khóa, phát câu, ghi, nghe lại, sang câu sau. Đóng cưỡng bức, mở lại đúng bài/câu/bước. Không lưu giọng dài hạn chỉ để nhớ vị trí. | S D |
| W01 | Đi qua 5 nhóm và đủ 14 điểm vào ở `main.jsx:127–176`: Hôm nay (Luyện nói, Hội thoại, Phỏng vấn), Kho bài (Thư viện, Luyện đọc, Theo phim, Bài hát, Nghe chép), Ôn tập (Ôn tập, Flashcard), Tiến độ, Nâng cao; cả Buổi 5 phút và Tiếng Anh công việc. Đến được Tài liệu, Kho bài nói và từng bài hát qua đường dẫn nội bộ tương ứng. Quay lại đúng mục; ID lạ có lối về an toàn. | U S |
| W02 | Mở lần đầu tiếng Việt, đổi EN và quay lại khi đang luyện; giữ câu, bản nháp, tốc độ. So `uiLanguage.js`, `ui-en.json`, `lessons-en.json`: số ít/nhiều, biến đếm, tiếng Anh mục tiêu, lời xin quyền và lỗi. Có giải thích CEFR/IELTS gần đúng, không quy đổi tuyệt đối. | U S D |
| W03 | Bài đang làm ưu tiên hơn phản hồi mạng đến muộn. Bấm nhanh hai chủ đề, đổi tab, mở sheet và trở lại; thao tác cuối còn hiệu lực, không tự bật mic, không lưu kết quả sang bài khác. Chỉ một tác vụ âm thanh chủ động. | U S D |
| W04 | So từng ID, thứ tự, câu, IPA, nghĩa, cấp độ, nguồn, giấy phép và hash từng tài nguyên với mẫu chuẩn độc lập. Dữ liệu thiếu/trùng, sửa câu mà giữ nhầm audio cũ, hoán đổi ID, tài nguyên ngoài danh sách cho phép → dừng bản xuất, giữ gói tốt gần nhất. | U |
| C01 | `contentContract.js`: đủ `topic film dialogue song lesson situation passage interview watch ipa word vocabulary stress endings linking`. GET `/__speakly/content` trang đầu bỏ `after`, theo `next` hợp lệ, xử lý `skipped`. Thử trùng cursor, sai kind, rỗng, dữ liệu hỏng, hết thời gian và mất mạng giữa hai trang. Không xóa cache tốt, không lặp vô hạn. | U S E |
| W05 | `builtinIds.js`, `lessonPosition.js`: bài cũ giữ ID; ID máy chủ không có offline vẫn giữ nguyên, không gán bừa sang chỉ mục nội bộ. Cập nhật app khi đang dở và khi ID biến mất → báo thiếu, khôi phục đúng vị trí khi nguồn quay lại. | U S D |
| W06 | `speakly-backup-1`: xuất/nhập hai chiều web → iOS → web và ngược lại. So đủ trường theo nhóm, phân biệt thiếu/null. 7 nhóm ở C05 + `dictation-mistakes`, `library-filters`, `flashcards` và `interview-profile` (chỉ khi chọn). Không nhầm backup với toàn bộ máy. Xem trước nhóm thay thế/bỏ qua. | U S D |
| W07 | Nhập file hỏng, sai phiên bản, nhóm lạ, dung lượng lớn, hết chỗ; đóng app ngay trước/sau khi đổi chỉ mục. Chỉ có trọn bản cũ hoặc trọn bản mới, không trộn. Chặn ghi đồng thời; hủy không đổi dữ liệu. Files/iCloud chỉ theo lựa chọn của người dùng. | U S D |
| C02 | Xác minh có client, callback HTTPS, AASA và Associated Domains thực sau ký. Test bằng trình duyệt hệ thống trên iOS 17.4+; thiếu quyền hoặc 17.0–17.3 vẫn học offline và dùng khóa riêng. Hủy, hết hạn, sai phiên → không tạo phiên. Chưa chứng minh đăng nhập thì chưa kết luận dùng chung tài khoản. | U D E |
| C03 | Kiểm `state`, `nonce`, PKCE S256, xác minh danh tính ở đúng bên. Callback chỉ mang mã một lần ngắn hạn ràng buộc với phiên, đổi mã nguyên tử. Không token trong URL, không mượn cookie WebView, không giả Origin. Đăng xuất khóa phiên, hủy tác vụ và tách tài khoản. | U D E |
| C04 | Quyền progress, AI máy chủ, phụ đề, kho riêng độc lập. `config` có thể trả 0 khóa, `provider`/`captions` có thể từ chối. Web không đổi để chiều iOS; thay đổi Worker cần PR riêng, kiểm hồi quy và cách tắt native độc lập. | U S E |
| C05 | `progress.js`: chỉ `speakly-` + `stats stars review rate dictation drills five-minute`. GET 200 có thể disabled/sign-in; PUT `scope,revision,data`, revision null chỉ khi tạo, dữ liệu không rỗng ≤96 KiB UTF-8. Thử sát ngưỡng với tiếng Việt; không đồng bộ hồ sơ, thẻ, file, quyền hay bí mật. | U S E |
| C06 | Hai máy sửa cùng lúc, mất mạng, đổi tài khoản khi lưu: 409 `revision_changed` đọc lại và cho chọn; `account_changed` dừng và tách phiên. Không ghi đè tự động, không cộng trùng, không đưa dữ liệu tài khoản A cho B. | U S E |

## 3. Học, ôn, tiến độ và nhắc ôn

| ID | Ca thao tác → điều kiện đạt | Thử |
|---|---|---|
| W08 | `SpeakingHome.jsx`: lần đầu thấy Nghe mẫu → Nói theo → Nghe lại; chỉ thu gọn sau lượt đầu thành công, có cách mở lại. Trang về sau phân biệt buổi 5 phút dở, mục đến hạn, ngày mai và vị trí cũ. Truy cập ngay “Tạo bài luyện với AI”, “Trợ lý ảo” có nhãn, lưu câu, IPA, từ dễ nhầm, nhịp và âm. | S D |
| W09 | Chọn chủ đề theo mục tiêu đời sống/du lịch/công việc và A1–B2; bộ lọc giao nhau, không kết quả, xóa lọc. Luyện câu đầu/cuối, nghe riêng từ, nghe mẫu, hiện IPA/VI/mẹo, tốc độ 0,5/0,75/1/1,25, trước/sau/làm lại/kết thúc. Thêm/bỏ lưu rồi mở lại đúng câu. Không cộng đôi khi chạm hai lần. | U S D |
| W10 | `topicAudio.js`: kiểm cả chủ đề có bản thu và câu dùng giọng máy, giọng thiếu, audio hỏng, dừng giữa chừng. Sau khi đổi câu không phát tiếp mẫu cũ. TTS máy không tự gửi văn bản tới AI. | U S D |
| W11 | Hội thoại theo chủ đề: nghe câu hỏi, mở/ẩn gợi ý, nói hoặc gõ, đi đúng lượt trước/sau. Nhập vai 3 kịch bản và một tình huống tự đặt, trả lời ngắn/dài, tổng kết, làm lại. Không gắn câu trả lời mẫu của kịch bản cũ cho câu hỏi đã đổi. | U S D |
| W12 | `Interview.jsx`: thử 4 nhóm, 3 mức kinh nghiệm, bộ 3 và 6 câu, dịch, gợi ý STAR, câu hỏi thêm, bỏ qua, tổng kết và xuất TXT khi chủ động. Hồ sơ tùy chọn, không tự nhớ. Mất mạng rồi có lại không đổi chủ đề đã lưu thành `general`. | U S D |
| W13 | `FiveMinute.jsx`, `fiveMinuteStore.js`: chọn tình huống → nghe mẫu → ghi và sửa → tự trả lời → hẹn ôn. Thử nhớ trước khi mở mẫu, dùng gợi ý, ôn ngày mai, hết bài đến hạn. Chuyển bài, tiếp tục cả active và paused, báo rõ phần nháp không giữ. Lịch 1–30 ngày, tương thích ID cũ. | U S D |
| W14 | `Library.jsx`: tìm kiếm đa nguồn, mở đúng câu/phim/bài hát, xem nguồn, tải trang tiếp, không kết quả. Nhập lại, xóa nguồn cá nhân có xác nhận; mất file không làm hỏng danh sách có sẵn. Không đưa nội dung riêng vào tìm kiếm công khai. | U S D |
| W15 | `Reading.jsx`: đọc cả bài hoặc từng câu, tự kiểm tra, thay tốc độ, ghi và so sánh. Dán trống, 1.300 và 1.301 ký tự, xuống dòng, dấu nháy và emoji. Kiểm cắt/chia theo web, không tách ký tự lỗi. Đoạn tự nhập không lấy nhầm bản thu kho sẵn. | U S D |
| W16 | `Study.jsx`, `SpeakingLibrary.jsx`: tìm theo từ, loại audio/text, trình độ, nhóm, chưa xong; ngẫu nhiên, chọn, shadowing, tự trả lời, chép nhanh, bỏ qua, hoàn tất. Nhập `speakly-study-1` (1–100 bài, 6 trường bắt buộc, có/không audio), kiểm lỗi và trùng, quay lại Tài liệu của tôi, phân biệt gói riêng và bài có sẵn. | U S D |
| C07 | Chỉ gọi `/study` khi máy chủ báo hỗ trợ kho cá nhân. Không hỗ trợ → mở kho sẵn, **0 lần gọi**. Thử phản hồi đến sau bước ghi âm và sau khi đổi bài; không đổi bài, quay về bước nghe hay ghi đè tiến độ. Mất mạng có nút thử lại. | U S E |
| W17 | `Review.jsx`: câu đã lưu mới đến hạn ngay; lọc trùng, nghe, gợi ý, lật đáp án, mở bài gốc, bỏ lưu. Cùng đồng hồ với web: Khó +10 phút; Vừa ×2 trong 1–180 ngày; Dễ làm tròn lên ×2,5 trong 3–180 ngày. Kiểm ngày 0, 1 và giới hạn trên. | U S |
| W18 | `Flashcards.jsx`: thẻ mẫu và cá nhân, tạo/sửa/xóa, tạo từ lỗi hoặc cụm, nghe, đảo mặt, gõ, lật. So chữ hoa/dấu câu, không bỏ dấu tiếng Việt khi chấm. `speakly-cards-1` nhập trùng không xóa lịch cũ. Học lại +10 phút, Nhớ rồi ×2 trong 1–120, Rất dễ ×3 trong 3–120 ngày. Đếm riêng thẻ mới/đến hạn. | U S D |
| W19 | `main.jsx`, `reviewDates.js`: tiến độ từng chủ đề, câu hoàn thành, chuỗi ngày và lịch sử chép. `dueAt` mili giây Unix, một ngày theo bộ chấm = 86.400 giây; `stats.days` theo `YYYY-M-D`, Buổi 5 phút theo `YYYY-MM-DD` địa phương. Thử 23:59 → 00:00, chuyển giờ mùa hè, đổi múi giờ và khởi động lại; không nhân đôi lịch hoặc đánh mất ngày. | U S D |

### Thêm trên iPhone: nhắc ôn cục bộ

Đề xuất: **mặc định tắt**. Sau lần hẹn ôn đầu cho chọn “Nhắc khi có bài đến hạn” và giờ địa phương. Gộp câu, thẻ có lịch và bài 5 phút; không lấy thẻ mẫu chưa học làm lý do báo. Dùng [quyền thông báo](https://developer.apple.com/documentation/usernotifications/asking-permission-to-use-notifications) và [lịch cục bộ](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app), không phụ thuộc APNs, tài khoản hay máy chủ. Đây không phải thông báo đẩy từ xa.

| ID | Ca thao tác → điều kiện đạt | Thử |
|---|---|---|
| N02 | Lần đầu không xin quyền. Chỉ xin khi người học bật, có giải thích và quyền bỏ qua. Từ chối/thu hồi → không hẹn mới, hiển thị cách mở Cài đặt, học như thường. Đổi quyền khi app chạy nền rồi mở lại phải cập nhật trạng thái. | U S D |
| N03 | Lấy ngày/giờ đã chọn đầu tiên không sớm hơn hạn. Ví dụ giờ nhắc 19:00, thẻ đến 19:05 → không nhắc lúc 19:00 hôm nay. Nhiều bài một ngày ≤1 lời nhắc. Không có bài thì không gửi. Một lần lập lịch có giới hạn, tính lại khi lịch thay đổi; không hứa tự chạy nền hay giao đúng phút dưới Focus. | U S D |
| N04 | Đổi giờ/múi giờ, ngày DST thiếu/trùng giờ, mở lại sau nhiều ngày, chấm lại, bỏ lưu, nhập/khôi phục, đồng bộ, đổi ngôn ngữ, xóa dữ liệu, đổi tài khoản, tắt nhắc: hủy và thay đúng nhóm ID của Speakly, dọn thông báo cũ đã hiện khi cần. Không lặp, không đổi `dueAt` để khớp giờ nhắc. | U S D |
| N05 | Khóa máy → nhận nội dung chung, không tên bài riêng, đáp án, hồ sơ, ID cá nhân hay token. Chạm khi app tắt/mở/nền → đợi tải dữ liệu, vào đúng danh sách ôn. Nếu đã ôn, đổi chủ hoặc mục đã xóa → màn an toàn, không mở dữ liệu cũ. Nếu đang ghi âm, hoãn chuyển màn. | U S D |

## 4. Phát âm và bài nâng cao

| ID | Ca thao tác → điều kiện đạt | Thử |
|---|---|---|
| W20 | `IpaPractice.jsx`, `IpaTeacher.jsx`: đối chiếu toàn bộ cặp âm và mục dạy âm. Nghe phân biệt, chọn, phản hồi, thử lại với từ mới, ghi và so sánh. Có hướng dẫn môi/răng/lưỡi/luồng hơi/rung và liên hệ tiếng Việt. Đổi cặp giữa lượt, mic bị từ chối, hết giới hạn 6 giây, 12 giây cho câu hướng dẫn và thoát giữa chừng đều an toàn. | U S D |
| W21 | `WordTraps.jsx`: đủ 130 ID duy nhất, tìm kiếm không dấu, lọc, không kết quả; hiện IPA, lỗi, cách đọc Việt sai → gần đúng, mẹo và nguồn. So `Wednesday`, `conquer`, `thorough`/`thoroughly`, `restaurant`, biến thể hợp lệ và trọng âm danh từ `record`. Không khôi phục từ đã loại do dữ liệu cũ. | U S |
| W22 | Kiểm ánh xạ và giải mã đủ 390 mẫu từ/cụm/câu, nghe thật `Wednesday`, `vehicle`, mục cuối và một danh từ đổi trọng âm. Thử loa iPhone ở chế độ im lặng, tai nghe, đổi tuyến khi đang phát, chạm nhanh, phát lại sau ghi. Không chỉ đổi biểu tượng loa khi không có tiếng. | U S D |
| W23 | `SoundDrills.jsx`, `soundDrillLogic.js`: 42+42+42 câu, thêm 16 mục `sentenceRhythm.js`. Kiểm trọng âm trong câu, âm cuối, vị trí nối giữa từ, nhịp câu. Đảo đáp án không đổi chỉ mục từ, nghe đầy đủ, sửa và luyện lại, nhớ mục đã làm. | U S D |
| W24 | `WorkVocabulary.jsx`: giới thiệu bản thân, phỏng vấn, Dev, Data Scientist, leader, PM, quản lý công việc. Nghe, nghĩa, câu ví dụ, nhớ lại/điền cụm; thử dấu nháy cong và cụm nhiều từ, không cần đăng nhập kho MP3. | U S D |
| W25 | `AdvancedListening.jsx`: **Nghe chép chỗ dễ sót** (8 mẫu): nghe → chép → chỉ đúng chỗ sót → thử lại. **Ý chính và chi tiết** (3 mẫu): chọn ý chính trước, nghe lại và trả lời chi tiết, không lộ đáp án sớm. | U S D |
| W26 | `AdvancedSounds.jsx`: **Nghe phân biệt âm** với 27 nhóm, đổi sang cặp chưa luyện, tự nói và đối chiếu. **Nhắc theo cụm và shadowing** (5 mẫu): phát từng cụm rồi cả câu, thử điều chỉnh nhịp và ngừng giữa lượt. | U S D |
| W27 | `AdvancedSpeaking.jsx`: **Kể lại 4–3–2** (4 cặp chuyện), 240/180/120 giây và bản ngắn 30/30, có thể chỉ bấm giờ không ghi âm, chuyển chủ đề; kiểm đồng hồ khi khóa máy. **Tìm thông tin thiếu** (3 cảnh) hỏi → đề xuất → xác nhận, trả lời mơ hồ phải thử lại. Cả 6 phương pháp phải vào, thoát và học được không AI. | U S D |
| C08 | `PronunciationPanel.jsx`, `pronunciation-*.js`: tách Pronunciada khỏi ASR và nhận xét AI. Chỉ làm nóng sau khi màn luyện sẵn sàng. Có tiến độ thật hoặc trạng thái không xác định, hủy/thử lại, bộ nhớ đệm, lỗi tải, thiếu dung lượng, mẫu không hỗ trợ. Hiển thị từ và âm cần luyện, giải thích độ tin cậy; không chấm bừa đoạn im lặng/nhiễu. | U S D |
| C09 | Thử tích hợp native riêng **trước khi thêm thư viện**: xác nhận quyền dùng model, đặt ngưỡng RAM/thời gian/sai số cho máy iOS 17 trước đo. Bộ mẫu cùng web: đúng, thiếu từ, sai âm, im lặng, ồn. Ghi byte tải, khởi động lạnh, độ trễ sau đó, đỉnh RAM và 10 lượt liên tục. Không đạt → tự so sánh/khớp chữ có nhãn, **chưa tương đương âm vị**. | U D |

## 5. Audio, dịch vụ AI và quyền riêng tư

| ID | Ca thao tác → điều kiện đạt | Thử |
|---|---|---|
| N06 | Chỉ xin mic khi bấm ghi; thử cho phép, từ chối, cấp lại ở Cài đặt, thu hồi khi app ở nền. Không mic vẫn nghe/đọc/gõ. Thu và nghe lại nhiều lần, chặn nhấn đúp, hủy, im lặng, mức rất nhỏ, bản thu ngắn và chạm giới hạn: thường 45 giây; đọc/phỏng vấn 90 giây; bài IPA và kể lại có giới hạn riêng. Kiểm nhập bản ghi qua Files trống/hỏng/đúng/vượt 20 MiB và quá thời lượng. Giữ bản tốt nếu lượt sau bị ngắt. | U S D |
| N07 | Đang phát/ghi → cuộc gọi, khóa máy, nền, tháo tai nghe, đổi Bluetooth → dừng an toàn, không tự mở lại mic, kiểm định dạng thật khi bắt đầu lại. Một tap/bus, bộ đệm hữu hạn; quá tải báo lỗi, không bỏ mẫu âm thầm. Giữ chất lượng nghe lại riêng với WAV mono 16 kHz/PCM dùng cho dịch vụ khi cần. | U D |
| C10 | `OfflineFeedback.jsx`, `Recognition.jsx`: xin Speech riêng; kiểm hỗ trợ tại máy và buộc nhận dạng tại máy. Tắt mạng, thiếu gói ngôn ngữ, không cấp quyền → tự nghe hoặc nhập chữ. Không gọi nhận dạng mạng ngầm, không biến độ khớp bản chép thành điểm âm vị. | U S D |
| W28 | Giữ đầy đủ Cài đặt AI: Gemini, Groq, OpenRouter và kiểu OpenAI-compatible, model, nguồn, số khóa có quyền thấy, giới hạn, thử model, giọng, khóa dự phòng. Thử 0/1/nhiều khóa, trùng, sai định dạng, xóa khóa đang chọn, nhập tệp khóa có cảnh báo. Không tự xuất file khóa thô; ghi khác biệt nếu không có chức năng xuất chủ động của web. | U S |
| C11 | Khóa riêng → thiết bị gọi **trực tiếp** đúng nhà cung cấp, kể cả Gemini khi máy chủ có khóa. Khóa máy chủ không về app. Kiểm preset OpenRouter/Groq/DeepSeek/Mistral/Together, HTTPS và đích khóa cố định theo `compatible.js`. Từ chối đích bị loại (gồm OpenAI/Azure), chuyển hướng khác miền; không gắn session máy chủ vào URL tùy chỉnh. | U S D E |
| N08 | Khóa trong phiên biến mất sau khởi động lại; nếu người học chọn nhớ mới lưu Keychain `WhenUnlockedThisDeviceOnly` riêng. Cập nhật không tạo bản trùng. Khóa máy, đổi nguồn, thu hồi, xóa và đăng xuất. Không thấy khóa trong UI mặc định, log, backup, UserDefaults, ảnh hay tệp tạm. | U D |
| C12 | `quota.js`, `provider.js`: quay vòng theo lượt, hạn mức chung theo project/tổ chức; 429 không gửi lại trên cùng nhóm trước hạn, kể cả nút “Thử model đã chọn”. Chỉ thử thêm khóa khi có xác nhận nhóm độc lập đúng quy tắc. 503, model dự phòng, khóa ghim cho Orpheus: đối chiếu đích và số lượt bằng đồng hồ giả. | U S E |
| C13 | Nêu rõ dữ liệu và nơi nhận trước khi gửi. Kiểm đủ 4 tổ hợp cho phép dự phòng chữ/ghi âm, không đọc được quyền, tắt AI và đổi khóa. Không suy diễn quyền gửi audio từ quyền gửi chữ. Kiểm tra lại ngay trước mọi lần gửi. | U S D |
| C14 | `recordingRetry.js`: khi đủ cấu hình và đã cho phép, mô phỏng lỗi liên tiếp → Gemini → Groq → chờ ≥5 giây → Groq → Gemini → dừng. Là 4 **lượt nhà cung cấp**, không nhất thiết 4 HTTP. Thành công từng bước thì dừng đúng chỗ; đã có bản chép thì lượt cứu nhận xét chỉ gửi chữ. Xác minh payload từng lượt. | U S |
| C15 | Thử 429/503/timeout/mạng và lỗi vùng Gemini 400/403 đã nhận diện, đối chiếu với lỗi 400 dữ liệu, khóa, thanh toán, quyền, model, relay không hợp lệ. Tôn trọng `Retry-After`; đợi quá 120 giây thì dừng. Hủy khi đang chờ/đang chép, tắt AI, xóa khóa hoặc thu hồi → **0 yêu cầu mới**, không áp kết quả muộn, giữ bản thu. | U S D |
| C16 | `transcription.js`, `coach.js`: ghi → chép → nhận xét, đọc được cả phần có nội dung khi `usage` trống; báo rõ nhận xét chỉ dựa trên chữ. Thử Gemini Live và bản ghi, Groq Whisper, thiếu lời, kết quả lặp, WebSocket ngắt, hàng đợi trước/sau kết nối vượt 1 MiB → dừng rõ, không tăng RAM vô hạn. | U S D E |
| C17 | `voice.js`: thử bản thu/giọng máy, Gemini TTS và Groq Orpheus. Xác nhận văn bản gửi, đúng giọng, tốc độ, nút hủy, lỗi quota. Đổi bài/giọng khi đang tải không phát nhầm; không dùng dịch vụ khác trái lựa chọn. | U S D E |
| W29 | `guide*.js`: sổ tay không mạng dẫn đến đúng nút; hỏi “Làm sao để lưu câu trong Luyện nói?” cho hướng dẫn chứ không mở bài. “Dịch restaurant” có IPA; “Học tiếng Anh thế nào?” không tự chèn màn hình hiện tại. Khi hỏi “Bước tiếp theo?” mới dùng ngữ cảnh phù hợp. Hủy, xóa, quay lại đúng chỗ. | U S |
| C18 | Trợ lý trực tuyến: câu hỏi học tập, dịch, hướng dẫn, lộ trình, yêu cầu tạo bài từ VI/EN. Đưa đúng loại/chủ đề/số lượng vào bản nháp, cho kiểm tra trước khi sinh. Không tự đưa hồ sơ riêng, bản ghi hoặc khóa vào prompt. | U S E |
| C19 | `Studio*.jsx`, `studio.js`: làm trọn từng loại **nghe–nói theo chủ đề, tình huống nói, đọc hiểu, viết, ngữ pháp, phát âm, từ vựng, trắc nghiệm, nghe chép, bài hát** từ đầu trang và qua trợ lý. Kiểm A1–C2, tạo, làm bài, xem giải thích/đáp án, lưu/mở lại/xóa. Không mở che mic đang chạy. | U S D E |
| C20 | Chủ đề động vật/idiom: thử 0, 1, 10, 11, 50, 51; chỉ nhận 1–50, chia lô 10, chống trùng, đúng một câu có cụm mục tiêu cho mỗi mục và dịch đủ. JSON sai, thiếu trường, đầu ra không an toàn, dừng giữa lô, dữ liệu đến muộn → không lưu bài hỏng. Hết chỗ báo chỉ dùng trong phiên. | U S |
| C21 | `studioAudio.js`: nghe chép sinh 2–5 đoạn, hiện bản chép đúng lúc; bài hát mới 4–8 dòng, đúng chuỗi nốt, giai điệu PCM và ô trống. Phân biệt giọng đọc với hát thật. Tạo hội thoại AI riêng 3/4/5 lượt, chọn vai, lưu vào Hội thoại của tôi, mở lại; tạo bộ phỏng vấn và câu hỏi thêm theo hồ sơ đã chọn gửi. | U S D E |

## 6. Media, kho riêng và tình huống hồi quy

| ID | Ca thao tác → điều kiện đạt | Thử |
|---|---|---|
| W30 | `Cinema.jsx`: chọn phim, tìm câu, dịch, nghe gốc, từ/cụm/câu, kéo mốc và tinh chỉnh 0,05 giây, lặp, tốc độ, luyện lại, so giọng, xuất WAV **chỉ khi được phép**. Đang ở câu 2, trang dữ liệu mới chỉ còn câu 1 → giữ phiên hợp lệ hoặc chọn lại an toàn, không trắng màn hình. | U S D |
| W31 | `Library.jsx`, `batch.js`, `subtitles.js`: Files → nhập một hoặc nhiều video/audio và SRT/VTT UTF-8, ghép đúng thư mục và hậu tố ngôn ngữ, chỉnh lệch thời gian. Hai file cùng tên khác bộ không tự ghép. Kiểm trùng, sai định dạng, quá giới hạn, codec thực không hỗ trợ, file khóa, hủy giữa chừng, thiếu bộ nhớ, mở lại. Không hỏng kho cũ. | U S D |
| C22 | `YouTube.jsx`: thử URL thường, rút gọn, `t=102s`, ID sai, video cho/chặn nhúng và lỗi 153. Nhúng IFrame nội tuyến, [định danh ứng dụng đúng quy định](https://developers.google.com/youtube/terms/required-minimum-functionality) theo bundle thực sau ký. Có “Mở trên YouTube”. Không tải/xuất WAV, tách hay gửi lại audio YouTube. | U S D E |
| C23 | Thử dán phụ đề có mốc và nhập SRT/VTT/TXT; không có phụ đề; quyền relay không đủ; lỗi mạng. Phân biệt lấy bản chép đầy đủ khi được phép với **tạo bằng Gemini từng khoảng tối đa 120 giây**. Không áp trần 2 phút cho phụ đề đã có; không gửi URL kèm tham số riêng. | U S D E |
| C24 | `segmentDialogue.js`: phụ đề dài hơn 20.000 từ, kiểm lô tối đa 20.000 từ/200.000 ký tự/4.000 dòng theo logic web, giao nhau tối đa theo cửa sổ 30 giây, giữ ID gốc. Kiểm cảnh 9,9/10/30/30,1 giây, mốc đầu/cuối, không ghép đoạn rời, không lặp, có danh sách chọn; không đủ cảnh phải nói rõ. Chỉ kiểm tạp âm thật khi có quyền và thực sự nghe audio. | U S D E |
| W32 | `Dictation.jsx`, `dictation.js`: thử nguồn có sẵn, phim và nguồn riêng đủ quyền. Câu đơn và 2–4 câu liền ≤22 giây, khác chế độ cảnh AI. Chọn danh sách/xáo không lặp, nghe lại, gợi ý, nhập và đối chiếu thêm/bớt/thay từ. 4 đúng/5 từ, không chèn thêm → 80%. Lưu 20 kết quả gần nhất, ôn từ sai, đánh dấu đã thuộc. | U S D |
| W33 | `Songs.jsx`, `songAudio.js`: thử cả bản thu và giai điệu tổng hợp, theo dõi/chọn đúng dòng kể cả tua, dịch, ô trống, cụm từ, thẻ, nghe lại, đổi bài khi đang phát và mở bằng ID cũ. Không nhầm bản thu với nhạc tạo bằng PCM. | U S D |
| W34 | `WatchShelf.jsx`: mở đúng nguồn ngoài theo bộ lọc, xử lý không kết quả, link không mở được và quay lại bài cũ. Không chép tài liệu hay gửi token theo link. | U S D E |
| C25 | `PrivateLogin.jsx`: đăng nhập kho riêng **khác** đăng nhập đồng bộ. Thử chưa cấp quyền, sai thông tin, đúng phiên, hết hạn và đăng xuất trong lúc tải. Không nhúng thông tin đăng nhập, dữ liệu kho, địa chỉ lưu nội bộ hoặc URL ký vào gói app, backup hay log. | U S D E |
| C26 | `WorkListening.jsx`, `privateShelf.js`: Tech/Phỏng vấn/Công việc; lọc thời lượng, tìm, chỉ bài nghe được. Tách số tình huống và MP3 xác nhận được; thử trạng thái mới/cũ/không kiểm tra được, làm mới, không hardcode 200. Chọn mới tải, phát/dừng/tua/lặp/tốc độ, chép, chấm, tự đối chiếu. Kiểm HTTP 206/416, ngắt, đổi tài khoản, không phát cache sau đăng xuất. | U S D E |
| C27 | `PrivateTextShelf.jsx`, `privateText.js`: nguồn, loại, trình độ, tìm kiếm; nói/viết/đọc/từ vựng/ngữ pháp/trắc nghiệm; hiển thị đề, chọn, mở đáp án, giải thích song ngữ khi có, sao chép chủ động. Rỗng, lỗi và đổi phiên không lộ nội dung trước đó. | U S D E |

## 7. Kiểm tra chéo trước khi phát bản thử

Áp dụng cho mọi màn và sheet. Một bài mở được nhưng không nghe, không thao tác hoặc không lưu được thì chưa đạt.

| ID | Ca thao tác → điều kiện đạt | Thử |
|---|---|---|
| G04 | iPhone nhỏ và lớn, iOS 17 thật cùng runtime mới nhất có sẵn, dọc/ngang theo hỗ trợ, sáng/tối, VI/EN, bàn phím mở, cỡ chữ thường và lớn nhất. Không che nút ghi/dừng, không cắt nhãn, vùng an toàn và nút quay lại dùng được, chạm mục tiêu tối thiểu 44×44 pt. Kiểm iPad/Split View nếu tuyên bố hỗ trợ. | S D |
| G05 | VoiceOver: đúng thứ tự, nhãn–giá trị–trạng thái, đọc câu tiếng Anh đúng ngôn ngữ, đưa tiêu điểm về nơi mở sau đóng sheet, phân biệt đúng/sai không chỉ bằng màu. Giảm chuyển động, tăng tương phản và màn hình nhỏ; không đọc đồng hồ từng giây át lời mẫu. | S D |
| G06 | Chạy lại chuỗi: cài sạch → học offline → ngắt giữa ghi → lưu câu → tạo thẻ → hẹn ôn → cập nhật app → nhận nhắc → ôn → xuất/nhập → sync hai thiết bị. Đổi nguồn và mất mạng tại mỗi ranh giới. Không mất tiến độ, mở sai tài khoản hoặc phát lại nội dung riêng. | U S D E |
| G07 | Chẩn đoán: chỉ mã lỗi an toàn, bản dựng, thời điểm, ID đối chiếu. Cấm khóa, cookie, lời học, phụ đề, đường dẫn cá nhân, âm thanh, phản hồi thô trong log, analytics, ảnh và artifact. Nếu tích hợp `POST error`: chỉ `code,operation,transport,status`, ≤192 byte UTF-8, bỏ trùng, ≤8/phút theo hợp đồng. Cho xem nội dung trước khi chia sẻ. | U S D |
| G08 | Ghi chuẩn trên iPhone yếu nhất được hỗ trợ: thời gian mở lạnh/ấm tới lúc thao tác được, độ trễ phát/ghi, RAM đỉnh, năng lượng, dung lượng và byte mạng cho kho, video, Live, chấm âm. So cùng máy/build Release/cùng bộ mẫu trước và sau; ghi p50/p95 và số lượt khi đủ mẫu, riêng lỗi và lần chậm nhất. Đặt ngưỡng trước đo. Thử 10 vòng mở–hủy–mở, bộ nhớ thấp, chậm mạng, không tải trước toàn kho riêng. | U D |
| G09 | Kiểm `PrivacyInfo.xcprivacy`, lý do dùng API đúng thực tế, lời xin quyền, giấy phép, nguồn, tác giả và điều khoản từng tài sản. Không công khai IPA thử giới hạn, pairing file, dSYM, log thô; không nhầm artifact repo công khai là riêng. README ghi riêng mức hỗ trợ, build, thiết bị đã chạy và giới hạn còn mở. | U D |

### Chia việc không chồng tệp

Đường dẫn tính từ `ios/Packages/SpeaklyKit/Sources/` trừ khi ghi rõ. Mỗi nhánh chỉ thêm phần của mình và test cùng tên. **Một người tích hợp** sở hữu `ios/App/`, `project.yml`, `Package.swift`, tập dịch dùng chung, router, CI, các phiên bản dữ liệu và README. Không để hai nhánh sửa cùng store hoặc cùng quy tắc đồng bộ.

| Thứ tự | Phạm vi và thư mục đề xuất | Đầu vào bắt buộc / đầu ra kiểm chứng |
|---|---|---|
| 0 · P0–P1 | Giữ nguyên nhánh cài thử, âm thanh và một chủ đề. Thử riêng C02 sau P0, C09 sau P1; không thêm SDK vào bản chính. | G01–G02, N01, N06–N07. Chưa có iPhone thì để cổng thiết bị mở. |
| 1a · P2 | `ios/scripts/`, `ios/Fixtures/`, `SpeaklyCore/Catalog/`: xuất kho cho phép, khóa ID, quyền và hash, hợp đồng cấu hình. | W04–W05, C01. Không mở rộng dữ liệu phát hành trước khi đạt P2. |
| 1b · P2 | `SpeaklyCore/Exchange/`, `SpeaklyServices/Storage/`: schema phiên bản, đồng hồ, backup, ghi nguyên tử, phân vùng phiên. | Hai chiều JS ↔ Swift W06–W07. Chốt protocol lấy nội dung, tiến độ, audio, điều hướng và đồng hồ trước các nhánh giao diện. |
| 2a · P3 | `SpeaklyFeatures/Today/`, `Library/`, `Interview/`: vòng học, thư viện tìm kiếm, nhập vai, phỏng vấn, buổi ngắn. | W01–W03, W08–W14, C10. Thư viện gọi giao diện tra cứu chung, không tự giải mã media. |
| 2b · P4 | `SpeaklyCore/Review/`, `SpeaklyFeatures/Review/`, `SpeaklyServices/Reminders/`. | W17–W19, N02–N05. Chỉ một nơi tính ngày đến hạn, không lưu lịch thông báo như tiến độ học. |
| 2c · P5 | `SpeaklyFeatures/Study/`, `Pronunciation/`, `Advanced/`: tài liệu, bài đọc, 6 bài nâng cao, IPA, từ và âm. | W15–W16, W20–W27, C07–C09. Chấm âm vị vẫn phải qua cổng riêng. |
| 3a · P6 | `SpeaklyServices/AI/`, `SpeaklyCore/AI/`: điểm đến, quyền, quota, chép/Live, chuyển nhà cung cấp và TTS. | C11–C17, N08. Hợp đồng giả và kiểm số lần gửi trước khi nối thật. |
| 3b · P6 | `SpeaklyFeatures/AISettings/`, `Guide/`, `Studio/`: giao diện cấu hình và tạo bài, mở từ các màn học. | W28–W29, C18–C21. Dùng dịch vụ 3a, không tự gửi request hay tự thử lại. |
| 3c · P7 | `SpeaklyCore/Media/`, `SpeaklyServices/Media/`, `SpeaklyFeatures/Media/`: nhập, phụ đề, phim, YouTube, chép và hát. | W30–W34, C22–C24. Dùng bộ điều phối âm thanh P1; chọn cảnh AI phụ thuộc 3a. |
| 4 · P8 | `SpeaklyServices/Identity/`, `Sync/`, `SpeaklyFeatures/PrivateLibrary/`: quyền từng API, đồng bộ, kho riêng. | C02–C06, C25–C27, kiểm lại C01/C07/C23. Không nhúng thông tin TiDB, Supabase hay quyền chủ vào iOS. |
| 5 · Nghiệm thu | Tích hợp một SHA ứng viên, khóa manifest; chạy các kiểm thử liên quan và G04–G09. P9 và G03 chỉ khi đã có quyết định phát TestFlight. | Lập bảng kết quả theo ID, tách mã đã viết, CI, simulator, iPhone và dịch vụ thật. |

**Sau khi triển khai đủ**, giao năm lượt kiểm tra độc lập trên cùng SHA: (1) logic, lịch ôn và dữ liệu; (2) UI/UX, responsive và trợ năng; (3) lỗi tiềm ẩn, race, gián đoạn và khôi phục; (4) bảo mật, quyền, luồng dữ liệu; (5) hiệu năng và tài nguyên. Mỗi phát hiện phải có bước tái hiện, hành vi kỳ vọng/thực tế, mức ảnh hưởng và test chống tái phát. Sửa xong, chạy lại các dòng bị ảnh hưởng trên SHA mới. Không dùng bản đặc tả này thay cho năm lượt kiểm tra.
