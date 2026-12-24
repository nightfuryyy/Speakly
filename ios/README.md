# Speakly cho iPhone

**SwiftUI · iOS 17+ · đang thử nghiệm.** Bạn có thể bắt đầu bằng tám câu ở quán cà phê, nghe câu mẫu, tự ghi và đối chiếu ngay trên máy. Bản iOS chưa thay thế bản web, chưa có bản ký hay liên kết tải công khai.

[Nhánh giao diện iPhone](https://github.com/nightfuryyy/Speakly/tree/ui/ios-web-mobile-parity/ios) · [Kế hoạch và tiêu chí nghiệm thu](../docs/ios/mobile-web-ui-plan.md) · [Kiểm tra bố cục trên Simulator](../docs/ios/mobile-visual-parity.md) · [Đối chiếu web v60](../docs/ios/parity.md) · [Cài thử và kiểm tra trên iPhone](../docs/ios/install-sidestore.md)

## Bắt đầu với bản thử

Khi được gửi **hai tệp cài qua kênh riêng**, dùng [hướng dẫn SideStore](../docs/ios/install-sidestore.md). Cần máy tính ở lần thiết lập đầu, không cần tự build. Nếu chưa có tệp, mã nguồn ở nhánh thử không phải bản cài.

1. Cài **A**, chọn một số kiểm tra khác 0. Cài đè **B** bằng cùng tài khoản, không gỡ A. Trong bản B, vào **Cài đặt → Chẩn đoán → Kiểm tra cập nhật** để xem số; kiểm tra thêm ngôn ngữ và mã bản dựng trong Cài đặt.
2. Bật chế độ máy bay. Trong **Hôm nay**, chọn **Nghe mẫu → Ghi âm → Dừng ghi → Nghe bản của tôi**. **Tốc độ nghe mẫu** có bốn mức 0,5×, 0,75×, 1×, 1,25×; thay đổi không làm nhanh/chậm bản của bạn. Chỉ cấp mic nếu muốn ghi. Đổi câu rồi mở lại app để kiểm tra vị trí.
3. Sau khi dừng ghi, chọn **Chép và đối chiếu trên máy** ngay dưới nút nghe lại. Câu mẫu (kể cả bài đọc tự nhập, bước nói theo của Buổi 5 phút và shadowing tài liệu) hiện số từ khớp và %: ví dụ nói đủ 3 từ mẫu rồi thêm 1 từ sẽ là **3/3 từ · 75%**. Bạn có thể sửa lời chép rồi bấm **Đối chiếu**. Phỏng vấn, hội thoại và câu tự trả lời chỉ hiện bản chép, không tính %. Thiếu quyền Speech hoặc máy không hỗ trợ tiếng Anh Mỹ tại máy: nghe lại rồi tự gõ. Apple Speech chỉ chạy khi bạn chọn; sau lần chép thành công, bạn có thể bật tự chép các lượt tiếp theo **của đúng câu này**. Không tự gửi bản thu cho AI.
4. Tự chép chỉ nhận bản thu **tối đa 45 giây**, không cắt âm thanh để chấm. Bài đọc và phỏng vấn vẫn được ghi/nghe lại **tới 90 giây**; nếu dài hơn 45 giây, hãy gõ lại hoặc ghi đoạn ngắn. Bản chép không phải điểm phát âm và không lưu vào sao lưu/tiến độ.

**Kích hoạt bằng mã thử nghiệm (máy chủ và bản iOS có hỗ trợ).** Mở **Cài đặt → Cài đặt AI → Nhập mã thử nghiệm**, nhập hoặc dán mã cá nhân, đọc nơi nhận dữ liệu rồi xác nhận nếu bạn đủ 18 tuổi. Groq mặc định tắt. Bạn cũng có thể chọn tệp `.speaklyinvite`. Với lời mời dài hạn, app giữ quyền trên iPhone và tự lấy phiên 15 phút mới khi bạn chủ động dùng AI văn bản; không cần nhập lại sau vài ngày hoặc khi mở lại. Lời mời kiểu cũ vẫn có hạn. Nếu xóa quyền, đổi máy, mất Keychain hoặc quyền bị thu hồi, cần liên hệ người cấp mã. Mã không gia hạn chữ ký IPA/SideStore/TestFlight.

**Mã cấp quyền gì?** Trợ lý ảo, tạo bài văn bản và nhận xét câu trả lời phỏng vấn dạng chữ dùng được AI văn bản của Speakly mà không cần khóa riêng. Học bài có sẵn, ghi/nghe lại trên máy, ôn tập và xuất/nhập bản sao lưu không cần mã. Nhận xét bản ghi, Gemini Live dùng mic và giọng AI trực tuyến vẫn cần khóa cá nhân và quyền riêng. Mã không bật đăng nhập, đồng bộ, kho riêng hoặc chấm âm vị Pronunciada.

## Tìm tính năng

| Mục | Có thể thử |
|---|---|
| **Hôm nay** | Chọn một trong 22 chủ đề có sẵn, luyện ngay và tiếp tục đúng câu khi mở app lại; nghe, ghi âm và đánh dấu câu; nhấn **Trợ lý ảo** để hỏi cách học hoặc chuẩn bị một đề bài. |
| **Kho bài** | Tạo bài với AI, luyện nói và nghe theo chủ đề, phỏng vấn, IPA và 130 từ dễ nhầm, phim, nhạc, nghe chép, Tài liệu của tôi (`speakly-study-1`), tệp và phụ đề của bạn. |
| **Ôn tập** | Mở câu đã lưu hoặc thẻ mẫu, chọn **Luyện trong bài gốc** để về đúng câu mà không mất vị trí trong Kho bài; lật thẻ, đổi chiều Anh ↔ Việt, nghe và gõ đáp án rồi tự chấm để xếp lịch ôn; [nhập và xuất dữ liệu](../docs/ios/review-transfer-qa.md) qua ứng dụng Tệp. |
| **Tiến độ** | Xem số liệu trên máy. [Đăng nhập và đồng bộ tài khoản chưa bật](../docs/ios/native-account-gates.md). |
| **Kho bài → Nâng cao** | Nghe chỗ dễ sót, nghe hai lượt, phân biệt âm, shadowing, kể 4–3–2 và hội thoại tìm thông tin. |
| **Cài đặt** | Tiếng Việt hoặc Anh, [nhắc hằng ngày hoặc chỉ khi đến hạn](../docs/ios/review-reminders.md), Chẩn đoán và Cài đặt AI. |

**Muốn nhận lời nhắc?** Vào **Cài đặt → Ôn tập**, chọn giờ. Chọn **Chỉ khi có bài đến hạn** trước khi bật **Nhắc ôn** nếu bạn chỉ muốn được nhắc sau khi hẹn ôn câu, thẻ hoặc Buổi 5 phút. Mặc định không xin quyền. Lịch nằm trên máy; mở app để cập nhật lịch tiếp theo.

**Tập phỏng vấn?** Chọn bộ câu hỏi trong **Kho bài → Phỏng vấn**. Có thể trả lời bằng giọng nói, xem gợi ý STAR rồi xuất ghi chú TXT qua Tệp. Nếu chọn AI góp ý, chỉ câu hỏi và phần bạn gõ ở lượt đã xác nhận được gửi đi. Hồ sơ, lượt trước và bản ghi không đi cùng.

**Muốn thêm bài?** Vào **Kho bài → Duyệt kho trực tuyến**, chọn nhóm rồi bấm tải. GET ẩn danh trên máy chủ Speakly đọc 10 loại: chủ đề kèm hỏi đáp, bài nói, tình huống, đọc hiểu, phỏng vấn, từ vựng, câu phim, hội thoại nghe chép, bài hát và nguồn xem. Không gửi hồ sơ, khóa, bản ghi hay tài liệu cá nhân. Máy nhớ lựa chọn nguồn; nội dung tải chỉ giữ trong phiên. Màn phù hợp dùng bản tải tương thích và giữ bài có sẵn. Sau khi khởi động lại, quá 30 giây, hoặc mất mạng trước khi có bản tải, bài có sẵn vẫn mở được. Dùng giọng đọc trên máy hoặc giai điệu tổng hợp được kiểm tra; không tải MP3/video gốc. Bạn có thể bấm mở trang nguồn được ghi công. Đọc thêm [giới hạn và ca kiểm](../docs/ios/public-curriculum-qa.md).

**Nghe chép.** Trong **Kho bài → Nghe chép, phim và bài hát**, chọn **Nghe chép**. Tối đa 20 kết quả và 12 bài cần ôn được lưu kèm vị trí từ sai, không lưu nguyên câu bạn gõ. Khi ôn thẻ, mục đến hạn đứng trước thẻ mới; tìm theo từ khóa rồi chuyển trang nếu có hơn 40 kết quả.

**Dữ liệu và quyền riêng tư.** Bản thu mẫu bằng giọng AI, Micro Voca và dữ liệu phát âm nằm sẵn trong ứng dụng. Mặc định máy đọc ngoại tuyến. Chỉ khi chọn giọng AI trong phiên, nút nghe mẫu ở bài có sẵn mới có thể gửi câu tới nhà cung cấp đã chọn. Nếu dịch vụ không khả dụng, ứng dụng phát bản thu có sẵn, rồi tới Micro Voca và giọng hệ thống. Câu bạn tự nhập không được gửi đi để nghe mẫu. Không có Pronunciada trong bản này. Khi bạn chọn nhận xét bằng AI ở **Hôm nay** hoặc khi luyện nói theo chủ đề cài sẵn, hãy kiểm tra nơi nhận và xác nhận trước khi gửi bản thu. Xác nhận hiển thị số lượt, thời lượng ước tính và câu mẫu. Nếu lượt ghi mới bị lỗi, bạn có thể nghe lại bản trước nhưng không thể gửi nhầm bản đó. Chép trên máy và gửi bản ghi đến AI là hai thao tác riêng. Video YouTube và dịch vụ AI cần mạng. Ngoài AI văn bản thử nghiệm đã kích hoạt, AI trực tuyến dùng khóa cá nhân, mặc định tắt. Chỉ chọn lưu trong Keychain nếu muốn dùng tiếp; không đưa khóa vào bản sao lưu học tập. Xóa khóa trong app không thu hồi khóa tại nhà cung cấp. Khi chọn OpenRouter, câu hỏi còn được chuyển đến bên chạy model.

**Không sử dụng khóa thật nếu chưa đáp ứng [điều khoản nhà cung cấp](../docs/ios/release-readiness.md).** Chỉ thử bằng ví dụ không nhận diện cá nhân. Không gửi bản thu nhận diện được cho dịch vụ Gemini miễn phí. Khóa riêng không thay thế điều kiện về tuổi, mục đích và khu vực.

**Tài liệu của tôi.** Bạn có thể hủy lúc mở tệp. Nếu chỉ mục bị hỏng, hãy đọc lại trước. Chỉ chọn **Tách chỉ mục bị hỏng…** để bắt đầu kho mới khi đã kiểm tra: gói cũ không còn hiện trong danh sách, nhưng ứng dụng không xóa bản sao cũ hoặc tệp gốc. Lỗi truy cập tạm thời không đủ điều kiện để tách.

**Bản sao lưu.** Tệp JSON do bạn tự xuất chỉ chứa các nhóm đã chọn. Đây không phải bản sao lưu cả iPhone: tùy cài đặt thiết bị, hệ điều hành vẫn có thể sao lưu dữ liệu học cục bộ. Kiểm tra [các giới hạn và tiêu chí nghiệm thu](../docs/ios/parity.md) trước khi giao dữ liệu thật.

## Nếu bạn phát triển

Mã web vẫn ở `master`. Với bản iOS hiện tại, lấy **nhánh thử**, không tải `master` rồi tìm Xcode project:

```sh
git clone --branch ios/offline-first-p01 --single-branch https://github.com/nightfuryyy/Speakly.git
cd Speakly
bash ios/scripts/check-content.sh
```

Lệnh cuối chỉ xác minh dữ liệu và quy tắc đóng gói bằng mẫu thử; dùng Bash, Node 22.22.0 và Python ≥3.9. Không cần khóa dịch vụ hay dữ liệu máy chủ. Kết quả sinh ở `ios/Generated/`, không commit. [Cấu hình XcodeGen](project.yml) thay cho project sinh tự động.

- [GitHub Actions](../.github/workflows/ios-ci.yml) chạy `core` trên Ubuntu khi push nhánh `ios/**`, `ios-main` hoặc mở/cập nhật PR vào `ios-main`. Push nhánh `ios/**` chỉ kiểm dữ liệu, cấu trúc và Swift độc lập; không kiểm SwiftUI hay AVFoundation. Muốn chạy mô phỏng, hãy mở PR (kể cả bản nháp) vào `ios-main`. Xem **Checks** trên PR để kiểm tra kết quả ghép thử, không suy từ trạng thái riêng của nhánh.
- **Ngoại lệ tạm thời cho PR nháp #19:** nếu còn `ios/ci-focused.json`, lượt mô phỏng chỉ chạy ca lỗi và ca mới. Danh sách đã qua là căn cứ để bỏ qua lúc gỡ lỗi, không phải kết quả của SHA hiện tại. Lượt chẩn đoán không tạo gói, kiểm tra `ios` cố ý chặn việc ghép; cần gỡ tệp trên và chạy đủ bộ trên đúng SHA cuối. Trong thời gian này, push nhánh chỉ kiểm hợp đồng; PR vẫn kiểm lõi Swift.
- `ios` dùng XcodeGen 2.49.1. PR vào `ios-main` dùng macOS 15 / Xcode 26.3 / simulator iOS 26.2; sau khi push `ios-main`, CI kiểm lõi, build và mở bài ngoại tuyến trên macOS 26 / Xcode 26.5 / simulator iOS 26.5 (ưu tiên iPhone 17e nếu có), không chạy lại toàn bộ XCTest. Chuyển PR từ nháp sang sẵn sàng không chạy lại với cùng mã. [Kịch bản CI](scripts/ci.sh) không tự tạo hoặc tải IPA lên. Hai gói A/B chưa ký chỉ được tạo bằng lệnh `ci.sh package` nếu có yêu cầu riêng trong môi trường tin cậy. Không phát IPA hoặc log thiết bị từ repo công khai. GitHub Actions chạy kiểm thử tự động, không thay thế việc cài, gia hạn và thử mic trên iPhone thật.
- Thêm chức năng ở [SpeaklyKit](Packages/SpeaklyKit); lắp dịch vụ trong [App](App). Đối chiếu lại dữ liệu và giấy phép trước khi mở rộng kho. Không thay đổi API web để làm test iOS qua.
- **Báo lỗi:** trong **Cài đặt → Chẩn đoán** xem các mã lỗi của phiên hiện tại. Chỉ dùng **Chia sẻ** sau khi xem trước. Ghi thêm phiên bản iOS và bước gặp lỗi. Không đính kèm bản ghi, Apple Account, tệp ghép đôi, mã đăng nhập hoặc khóa API. Nếu khôi phục có vấn đề, giữ nguyên app và dữ liệu thay vì gỡ cài đặt.

### Offline sample playback

`SampleAudio/index.json` maps trimmed catalog lines to SHA-256 filenames.
Keep only the indexed AAC mono 24 kHz M4A files in this folder. Match their speech level
(about -19 dB) so lessons that mix voices do not jump in volume. Source takes,
quality checks and model outputs stay outside the app. The build verifies
the manifest, digests and packaged bytes. Each speed uses the same file.
Learning uses an AI voice the learner turned on for the session first. Without
one, or when it fails, learning plays the local recording, then Micro Voca,
then the system voice. Drafts never go to an online voice.
Media speech and shadowing start from the local recording. Pronunciation
preserves any dedicated reference first.

### Micro Voca offline samples

On an Apple Silicon Mac with Xcode, run from ios/ after exporting the catalog:

```sh
bash scripts/prepare-voca.sh
swiftc -O -swift-version 6 -target arm64-apple-macosx14.0 Packages/SpeaklyKit/Sources/SpeaklyServices/MicroVoca/*.swift scripts/test-voca.swift -o "$TMPDIR/check-voca"
"$TMPDIR/check-voca" "$PWD/Generated/MicroVoca"
```

The normal content and tester scripts prepare the same resources before XcodeGen.
The fixed iOS 17 models take up to 96 tokens and 512 frames. The source packages
are conversions of oddadmix/micro-voca-english using tiny-voca-ane with one
function per package. See MicroVoca/NOTICE and the adjacent licenses.
For new catalog text, run `python3 scripts/voca-catalog.py --generate` with
Dizione 0.1.0 and DIZIONE_DATA configured on the build host. Commit both JSON
files. CI checks the exact unique text set and runs synthesis on macOS. The app
loads compiled models from the bundle on a background actor. It never downloads
weights. The encoder and decoder retry long input in phrase-sized parts with
16 frames of headroom. Single words use a000, sentences use sf1 for the female fallback. CLI tests check synthesis and WAV decoding.
Pronunciation quality and on-device latency need separate evaluation.
