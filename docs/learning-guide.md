# Cách luyện với Speakly

Lần đầu mở Speakly, bạn vào ngay câu đầu của bài **Tại quán cà phê**. Bấm **Nghe mẫu**, **Ghi âm**, **Dừng ghi âm**, rồi **Nghe lại**. Bấm **Câu tiếp** để sang câu thứ hai. Chỉ khi bạn chọn ghi âm, trình duyệt mới có thể hỏi quyền dùng micrô.

Muốn đổi bài, chọn **Chọn chủ đề** trong **Hôm nay → Luyện nói**. Trên điện thoại, **Công cụ** chứa mục tạo bài với AI, YouTube và câu đã lưu. Có thể chỉnh tốc độ hoặc bấm từng từ trong câu để nghe riêng. Số lượt thu và chuỗi ngày trong **Tiến độ** đo hoạt động luyện, không đo độ chính xác.

## Buổi 5 phút, IPA và bài nâng cao

- **Luyện 5 phút** (`/#nam-phut`): **Nghe mẫu → Ghi âm và sửa → Tự trả lời → Hẹn ôn lại**. Chọn **Tiếp tục buổi 5 phút** để trở lại bước đang dở. Khi ôn bài đến hạn, thử nhớ câu trước khi mở bài mẫu.
- **Luyện IPA**: trong **Luyện nói**, chọn cặp âm, chuyển giữa **Nghe phân biệt** và **Nói theo**. Thử *ship/sheep*, *sit/seat* hoặc *fit/feet*. Bộ bài dùng cách đọc Anh Mỹ, đối chiếu [CMU US English Dictionary](https://github.com/cmusphinx/cmudict). Điểm nghe đúng là kết quả nhận biết âm. Phần nói cho ghi tối đa 6 giây, so sánh mẫu và bản thu; bản thu ở trên máy.
- **Nâng cao** (`/#nang-cao`): ba bài nghe (chép chỗ dễ sót, ý chính và chi tiết, phân biệt âm) và ba bài nói (nhắc theo cụm và shadowing, kể lại 4–3–2, hỏi để tìm thông tin còn thiếu). Không cần API key; nếu dùng giọng thiết bị, cần giọng tiếng Anh mà trình duyệt hỗ trợ.

## Nếu micrô bị chặn

Mở trang bằng HTTPS trong tab riêng và cho phép micrô trong cài đặt trang. Trên iPhone, kiểm tra thêm quyền của Safari trong Cài đặt iOS. Sau đó chọn **Thử lại micrô**. Speakly không thể tự cấp quyền.

Cũng có thể thu bằng ứng dụng khác rồi chọn **Dùng tệp ghi âm**. Dùng MP3, WAV hoặc M4A mà trình duyệt giải mã được, tối đa 20 MB. Giới hạn bản ghi thông thường là 45 giây; phỏng vấn và luyện đọc tối đa 90 giây. Tải WAV trước khi rời bài nếu muốn giữ bản thu.

## Luyện đọc, Kho bài nói và tài liệu riêng

- **Luyện đọc** (`/#luyen-doc`): chọn bài có sẵn hoặc dán tối đa 1.300 ký tự tiếng Anh vào **Văn bản riêng**, rồi bấm **Dùng đoạn này**. Chọn **Cả đoạn** hoặc **Từng câu**. Ở bài có sẵn, thử câu hỏi tự kiểm tra trước khi mở mẫu.
- **Kiểm tra phát âm trên máy** trong chế độ từng câu chỉ hỗ trợ câu có sẵn phù hợp. Pronunciada có thể tải tệp mô hình khi mở bài hỗ trợ; xử lý bản thu trên máy khi bạn bấm kiểm tra. Xem [phạm vi hỗ trợ, dung lượng và cách chuẩn bị mô hình](on-device-pronunciation.md). Đây là gợi ý luyện tập, không phải điểm phát âm.
- **Kho bài nói** (`/#kho-bai-noi`): lọc theo chủ đề, trình độ, bản thu gốc hoặc bài chưa học. **Chọn câu ngẫu nhiên** ưu tiên bài chưa học và mở ở chế độ **Tự trả lời**. Bài có bản thu hỗ trợ nghe nói theo và nghe chép.
- **Tài liệu của tôi** (`/#tai-lieu`): chọn bài từ gói riêng hoặc **Nạp gói bài học JSON**. Khi dùng bản web tĩnh, cần nạp lại tệp sau khi tải lại trang. Trên máy cá nhân tin cậy, đặt gói ở `scratch/Speakly-study.json` trước khi chạy `npm run local`. Liên kết Drive chỉ mở khi bấm. Xem [định dạng gói](../CONTRIBUTING.md#bài-luyện-từ-tài-liệu-cá-nhân) và đừng đưa tài liệu riêng vào kho mã.

## Hội thoại và phỏng vấn

- **Hội thoại**: nghe câu hỏi, nói hoặc chọn **Nhập câu trả lời**, xem câu mẫu và chọn **Lượt tiếp**. **Nhập vai theo mục tiêu** có tình huống mẫu (quán cà phê, đổi chuyến bay, báo tiến độ) hoặc kịch bản bạn tự đặt. Chọn 3–5 lượt và xem tổng kết trước khi rời bài. Không dùng AI thì luyện theo kịch bản có sẵn.
- **Phỏng vấn** (`/#phong-van`): chọn nhóm câu, kinh nghiệm và 3 hoặc 6 câu. Nghe, tự trả lời và mở **Dịch & gợi ý** khi cần. Với câu hỏi hành vi, thử trình bày theo STAR: bối cảnh, nhiệm vụ, hành động, kết quả. **Tải ghi chú** ở tổng kết trước khi rời trang. Tệp có thể chứa thông tin cá nhân.
- [Cài đặt AI](ai-and-privacy.md) có hướng dẫn tạo hội thoại hoặc câu hỏi phỏng vấn mới, và dữ liệu được gửi khi yêu cầu góp ý. Không cần thiết lập AI để luyện các bài mẫu.

## Ôn tập, flashcard và sao lưu

- Trong **Luyện nói**, bấm **Lưu câu** rồi mở **Ôn tập → Ôn câu đã lưu** (`/#on-tap`). Thử nói trước khi xem đáp án. Lần đầu, **Khó** hẹn sau 10 phút, **Vừa** sau một ngày, **Dễ** sau ba ngày. Lịch của câu và của thẻ tách riêng.
- **Flashcard** (`/#flashcard`): luyện thẻ có sẵn hoặc **Thêm thẻ**. Lật thẻ, đổi chiều hoặc **Gõ đáp án**. Khi gõ, hệ thống bỏ qua hoa thường và dấu câu, vẫn phân biệt dấu tiếng Việt. Tự đánh giá nếu câu đúng nghĩa khác mẫu. Lần đầu, **Học lại** hẹn 10 phút, **Nhớ rồi** một ngày và **Rất dễ** ba ngày. Sau khi chấm nghe chép hoặc so từ đã đọc, có thể tạo thẻ từ những từ cần luyện.
- **Sao lưu và nhập thẻ → Tải bản sao lưu**: lưu các thẻ và lịch ôn thành JSON. Nhập lại sẽ thêm thẻ mới, giữ thẻ trùng cùng lịch cũ.
- **Tiến độ → Sao lưu dữ liệu học** (`/#tien-do`): xuất hoặc khôi phục dữ liệu học. Tệp có thể chứa thẻ cá nhân và hồ sơ phỏng vấn nếu bạn chọn kèm hồ sơ. Cất riêng. Tệp không chứa khóa API, cài đặt AI hay phim trong IndexedDB. Sao lưu trước khi xóa dữ liệu trình duyệt hoặc đổi máy.
- **Lưu trên máy chủ Speakly** chỉ có trên bản được cấu hình và bạn chủ động bật. Khi khôi phục, chỉ những nhóm có trong bản lưu mới thay thế dữ liệu tương ứng trên trình duyệt. Tính năng này không sao lưu bản thu, hồ sơ, thẻ cá nhân hay phim. Xem [phạm vi lưu trên máy chủ](progress-db.md).

## Trợ lý và ngôn ngữ giao diện

Mở **Trợ lý Speakly** ở góc dưới bên phải. Hỏi cách dùng app, chẳng hạn “Buổi 5 phút có những bước nào?” hoặc “Tôi nên học gì tiếp?”. Nút định vị cuộn tới điều khiển phù hợp. Trợ lý dùng sổ tay trên máy nếu chưa bật AI; [xem cách Groq xử lý câu hỏi và dữ liệu tùy chọn](ai-and-privacy.md#trợ-lý-speakly).

Đổi **Ngôn ngữ giao diện** ở đầu trang. Lựa chọn được nhớ trong trình duyệt và không làm đổi bài đang mở. Lời thoại, phụ đề, nội dung riêng và phản hồi của dịch vụ AI không tự dịch.

Xem thêm: [luyện theo phim và nghe chép](films-and-dictation.md) · [về Speakly](../README.md).
