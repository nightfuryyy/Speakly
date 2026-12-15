# Những tính năng luyện tiếng Anh đã đưa vào Speakly

Ngày đối chiếu 13/12/2026. Mình dùng [bảng xếp hạng Giáo dục trên App Store Việt Nam](https://apps.apple.com/vn/iphone/charts/6017) để tìm các ứng dụng đang được tải nhiều trên iPhone. Trong bản kết quả tìm kiếm lúc khảo sát có Duolingo, 4You và ELSA Speak. Thứ hạng thay đổi theo thời điểm. Bảng này chỉ phản ánh một thị trường và nền tảng. Mình tham khảo thêm Quizlet cho flashcard và Speak cho nhập vai.

## Từ tính năng quảng bá đến bài tập cụ thể

| Nguồn | Tính năng hãng giới thiệu | Cách dùng trong Speakly |
|---|---|---|
| [Quizlet Study Modes](https://quizlet.com/features/study-modes) và [Spaced Repetition](https://quizlet.com/features/spaced-repetition) | Lật thẻ, tự nhớ đáp án, ôn giãn cách | Vào **Flashcard**, chọn chiều Việt → Anh và **Gõ đáp án**. Lật để nghe, xem câu ví dụ và tự chọn thời điểm ôn lại. |
| [Duolingo Practice](https://blog.duolingo.com/guide-to-duolingo-practice-hub/) | Làm lại lỗi cũ, tập nghe và nói riêng | Vào **Nghe chép → Ôn lỗi nghe chép**. Làm lại nguyên đoạn. Khi gõ đúng, đoạn đó rời danh sách. Có thể lưu riêng từ bị thiếu hoặc sai vào flashcard. |
| [4You](https://apps.apple.com/vn/app/4you-learn-language-via-video/id6757380843) | Học qua video, nhại lời thoại, nghe chép và điền từ | Mở phim hoặc YouTube. Chọn một câu, cụm từ hoặc từ để nghe lặp và nhại lại. **Gợi ý điền từ** hé lộ một phần phụ đề khi nghe chép. Bạn vẫn nhập cả đoạn để chấm. |
| [ELSA Speak](https://elsaspeak.com/en) | Góp ý giọng nói và luyện tình huống công việc | Ghi âm, bấm **Kiểm tra từ đã đọc**, nghe lại từ mình nói rồi so với mẫu. Trong **Phỏng vấn**, tập theo vị trí và yêu cầu tuyển dụng, nhận góp ý và trả lời câu hỏi tiếp nối. |
| [Speak Free Talk](https://help.speak.com/en/articles/13182402-free-talk-immersive-roleplay) và [thiết kế bài học của Speak](https://www.speak.com/blog/how-speak-reinvents-language-learning) | Nhập vai theo tình huống và mục tiêu | Vào **Hội thoại → Nhập vai theo mục tiêu**. Chọn tình huống hoặc tự đặt vai. Luyện 3–5 lượt bằng giọng nói hoặc bàn phím, xem lại từng câu trả lời ở cuối buổi. |

Mình ưu tiên những tính năng giúp người học dùng lại chính lỗi của mình và có thể luyện khi hết hạn mức AI. Chẳng hạn, sau khi nghe nhầm “black tea” thành “green tea”, bạn có thể lưu “black” cùng câu gốc. Đến lượt ôn, hãy tự nhớ từ tiếng Anh từ nghĩa tiếng Việt rồi nghe lại và đọc cả câu.

Các liên kết trên mô tả sản phẩm theo công bố của từng hãng. Speakly dùng nội dung, giao diện và quy tắc ôn riêng. Chưa có thử nghiệm so sánh kết quả học giữa các ứng dụng. Nhập vai diễn ra theo lượt. Khả năng máy nhận ra từ là một tín hiệu về độ dễ hiểu. Máy có thể đoán từ dựa vào ngữ cảnh và bỏ qua lỗi âm cuối, trọng âm hoặc ngữ điệu.

## Lý do chọn mô hình

- **Trợ lý hướng dẫn** dùng Qwen 3.8 27B trên Groq. [Hạn mức công bố cho gói Free](https://console.groq.com/docs/rate-limits) khi tra cứu là 30 yêu cầu/phút, 1.000 yêu cầu/ngày, 8.000 token/phút và 200.000 token/ngày. GPT-OSS 20B và 120B cũng có hạn mức ngày tương đương ở lần tra cứu này. Qwen trả lời được tiếng Việt trong thử nghiệm và cho phép tắt suy luận dài. Vì mỗi lượt có kèm sổ tay, hạn mức token có thể hết trước hạn mức lượt. Ví dụ nếu trung bình dùng 2.000 token/lượt, ngân sách 200.000 token chỉ đủ khoảng 100 lượt, trước khi tính các ứng dụng khác dùng chung hạn mức.
- **Chép lời** dùng [Gemini Transcribe 1](https://ai.google.dev/gemini-api/docs/transcribe) cho bản ghi và [Gemini Transcribe Live 1](https://ai.google.dev/gemini-api/docs/live-api/live-transcribe) cho kết quả trực tiếp. Không gửi câu đích cho hai mô hình này. Chỉ đối chiếu ở máy sau khi đã nhận văn bản.
- **Giọng mẫu** có bản thu sẵn, giọng thiết bị, [Gemini TTS](https://ai.google.dev/gemini-api/docs/speech-generation) và [Groq Orpheus](https://console.groq.com/docs/text-to-speech). Cắt đoạn dài cho Orpheus, lưu tạm âm thanh đã tạo trong phiên để hạn chế gọi lại.
- **Phỏng vấn** ưu tiên [Gemini 4 Hydrogen](https://aistudio.google.com/docs/models/gemini-4-hydrogen) theo yêu cầu nếu khả dụng. Câu hỏi tiếp theo có thể đọc bằng giọng đã chọn. Xem [bảng giá Google](https://ai.google.dev/gemini-api/docs/pricing) và [hạn mức theo dự án](https://aistudio.google.com/docs/rate-limits) trước khi bật AI. Ứng dụng không có quyền kiểm tra thanh toán của tài khoản.

Chi tiết cài đặt và cách bảo vệ dữ liệu nằm trong [hướng dẫn cài đặt AI và quyền riêng tư](docs/ai-and-privacy.md).
