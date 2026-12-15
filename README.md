# Speakly

**Tác giả Speakly:** QuanNDbk98

Bản web cá nhân cho người Việt luyện nói tiếng Anh. Giao diện React và Vite, có thể chạy dưới dạng web tĩnh hoặc kèm máy chủ cá nhân. Không cần tài khoản Speakly.

## Trợ lý Speakly

Mở **Trợ lý Speakly** để xem **Bước gợi ý** hoặc hỏi “Tôi nên học gì tiếp?”. Hướng dẫn dựa trên màn hình, thao tác đang mở và bước Luyện 5 phút thật. Có thể ưu tiên bài đang dở, câu và thẻ đến hạn, hoặc đoạn nghe chép cần ôn. Lời khuyên giúp chọn việc làm tiếp theo, không chấm trình độ từ chuỗi ngày hay số bản ghi.

Bạn cũng có thể hỏi “Phương pháp học tiếng Anh cho người mất gốc?” hoặc “Tôi có 15 phút mỗi ngày, luyện nghe thế nào?”. Nếu chưa bật Groq, dịch vụ trả về câu trống, gặp lỗi hoặc chờ quá 10 giây, trợ lý dùng bài tập có sẵn trên máy. Câu hỏi về thao tác và bước tiếp theo vẫn dựa trên màn hình đang mở.

Khi bật Groq và chủ động gửi, trợ lý gửi câu hỏi, tối đa bốn tin gần nhất và một bản tóm tắt giới hạn của giao diện. Bỏ chọn **Dùng thống kê học và lịch ôn để cá nhân hóa** để không gửi các số liệu học, đồng thời xóa đoạn hội thoại đang giữ trên thiết bị trong phiên. Không tự gửi bản ghi, transcript, tệp, hồ sơ phỏng vấn, địa chỉ các tệp hay API key. Không có Groq hoặc khi Groq lỗi, trợ lý đưa gợi ý từ quy tắc trên thiết bị và sổ tay Speakly.

## Ngôn ngữ giao diện

Speakly mặc định dùng tiếng Việt. Chọn **English** trong danh sách **Ngôn ngữ giao diện** ở đầu trang để đổi menu, tiêu đề, các nút và hướng dẫn có bản dịch. Lựa chọn được nhớ trên trình duyệt này và không đổi bài đang mở. Lời bài hát, hội thoại, phụ đề, nghĩa tiếng Việt, dữ liệu người học và nội dung dịch vụ AI trả về không tự dịch. Một chuỗi giao diện chưa có bản dịch sẽ hiện tiếng Việt.

Khi thêm nhãn giao diện, gọi `useUiText()` trong thành phần React và thêm bản dịch tương ứng vào `src/ui-en.json`. Với câu chứa số liệu hoặc tên, dùng biến đặt tên như `{count}` để câu tiếng Anh có thể đổi thứ tự từ. Không đưa học liệu hay dữ liệu riêng vào từ điển này.

## Cách luyện

1. Chọn chủ đề trong **Luyện nói**. Bấm **Nghe mẫu**, thay đổi tốc độ hoặc chạm từng từ trong câu tiếng Anh để nghe riêng.
2. Bấm micrô, cho phép truy cập, đọc câu rồi bấm dừng. Mỗi bản ghi thông thường dài tối đa 45 giây. Riêng phỏng vấn và luyện đọc cho phép 90 giây. Bấm **Nghe lại** để tự đối chiếu.
3. Tùy chọn **Cài đặt AI**. Nhập key trong ứng dụng. Sau khi ghi âm, bấm nút nhận xét để gửi yêu cầu. Chọn **Ghi lại** để thử sửa lỗi.
4. Trong **Hội thoại**, trả lời bằng giọng nói hoặc nhập câu. Sau khi nhận góp ý, chọn **Lượt tiếp** để xem câu hỏi nối tiếp. Mỗi tình huống có bốn lượt. Khi không dùng AI, ứng dụng dùng kịch bản có sẵn.
5. **Tiến độ** đếm lượt ghi âm có tín hiệu âm thanh và số câu đã ghi âm. Các con số này không đánh giá độ chính xác. Chọn một chủ đề để luyện tiếp từ câu đầu chưa ghi âm.

## Luyện IPA

Vào **Luyện nói → Luyện IPA** ngay cạnh tiêu đề. Chọn một cặp âm, bấm từng từ để nghe mẫu và đọc hướng dẫn đặt lưỡi, môi, độ rung ở cổ. Ví dụ, với /ɪ/ và /i/, thử **ship / sheep** rồi chuyển sang **sit / seat** và **fit / feet**. Bấm **Nghe từ bí mật** và chọn từ vừa nghe. Điểm **Nghe đúng** chỉ tính câu đã trả lời trong cặp âm đang luyện, không phải điểm phát âm.

Trong **Nói theo**, chọn từ cần tập, ghi tối đa 6 giây rồi bấm **Nghe mẫu rồi nghe mình**. Có thể luyện nói ngay cả khi chưa làm bài nghe. Bản thu mới thay bản cũ khi ghi thành công, chỉ nằm trong bộ nhớ của tab, không gửi cho AI và được bỏ khi đổi cặp từ hoặc đóng. Tính năng này không thay thế Pronunciada trong phần Luyện đọc.

Bộ luyện theo giọng Mỹ phổ thông (General American) có **24 cặp âm, 72 cặp từ**, không phải toàn bộ bảng IPA. 37 âm đích gồm các nguyên âm /ɪ i ɛ æ ʊ u ʌ ɑ ɝ/, nguyên âm đôi /eɪ aɪ oʊ aʊ ɔɪ/ và phụ âm /θ s ð d ʃ z tʃ dʒ f v p b t k ɡ l ɹ n ŋ m w j h/. Phiên âm được đối chiếu với [CMU US English Dictionary](https://github.com/cmusphinx/cmudict). Không cần khóa API. Speakly dùng bản thu có sẵn cho **get / gate**, **two / do**, **my / by** và dùng cùng một giọng Anh Mỹ cài trên thiết bị cho hai từ trong các cặp còn lại.

## Khi trình duyệt không cho ghi âm

Mở đường dẫn HTTPS trong tab Safari hoặc Chrome riêng. Bấm **Ghi âm** rồi cho phép truy cập micrô. Nếu đã từ chối, mở cài đặt quyền của trang bên cạnh thanh địa chỉ. Trên iPhone, kiểm tra cả quyền micrô trong Cài đặt iOS. Sau khi cấp quyền, chọn **Thử lại micrô**. Nếu trang nằm trong khung không cho thu âm, chọn **Mở ở tab riêng**. Ứng dụng không thể tự cấp quyền.

Bạn cũng có thể thu âm bằng ứng dụng khác rồi bấm **Dùng tệp ghi âm**. Chọn tệp mà trình duyệt giải mã được như MP3, WAV hoặc M4A, tối đa 20 MB. Giới hạn thời lượng như khi ghi trực tiếp. Tệp được giải mã trên thiết bị. Chọn **Kiểm tra từ đã đọc** để gửi bản thu đến Gemini Transcribe 1 hoặc tự nghe lại. Tùy chọn Live chỉ áp dụng khi dùng micrô.

## Lộ trình từ tài liệu riêng

Mở **Kho bài nói** (`/#kho-bai-noi`) để lọc bài theo chủ đề, trình độ, bản thu và tiến độ. Bấm **Hỏi tôi một câu** để chọn ngẫu nhiên, ưu tiên bài chưa học. Bài có bản thu hỗ trợ **Nghe chép**, so sánh từng từ và lưu các lỗi thành thẻ. Bạn cũng có thể mở **Luyện đọc → Tài liệu của tôi** (`/#tai-lieu`). **Nghe nhại** dùng bản thu gốc nếu có hoặc đọc mẫu. **Tự trả lời** dùng câu hỏi mới để bạn vận dụng cụm từ trong chuyện của mình. Có thể lưu cụm từ thành flashcard. Chọn **Hoàn tất bài** để đánh dấu tiến độ trên thiết bị.

Có sẵn 24 bài luyện tự soạn: công việc, đời sống, đi lại và học tập. Trong **Kho bài nói**, lọc theo A1–B2, mở **Nghe nhại** để nghe đoạn mẫu hoặc **Tự trả lời** để nói theo ý mình. Mở phần gợi ý để xem nghĩa câu hỏi và vài từ mở đầu, không cần bật AI. **Nạp gói bài học JSON** để dùng bộ riêng trong màn hình này. Khi đổi tab hoặc tải lại, cần nạp lại tệp thủ công nếu không có máy chủ cá nhân. Muốn tự nạp trên máy cá nhân, lưu gói riêng ở `scratch/Speakly-study.json` trước khi chạy `npm run local`. Các đường dẫn Drive trong gói chỉ mở khi bạn bấm. Nghe bản thu của gói không cần AI. Nếu yêu cầu nhận xét, dịch vụ nhận cả câu mục tiêu và dữ liệu trả lời liên quan. Không đưa gói bài riêng vào mã nguồn.

## Flashcard và lỗi cần ôn

Mở **Flashcard** (`/#flashcard`). Thử bộ 28 thẻ **Giao tiếp cơ bản** hoặc tạo bộ **Thẻ của tôi**. Bấm **Thêm thẻ** để nhập tiếng Anh, nghĩa tiếng Việt, câu ví dụ và nguồn. Trong **Luyện nói**, **Hội thoại** hoặc **Theo phim**, chọn **Tạo flashcard** ngay dưới câu. Nếu chỉ chọn một từ hoặc một cụm, hãy điền nghĩa phù hợp với ngữ cảnh.

- **Lật thẻ** để tự kiểm tra hoặc **Gõ đáp án** để so văn bản. Nút đổi chiều chuyển Anh → Việt và Việt → Anh. Khi gõ, ứng dụng bỏ qua hoa thường và dấu câu, vẫn phân biệt dấu tiếng Việt. Câu đồng nghĩa có thể bị báo khác mẫu, bạn tự chọn lịch ôn sau khi xem đáp án.
- **Học lại** hẹn 10 phút, **Nhớ rồi** bắt đầu sau 1 ngày, **Rất dễ** sau 3 ngày. Hai lựa chọn sau tăng khoảng cách lần lượt gấp 2 và 3, tối đa 120 ngày. Thẻ cá nhân và thẻ mẫu có lịch riêng.
- Chọn **Thư viện** trong tab Flashcard để tìm, sửa hoặc xóa thẻ cá nhân. Trước khi chuyển máy hoặc xóa dữ liệu, mở **Sao lưu và nhập thẻ → Tải bản sao**. Tệp JSON chứa thẻ cá nhân và lịch ôn, có thể chứa nội dung bạn đã lưu từ bài riêng. **Nhập bản sao** gộp thẻ mới, giữ nguyên thẻ trùng cùng lịch cũ. Không có đồng bộ tự động.
- Trong **Nghe chép**, chọn **Gợi ý điền từ** để hiện một phần phụ đề. **Ôn lỗi nghe chép** lưu mã đoạn và vị trí từ sai của tối đa 12 bài. Cần mở lại nguồn tương ứng để luyện đoạn tự nhập. Gõ đúng cả đoạn để bỏ khỏi danh sách. Sau khi chấm hoặc kiểm tra lời nói, mở **Lưu từ cần luyện vào flashcard** để lưu một từ thiếu hoặc khác mẫu với câu ví dụ.

## Luyện đọc và kiểm tra lời nói

1. Vào **Luyện đọc** (`/#luyen-doc`), chọn một trong 16 bài A1–B2 hoặc dán tối đa 1.300 ký tự tiếng Anh vào **Văn bản riêng → Dùng đoạn này**. Chọn cả đoạn hoặc từng câu, tốc độ và giọng đọc. Ở chế độ **Cả đoạn**, thử trả lời câu hỏi **Tự kiểm tra sau khi đọc** trước khi mở câu mẫu, cụm từ và đề kể lại. Phần này chỉ dùng với bài có sẵn, không tự thêm vào đoạn bạn dán.
2. Bấm **Nghe mẫu**, ghi âm tối đa 90 giây rồi chọn **Nghe mẫu rồi nghe mình**. Các bài có sẵn có bản đọc cả đoạn và từng câu. Đoạn tự nhập có thể dùng giọng tiếng Anh của thiết bị.
3. Sau khi cấu hình Gemini, chọn **Kiểm tra từ đã đọc** hoặc **Chép lời với Gemini**. Gemini Transcribe 1 nhận âm thanh của bản ghi. Muốn thấy lời khi đang nói, bật **Chép trực tiếp · Live 1** trước khi ghi. Khi bật, ứng dụng truyền âm thanh micrô đến Google ngay trong lúc ghi qua phiên tạm thời. Kết quả tạm có thể thay đổi. Muốn có mốc từ sau khi dùng Live, chọn **Chép lại với mốc từng từ**.
4. Hai mô hình chép lời không nhận câu mẫu. Trình duyệt so sánh sau khi nhận bản chép bằng công thức trong mục Nghe chép. Khi có mốc thời gian, mở **Nghe lại từng từ bạn nói**. Nếu có ít nhất 5 từ và hơn một giây lời nói, ứng dụng ước lượng từ/phút và số khoảng nghỉ từ 0,8 giây. Điểm khớp cao vẫn có thể đi kèm lỗi ngữ điệu hoặc trọng âm.
5. **Nhận xét với Gemini** có thể gọi chép lời trước khi gửi bản ghi và ngữ cảnh để góp ý, tức hai lần gọi riêng. Nếu có bản chép rồi thì dùng lại. Gợi ý phát âm có thể sai, nhất là khi có nhạc hoặc tiếng ồn.
6. Khi có cả hai dịch vụ đã xác nhận, bật một lần tại **Cài đặt AI → Tự chuyển bản ghi sang Groq khi Gemini lỗi → Lưu cài đặt**. Tùy chọn này mặc định tắt. Chỉ khi lưu và đọc lại được lựa chọn trên trình duyệt, ứng dụng mới tự chuyển bản ghi. Tắt ở một tab sẽ dừng các lần thử đang chờ trong các tab khác. Sau khi bấm **Nhận xét với Gemini hoặc Groq**, nếu gặp lỗi tạm thời hoặc Google không hỗ trợ khu vực, Speakly chuyển từ Gemini sang Groq, chờ ít nhất 5 giây nếu Groq lỗi rồi thử Groq thêm một lần, cuối cùng thử Gemini một lần. Mỗi lượt chỉ làm phần chưa xong: chép lời nếu cần rồi nhận xét. Groq Whisper chỉ nhận bản thu của bạn, không nhận âm thanh mẫu. Khi đã có bản chép và chỉ cần thử lại phần nhận xét, các lần dự phòng chỉ gửi văn bản cùng ngữ cảnh, không chấm phát âm.
7. Chọn **Hủy nhận xét** để dừng hoặc tắt dự phòng bản ghi ở **Cài đặt AI**. Nếu chọn **Dùng Groq mặc định khi nhận xét bản ghi**, nút chép lời và nhận xét sẽ chỉ gọi Groq. Thao tác chép lời riêng, Gemini Live và giọng đọc không đổi. Bản thu vẫn ở màn hình hiện tại; tải WAV trước khi rời đi.

## Bài luyện nâng cao

Tab **Nâng cao** (`/#nang-cao`) tách khỏi luồng **Hôm nay** mặc định. Chọn dạng bài theo kỹ năng muốn cải thiện:

- **Nghe chép chỗ hay hụt** để khoanh đúng từ hoặc cụm không nghe ra.
- **Nghe ý chính và chi tiết** để nghe theo mục tiêu, rồi thử một đoạn khác.
- **Nghe phân biệt âm** để đối chiếu các từ gần giống rồi nghe hoặc nói với cặp mới.
- **Nhắc theo cụm và nhại đuổi** để tập cách ngắt, nhấn và giữ nhịp.
- **Kể lại 4–3–2** để nói cùng một chuyện nhiều lượt, rồi chuyển sang chủ đề khác.
- **Đóng vai có thông tin thiếu** để hỏi, đề xuất và xác nhận thỏa thuận.

Không cần API key. Các bài có ghi âm để người học tự đối chiếu, không tải bản ghi lên hay quy đổi thành điểm phát âm. Với bài dùng giọng đọc của thiết bị, khả năng phát phụ thuộc giọng tiếng Anh mà trình duyệt đã cài.

## Tạo bài luyện với AI

Mở **Tạo bài luyện với AI** ở đầu trang, chọn dạng bài và trình độ CEFR rồi mô tả chủ đề. Bạn có thể luyện nói, đọc hiểu, viết, ngữ pháp, phát âm, từ vựng, trắc nghiệm, nghe chép, hoặc tạo bài hát luyện tập. Nút mở trình tạo hội thoại dùng lại công cụ hội thoại có sẵn. AI chỉ nhận yêu cầu văn bản khi bạn bấm tạo. Bài lưu trong **Bài của tôi** của trình duyệt này và không đồng bộ qua thiết bị.

- **Luyện nghe và nói theo chủ đề** tạo 1–50 mục riêng biệt, chẳng hạn tên động vật hoặc thành ngữ. Mỗi mục có một câu mẫu, nghĩa tiếng Việt và bản dịch. Có thể nghe trước rồi hiện câu và nói theo; luồng này không tự chấm phát âm.
- **Trợ lý** nhận các yêu cầu như “Tạo 12 thành ngữ về làm việc nhóm, B1” và mở bản nháp đã điền. Kiểm tra rồi bấm **Tạo bài**; không gửi yêu cầu tạo bài khi mới mở bản nháp.
- Nghe chép dùng giọng đọc tiếng Anh của trình duyệt, mở đáp án khi bấm kiểm tra hoặc xem, và chỉ ra từ sai, thiếu hoặc thừa.
- Bài hát gồm lời mới, nghĩa tiếng Việt, bài điền từ và nhạc đệm tạo trên thiết bị. Không có giọng hát; nút đọc lời dùng giọng nói của trình duyệt. Không gọi dịch vụ tạo nhạc tính phí.

## Nhập vai và trợ lý

- **Hội thoại → Tạo hội thoại với AI**: mô tả tình huống và vai bạn muốn luyện, chẳng hạn phỏng vấn xin việc hoặc dời lịch họp với đồng nghiệp. Chọn trình độ A1–C2 và 3–5 lượt. Mỗi lượt có lời của đối phương, một cách đáp mẫu và bản dịch tiếng Việt. Nút ví dụ chỉ điền mô tả. Khi bấm tạo, Gemini nhận mô tả và các lựa chọn, Groq có thể nhận cùng văn bản nếu bạn bật dự phòng. Không nhập thông tin riêng tư.
- Kiểm tra bản xem trước, chọn **Sửa yêu cầu**, **Luyện không lưu** hoặc **Lưu hội thoại**. Bài đã lưu ở **Hội thoại → Hội thoại của tôi**, chỉ trong trình duyệt này, không nằm trong bản sao lưu tiến độ hay đồng bộ TiDB. Có thể xóa từng bài. Khi luyện, mở **Dịch và gợi ý** để xem mẫu hoặc thử trả lời theo ý mình. Thứ tự kịch bản giữ nguyên kể cả khi bạn xin nhận xét AI.
- **Hội thoại → Nhập vai theo mục tiêu** có quán cà phê, đổi chuyến bay, báo tiến độ và tình huống tự đặt. Chọn 3–5 lượt, nói hoặc gõ. Nhờ AI nhận xét để câu tiếp theo phản hồi theo nội dung bạn nói. Nếu không gọi AI, câu tiếp theo theo kịch bản. Xem tổng kết trước khi rời trang.
- Mở nút **Trợ lý** ở góc dưới bên phải. Nút định vị cuộn tới và làm nổi bật một điều khiển trong màn hình hiện tại. Khi chưa cấu hình Groq, trợ lý tra sổ tay trên máy. Khi đã xác nhận Groq, chỉ khi gửi câu hỏi thì Qwen 3.8 27B nhận hướng dẫn học hoặc sổ tay thao tác, câu hỏi và tối đa 4 tin nhắn liên quan. Chỉ gửi tên màn hình và trạng thái đã lọc khi câu hỏi cần đến chúng. Trợ lý không tự đọc bài viết, bản ghi hay tệp key của bạn. Đừng dán dữ liệu nhạy cảm vào chat. Nếu hết hạn mức sẽ dùng sổ tay. Có thể xóa hội thoại bằng biểu tượng thùng rác.

## Cấu hình cá nhân

Vào **Cài đặt AI → Giọng đọc · Gemini và Groq · Nạp / tải .env**. Có thể nhập từng key hoặc **Nạp .env** theo mẫu `.env.example`. Chọn giọng, kiểm tra từng tài khoản đang ở gói miễn phí chưa bật thanh toán, xác nhận rồi bấm **Dùng cấu hình này**. Tính năng **Tải .env** xuất key Gemini, Groq và lựa chọn key Orpheus dưới dạng văn bản không mã hóa. Không commit, chia sẻ hoặc đưa tệp này vào thư mục web công khai.

Muốn tự nạp cấu hình trên máy cá nhân, đặt `.env` cạnh `package.json`, chạy `npm ci` rồi `npm run local`. Mở http://127.0.0.1:4174 để dùng ngay các key từ tệp. Chỉ đặt key thuộc dự án miễn phí chưa bật thanh toán vào tệp này. Chỉ dùng trên máy tin cậy. Chế độ này đọc tệp qua một đường dẫn riêng trên loopback. Bản HTML và bản triển khai tĩnh không tự đọc tệp máy chủ.

Trong bản xem trước Cloud dành riêng cho chủ môi trường, `personal.js` nạp cấu hình và chuyển yêu cầu tới các mô hình được phép. Key thật từ .env nằm trên máy chủ. Bản xem trước không cho xuất các key máy chủ qua giao diện. Các key tự nhập hoặc tải lên trên trình duyệt vẫn gửi trực tiếp đến nhà cung cấp. Mở **Cài đặt AI** để xem trạng thái hoặc **Tắt AI trong phiên**. Lựa chọn tắt AI được giữ qua các lần tải lại cùng tab. Vào Cài đặt AI để bật lại cấu hình máy chủ. Không bật máy chủ này trên Internet công cộng. Máy chủ dựa vào xác thực của Cloud và không triển khai hệ thống đăng nhập riêng.

- Giọng AI gửi văn bản cần đọc tới Gemini 3.8 Flash-Lite TTS hoặc Groq Orpheus. Khi bật tự đọc trong phỏng vấn, việc chuyển sang câu mới cũng có thể gửi văn bản. Orpheus cần tổ chức chấp thuận điều khoản. Để cố định key cho riêng Orpheus, chọn **Key dùng cho Orpheus** hoặc đặt `GROQ_TTS_KEY_INDEX` theo số thứ tự key. Đoạn dài được chia thành nhiều yêu cầu tối đa 200 ký tự cho Orpheus. Âm thanh được lưu tạm trong phiên.
- Các yêu cầu thay phiên dùng key theo từng mô hình. Khi gặp 429, cả nhóm chờ theo chỉ dẫn dịch vụ hoặc mặc định 60 giây. Hạn mức ngày có thể cần chờ lâu hơn. Chỉ bật tùy chọn thử thêm một key khi thật sự dùng dự án Gemini hoặc tổ chức Groq độc lập. Thêm key cùng dự án không tăng hạn mức.
- Đọc [tổng hợp nghiên cứu](RESEARCH.md) để xem nguồn tham khảo, lựa chọn mô hình và hạn mức.

- **Cài đặt AI → OpenAI-compatible**: chọn sẵn địa chỉ của một nhà cung cấp hoặc nhập Base URL HTTPS, tên model và key riêng. Chỉ dùng một API mà bạn tin cậy, cho phép gọi từ trình duyệt (CORS), và đã kiểm tra giá. Có thể bấm **Kiểm tra kết nối** để gửi một câu mẫu. Khóa chỉ ở trong phiên và chỉ gửi tới địa chỉ bạn chọn. Chế độ này dùng cho văn bản; không gửi bản ghi, không tự chuyển sang nhà cung cấp khác và không hỗ trợ key OpenAI tiêu chuẩn dùng trực tiếp trong trình duyệt ([hướng dẫn bảo vệ key](https://help.openai.com/en/articles/5112595-best-practices-for-api-key-safety)).

## Luyện phỏng vấn

Mở **Phỏng vấn** hoặc `/#phong-van`. Có 24 câu chính chia đều cho phỏng vấn tổng quát, kỹ sư phần mềm, quản lý sản phẩm và kinh doanh. Chọn bộ câu hỏi, số câu chính (3 hoặc 6) và mức kinh nghiệm. Bộ 3 câu sử dụng ba câu đầu trong bộ 6 câu. Mặc định sử dụng bộ câu hỏi soạn sẵn. Muốn thay toàn bộ câu hỏi, nhập **Công việc hiện tại**, **Vị trí ứng tuyển** và **Bạn muốn phỏng vấn như thế nào?** ở mục **Bối cảnh phỏng vấn**. Có thể bổ sung JD. Ví dụ, bạn muốn luyện vòng HR trong 15 phút, người hỏi thân thiện, đào sâu cách xử lý xung đột. Bấm **Tạo câu hỏi với Gemini** để tạo bộ 3 hoặc 6 câu. Sửa bối cảnh sẽ trở về bộ có sẵn cho đến khi bạn yêu cầu tạo lại.

- Bấm **Nghe câu hỏi**, thử trả lời bằng giọng nói hoặc nhập văn bản. **Dịch & gợi ý** hiển thị bản dịch, cách tiếp cận và ví dụ tiếng Anh. Có thể ghi âm, nghe lại, trả lời và xem tổng kết khi chưa có key.
- Trong **Cá nhân hóa với AI**, chỉ ghi các yêu cầu quan trọng, bỏ thông tin định danh. Khi có key Gemini, bạn có thể chọn model riêng cho buổi phỏng vấn. Ứng dụng ưu tiên Gemini 4 Hydrogen nếu khả dụng. Bối cảnh được gửi khi bấm tạo câu hỏi hoặc xin nhận xét. Chỉ bật lưu hồ sơ phỏng vấn trên thiết bị riêng. Bạn có thể xóa hồ sơ trong phần thiết lập. Có thể tắt tự đọc câu hỏi tiếp theo. Với Gemini, nhận xét phát âm cần có bản ghi.
- AI góp ý về nội dung, cách dùng từ, gợi ý diễn đạt và có thể đặt một câu hỏi nối tiếp theo câu trả lời. Speakly chỉ hiện các mục có nội dung. Nếu không có góp ý về cách dùng từ, các nhận xét khác vẫn được tính vào tổng kết. Với câu hỏi hành vi, thử trình bày theo STAR gồm bối cảnh, nhiệm vụ, hành động và kết quả. Khi xin nhận xét ở câu hỏi nối tiếp, câu hỏi gốc và phần trả lời tương ứng giúp AI hiểu bối cảnh.
- Cuối buổi, bấm **Tải ghi chú** để lưu bản tổng kết dạng văn bản. Lời đáp chỉ ở bộ nhớ trang. Hồ sơ được lưu khi bạn chọn lưu trên thiết bị. Ứng dụng không chép lời tự động khi luyện ngoại tuyến. Tệp tải về do bạn quản lý và có thể chứa dữ liệu cá nhân.

## Ôn tập theo lịch

Chọn **Lưu câu** trong **Luyện nói**, rồi vào **Ôn tập** (`/#on-tap`). Thử nói trước khi mở đáp án, nghe mẫu, so sánh phiên âm và tự đánh giá. Lần đầu, **Khó** hẹn lại sau 10 phút, **Vừa** sau một ngày và **Dễ** sau ba ngày. Các lần tiếp theo có thể tăng khoảng cách đến tối đa 180 ngày. Lịch này dành cho 176 câu trong giáo trình. Lịch lưu trong localStorage theo trình duyệt và địa chỉ trang.

## AI và chi phí

- [Gemini](https://aistudio.google.com/app/apikey) nhận WAV hoặc văn bản. Chỉ sử dụng key của dự án **Free Tier chưa bật thanh toán**. Ứng dụng giới hạn các lựa chọn trong `src/gemini.js` nhưng không thể xác minh gói cước của dự án. Xem [bảng giá](https://ai.google.dev/gemini-api/docs/pricing) trước khi dùng. Mô hình và hạn mức có thể thay đổi. Nhận xét phát âm là gợi ý để thử lại, có thể sai và không phải phép đo âm vị chuẩn hóa.
- [OpenRouter](https://openrouter.ai/settings/keys) chỉ gọi [openrouter/free](https://openrouter.ai/openrouter/free) để sửa câu và chọn từ. Với bản ghi, nhập lại lời vừa nói hoặc dùng chức năng đọc chính tả của bàn phím. Speakly không gửi âm thanh đến OpenRouter.
- Không tự động chuyển sang mô hình tính phí. Có thể tiếp tục luyện theo mẫu khi hết hạn mức.
- Khi bấm nhận xét, ứng dụng gửi dữ liệu đến dịch vụ đã chọn, gồm nội dung bài, câu trả lời, lịch sử liên quan trong hội thoại và bản ghi nếu dùng Gemini với micrô. Nhà cung cấp có thể xử lý hoặc lưu dữ liệu theo chính sách của họ. Không đưa thông tin nhạy cảm vào bài. Giọng thiết bị cũng có thể cần mạng.
- Key nhập tay chỉ ở trong bộ nhớ cho đến khi xóa hoặc tải lại. Tùy chọn nhớ chỉ lưu model và tên giọng. Nếu từng chọn lưu key ở bản cũ, bạn cần nhập lại key sau nâng cấp. Bản ghi được bỏ khi chuyển câu hoặc ghi lại. Tiến độ, tốc độ nghe và danh sách câu đã lưu dùng localStorage của trình duyệt. Không đồng bộ thiết bị.

### Kiểm tra Gemini

Đối chiếu [bảng giá](https://ai.google.dev/gemini-api/docs/pricing) ngày 14/12/2026, ứng dụng ưu tiên `gemini-3.5-flash-lite`, đồng thời hỗ trợ `gemini-3.6-flash`, `gemini-3.8-flash`, `gemini-3.1-flash-lite` và `gemini-4-hydrogen`. Các tên này được giới hạn bằng danh sách trong mã. Cần kiểm tra lại bảng giá khi cập nhật. Danh sách có thể khác tùy tài khoản và khu vực.

1. Mặc định, site chính dùng **Key máy chủ (khuyên dùng)** qua Render, nếu đã cấu hình. Trong **Cài đặt AI → Gemini → Nguồn key Gemini**, chọn **Key Gemini riêng** rồi nhập khóa của dự án chưa bật thanh toán và xác nhận. Key riêng chỉ ở trong phiên, gọi thẳng đến Google từ trình duyệt và không qua máy chủ Speakly/Render. Google vẫn áp dụng điều kiện của khu vực, model và quota. Chỉ dùng key chuyên dụng có giới hạn quyền trên trình duyệt đáng tin cậy; nếu từng gửi key trong tin nhắn hoặc đưa lên kho mã, hãy thu hồi và tạo key mới. Tải lại không giữ key riêng. Với site có cấu hình máy chủ, app sẽ trở về cấu hình mặc định.
2. **Kiểm tra model** gọi API danh sách của Google, giữ lại những model thuộc danh sách trên và hỗ trợ `generateContent`. **Thử model đã chọn** là bước tùy chọn, gửi câu mẫu ngắn bằng văn bản và tốn một lượt. Phản hồi thành công không đảm bảo còn đủ lượt để xử lý ghi âm hoặc video.
3. [Hạn mức Gemini](https://aistudio.google.com/docs/rate-limits) tính theo dự án. Có giới hạn yêu cầu mỗi phút, token đầu vào mỗi phút và yêu cầu mỗi ngày. Xem số liệu thực trong Google AI Studio. Bộ đếm trong app chỉ tính lần gửi yêu cầu tạo nội dung từ trang hiện tại, gồm cả lượt thử. Khi gặp 429, Speakly tạm ngưng các yêu cầu bị giới hạn theo thời gian Google trả về, mặc định 60 giây. Bạn có thể tiếp tục dùng bài mẫu.
4. Khi **nhận xét văn bản**, **tạo câu hỏi** hoặc **tạo hội thoại**, nếu Gemini bận (503) hoặc Google xác nhận giới hạn riêng theo model (429), Speakly có thể thử model Free Tier khác. Nếu Hydrogen bận, ưu tiên 3.5 Flash-Lite. Với giới hạn theo dự án, chỉ đổi key nếu đã xác nhận dự án độc lập. Hạn chờ dùng chung cho nhận xét, câu hỏi, phụ đề và thử model. Không đổi model khi thử model hoặc tạo phụ đề.
   - Nếu đã cấu hình cả hai dịch vụ, nút **Nhận xét với Gemini hoặc Groq** cùng các nút tạo câu hỏi và hội thoại cho phép chuyển sang Qwen trên Groq khi các lượt thử Gemini không còn khả dụng (429/503). Groq chỉ nhận **văn bản** gồm mô tả hội thoại, nội dung bài, ngữ cảnh liên quan (kể cả hồ sơ phỏng vấn), câu trả lời hoặc bản chép lời. Groq không chấm phát âm từ văn bản. Cài đặt dự phòng văn bản độc lập với **Tự chuyển bản ghi sang Groq** ở phần trên. Để chỉ dùng Gemini, tắt cả hai và không chọn Groq làm mặc định cho bản ghi.
   - Với dự phòng văn bản: tối đa 2 lượt Gemini, tổng cộng tối đa 3 lượt tạo nội dung trong 45 giây. Với dự phòng bản ghi: tối đa 4 lượt theo thứ tự trên, mỗi bước chép lời tối đa 50 giây và nhận xét tối đa 45 giây. Khi dịch vụ yêu cầu chờ lâu hơn, ứng dụng tôn trọng thời gian chờ; nếu cần chờ hơn 2 phút, ứng dụng dừng thay vì hẹn gửi lại bản thu. Không xoay qua dịch vụ khác khi relay bị giới hạn chung, sai cấu hình hay phản hồi sai định dạng. Không thay đổi model đã chọn. Tắt AI, xóa key hoặc thay cấu hình sẽ hủy yêu cầu đang chờ và chặn lượt thử tiếp theo; không thể thu hồi dữ liệu đã gửi.
5. Chỉ nhập key trên phiên bản đáng tin cậy. Trang gửi key Gemini qua header đến Google. Ai có quyền thay đổi mã của trang hoặc tiện ích trình duyệt có thể tiếp cận dữ liệu trong phiên. Không đưa key vào mã, biến Vite công khai, ảnh chụp hoặc báo lỗi.

## Sao lưu

Trong **Tiến độ**, bạn có thể xuất hoặc khôi phục dữ liệu học. Tệp sao lưu có thể chứa thẻ cá nhân và hồ sơ phỏng vấn nếu bạn chọn thêm hồ sơ. Cất tệp ở nơi riêng tư. Tệp không chứa cấu hình AI và phim trong IndexedDB.

## Chạy thử

Cần Node.js 22.12+ và npm. Không đưa API key vào mã nguồn.

```sh
npm ci
npm run dev
```

Mở http://localhost:3000 trên chính máy đó. Để truy cập micrô từ iPhone, dùng đường dẫn HTTPS trong Safari. Địa chỉ HTTP mạng nội bộ thường không được cấp quyền micrô.

```sh
npm run portable
npm start
```

Lệnh portable tạo thư mục dist và file Speakly.html chứa sẵn mã, phông chữ, hình và âm thanh. Có thể đưa dist lên máy chủ tĩnh HTTPS ở đường dẫn gốc. Trên máy tính, có thể mở Speakly.html bằng trình duyệt nếu chính sách thiết bị cho phép tệp cục bộ. Nếu trình duyệt chặn micrô hoặc API khi mở tệp, dùng localhost hoặc HTTPS. Chỉ chạy bản đã kiểm tra trên miền đáng tin cậy.

## Kiểm thử

```sh
npx playwright install chromium
npm run portable
PORTABLE=1 npm test
```

Nếu có Chromium hệ thống, đặt CHROME_BIN thành đường dẫn của chương trình. Bộ kiểm thử dùng micrô giả lập và phản hồi Gemini/Groq/OpenRouter mô phỏng, không cần key. Bài kiểm thử HTML nạp tệp dưới dạng tài liệu độc lập trên localhost và chặn các yêu cầu tài nguyên phụ.

## Nội dung

22 chủ đề · 176 câu · 104 câu hỏi hội thoại. Có 14 tình huống tự ứng biến ở **Luyện 5 phút**. Các chủ đề không kèm MP3 dùng giọng thiết bị hoặc giọng AI nếu đã được chọn. Có thêm 24 câu phỏng vấn và 119 từ riêng. 48 câu của 6 chủ đề đầu có audio mẫu giọng Mỹ được tổng hợp bằng Piper với giọng en_US-lessac-medium. Phiên âm là cách đọc tham khảo, có thể khác cách nối âm khi nói liền. Xem public/licenses.txt về nguồn tài nguyên và giấy phép thư viện.

## Luyện theo phim

Chọn tab **Theo phim** hoặc mở đường dẫn có đuôi `/#phim`. Có 78 câu từ tám phim. 14 câu lấy từ hai phim kinh điển [His Girl Friday (1940)](https://archive.org/details/HisGirlFriday) và [The Stranger (1946)](https://archive.org/details/TheStranger_0). Hai bản được Internet Archive đánh dấu thuộc phạm vi công cộng. Đây là âm thanh gốc được lọc nhẹ và cân âm lượng. Phụ đề mẫu được chép từ tiếng Anh, căn mốc bằng Whisper, Wav2Vec2 và chỉnh lại. Giọng phim cũ có thể có tạp âm và các âm nối nhau khó tách rời.

23 câu trích từ *Sintel* (2010), *Tears of Steel* (2012) và *Sprite Fright* (2021) của Blender Foundation. Có thêm 41 câu từ *Elephants Dream* (2006), *Cosmos Laundromat: First Cycle* (2015) và *Sita Sings the Blues* (2008). Các trích đoạn đã được chuyển sang MP3 đơn kênh, cân âm lượng và bổ sung bản dịch tiếng Việt cùng mốc từ ước lượng. Xem [nguồn và giấy phép](public/film-credits.txt) hoặc mở mục tương ứng trong **Thư viện**.

- Nhấn tên phim để chọn phim. Dùng danh sách **Lời thoại** để tìm câu và chọn đoạn.
- Chọn **Câu** để nghe trọn câu, **Cụm từ** rồi bấm từ đầu và cuối, hoặc **Từ** rồi bấm từ cần luyện. Có thể chạm trực tiếp vào từ khi đang ở chế độ câu.
- **Nghe thoại gốc** phát phần đã chọn. Nút hai mũi tên bật lặp, nút tải xuống xuất WAV. Đổi tốc độ chỉ tác động đến phát lại. Chọn **Chỉnh đoạn** để xem sóng âm và chỉnh điểm đầu, cuối bằng thanh kéo hoặc từng bước 0,05 giây. Việc chỉnh áp dụng cho lựa chọn hiện tại.
- Nhấn micrô để ghi âm rồi nghe lại. Nếu có Gemini, bạn có thể đánh dấu **Gửi kèm đoạn thoại gốc** trước khi yêu cầu nhận xét để AI đối chiếu hai đoạn âm thanh. Mặc định không gửi mẫu phim. Phụ đề được gửi khi yêu cầu nhận xét chỉ gồm phần đang luyện. OpenRouter chỉ xử lý văn bản. Lượt ghi âm theo phim được tính vào thống kê, tách riêng với 176 câu giáo trình.

### Nhập nội dung riêng

Chọn **Thêm phim** và chọn một tệp phim hoặc âm thanh bạn có quyền sử dụng, cùng phụ đề tiếng Anh SRT hoặc WebVTT (.vtt) UTF-8 tối đa 5 MB. Dùng cùng phiên bản phim. Ứng dụng ưu tiên đường tiếng có nhãn tiếng Anh và được trình duyệt hỗ trợ. Với phim dài nên dùng trình duyệt hỗ trợ WebCodecs, MP4 có AAC hoặc tệp âm thanh MP3. Không hỗ trợ luồng phát trực tuyến hoặc tệp bị khóa. Nếu không chọn lưu, tệp chỉ được đọc tại máy và bỏ khi thay tệp hoặc tải lại trang. Không cần key để tách, nghe, tải hoặc ghi âm.

- Có thể bật ghép các dòng liền nhau khi câu bị chia qua nhiều mốc. Trình đọc bỏ các chú thích trong ngoặc, các mốc sai hoặc dài hơn 60 giây.
- SRT thường chỉ có mốc cho từng dòng. Ứng dụng ước lượng theo độ dài từ rồi tìm khoảng có cường độ thấp gần điểm cắt. Mốc chèn giữa từ trong WebVTT được ưu tiên nếu có. Ví dụ `Would <00:00:01.300>you <00:00:01.520>mind?`.
- Nếu toàn bộ phụ đề đến sớm, tăng **Độ lệch** rồi nhấn **Áp dụng** để lấy tiếng muộn hơn. Giảm giá trị nếu phụ đề đến trễ. Tinh chỉnh riêng từng đoạn bằng **Chỉnh đoạn**. Cần nghe kiểm tra, nhất là khi nhân vật nói nhanh hoặc có nhạc nền.

### Thư viện cá nhân và nhập hàng loạt

- Trong **Thư viện** (`/#thu-vien`), chọn **Nhập hàng loạt**, sau đó chọn thư mục hoặc nhiều tệp. Ghép theo tên trong cùng thư mục, ưu tiên phụ đề `.en.srt`, `.eng.vtt` hoặc nhãn tiếng Anh tương đương, sau đó tới tệp phụ đề trùng tên. Khi không thể ghép duy nhất, ứng dụng báo để bạn rà soát. Ví dụ `Season 1/Episode 01.mp4` đi cùng `Season 1/Episode 01.en.srt`.
- Xem số cặp và dung lượng ước tính trước khi lưu. Khi nhập lại cùng thư mục, app nhận diện bản trùng qua đường dẫn tương đối, tên, kích thước và ngày sửa của cặp tệp nếu trình duyệt hỗ trợ Web Crypto. Thay đổi đường dẫn hoặc ngày sửa có thể tạo bản sao.
- Khi thêm từng phim hoặc link YouTube, bật **Lưu vào thư viện trên thiết bị** nếu cần dùng lần sau. Tệp cục bộ được sao chép nguyên tệp vào IndexedDB, kể cả phần hình. Với phim lớn, có thể dùng tệp chỉ có tiếng và phụ đề để tiết kiệm dung lượng. Với YouTube, trình duyệt lưu mã video, tên và lời thoại, vẫn cần mạng để phát.
- Tìm tên phim, từ hoặc cụm từ trên tất cả nguồn hoặc lọc theo một nguồn, rồi chọn một kết quả để mở đúng câu. Chỉ khi mở bài mới nạp tệp và mốc từ. Mở **Nghe chép** sau khi chọn phim riêng để sử dụng nguồn đó.
- Bản lưu phụ thuộc dung lượng, chính sách trình duyệt và địa chỉ trang. Không đồng bộ qua thiết bị. Trình duyệt có thể dọn dữ liệu. Giữ tệp gốc và dùng nút xóa để bỏ bản sao trên máy.

## Nghe chép chính tả

Mở tab **Nghe chép** hoặc đường dẫn `/#nghe-chep`. Chọn phim mẫu, nguồn vừa nhập hoặc cả tám phim mẫu. Có 24 đoạn hội thoại liên tục và 78 câu đơn. Sau khi chấm, bấm **Luyện nói** cạnh những câu có mốc tương ứng để chuyển sang luyện phát âm. Chế độ hội thoại với nguồn tự nhập lấy 2–4 câu phụ đề liền nhau trong tối đa 22 giây, không xác định người nói. Nếu phụ đề thưa, chọn **Một câu**.

1. Nhấn phát, điều chỉnh tốc độ, tua hoặc lặp lại theo nhu cầu. Đáp án chỉ xuất hiện sau khi chấm.
2. Gõ lời nghe được, chọn **Chấm điểm** hoặc nhấn Ctrl/Command + Enter. Sau khi xem kết quả, bạn có thể sửa bài hoặc đổi đoạn. Bài được xáo trộn và không lặp trong cùng vòng.
3. Điểm = 100 × (1 − số thao tác sửa tối thiểu / số từ của bản dài hơn), làm tròn đến phần trăm. Một lần thay, thêm hoặc xóa một từ tính là một thao tác. Ví dụ thiếu một từ trong câu 5 từ sẽ được 80%. Không phân biệt chữ hoa, dấu câu hay xuống dòng. Từ viết tắt và dạng đầy đủ có thể được tính khác nhau. Điểm đo độ khớp văn bản với phụ đề, không đánh giá ngữ nghĩa.
4. Tất cả phép so sánh chạy trong trình duyệt. Thiết bị lưu điểm và kiểu luyện của 20 lượt gần nhất cùng danh sách lỗi cần ôn. Bài đang gõ không được lưu qua lần tải lại trang hoặc đổi nguồn.

## Thêm link YouTube

Trong **Nghe chép**, **Thư viện** hoặc **Theo phim**, bấm **YouTube** và dán link video. Hoặc bấm **Thử bài TED · Sleep Is Your Superpower** để điền link mẫu. Bạn chỉ dùng một lượt khi bấm **Tạo bài với Gemini**. Nếu trình phát nhúng gặp sự cố, dùng nút mở YouTube tại mốc đã chọn. Hỗ trợ watch, youtu.be, shorts, live và embed của video đã có bản phát lại. Chỉ dùng video công khai cho phép nhúng. Nguồn mới thay thế tệp hoặc link đã nhập trong phiên. Chỉ phần video ID của link được dùng để tạo URL gửi đi. Mốc t trong link điền sẵn giây bắt đầu.

- **Tự tạo với Gemini** gửi URL công khai đến API Gemini khi bạn yêu cầu. Dùng key Free Tier của dự án chưa bật thanh toán. Mỗi yêu cầu lấy tối đa 120 giây kể từ mốc đã chọn. Thay mốc và tạo lại để học phần khác. Tính năng [hiểu video YouTube của Gemini](https://ai.google.dev/gemini-api/docs/video-understanding) phụ thuộc mô hình, khu vực và hạn mức. Phụ đề AI và mốc thời gian có thể sai.
- **Nhập phụ đề** không cần key. Dán bản chép lời tiếng Anh có mốc như `0:03 Hello there.` hoặc chọn SRT/VTT/TXT. Có thể để mốc và lời ở hai dòng riêng. Nếu không có mốc kết thúc, ứng dụng dùng thời gian của dòng kế tiếp và ước lượng dòng cuối dài 4 giây.
- Video được phát trực tuyến với [YouTube IFrame Player API](https://developers.google.com/youtube/iframe_api_reference). Trình duyệt kết nối trực tiếp đến YouTube. Hãy dùng HTTPS hoặc localhost, cho phép trình nhúng và tắt CC để tránh thấy đáp án khi nghe chép. Không tải hoặc xuất âm thanh YouTube thành WAV. Việc tua có thể sai lệch với từ ngắn. Không gửi đoạn âm thanh YouTube kèm bản ghi để so giọng.
- Khi không truy cập được YouTube, bạn vẫn có thể dùng phim mẫu hoặc nhập tệp phim có quyền sử dụng. Chỉ bài mẫu và tệp trên máy hỗ trợ nghe ngoại tuyến trong Speakly.html.

Bộ kiểm thử dùng trình phát YouTube và phản hồi Gemini giả lập. Kiểm thử phát phim mẫu, xử lý tệp trên máy và chấm điểm chạy trực tiếp trong Chromium.


## Chuẩn bị mở mã nguồn

Xem [hướng dẫn phát triển](CONTRIBUTING.md). Chủ dự án cần chọn giấy phép cho phần mã tự viết trước khi phát hành mã nguồn mở. Tài nguyên bên thứ ba có điều kiện riêng. Thư mục cá nhân và key API không thuộc gói mã nguồn.
