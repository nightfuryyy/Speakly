# Kế hoạch hành động phát triển Speakly (Bản cá nhân)

Tài liệu tổng hợp toàn bộ các việc có thể làm để biến **Speakly** thành app luyện nói tiếng Anh cá nhân mượt, nhiều nội dung thực chiến và tận dụng tối đa quota AI miễn phí — bỏ qua các ràng buộc chống lộ key / đa người dùng.

---

## Bức tranh nhanh của codebase hiện tại

- **Nền tảng**: React 19 + Vite 8 + vanilla CSS (`src/style.css` 2.001 dòng + 15 file CSS toàn cục khác) + Playwright E2E (`tests/`). Không dùng TypeScript hay ESLint.
- **3 chế độ chạy**:
  - `npm run dev` / `npm start`: chạy bản web chuẩn (port `3000`).
  - `npm run portable`: build `dist/` và đóng gói 1 file `Speakly.html` qua `portable.js` (nhúng sẵn JS, CSS, font `.woff2`, MP3 và 3 SVG).
  - `npm run local` (`local.js`, port `4174`): tự nạp `.env` và `scratch/Speakly-study.json`.
- **Trạng thái hiện tại**: nhánh `redesign/adapt-feuerwerk` đang có thay đổi chưa commit ở nhiều file (`src/style.css`, các file CSS và `src/*.jsx`, `public/*.svg`, `index.html`, `package.json`).
- **Kho nội dung sẵn có**: `src/lessons.js` (14 chủ đề, 112 câu, 56 câu hỏi; 6 chủ đề đầu có MP3), `src/interviewBank.js` (4 nhóm × 6 câu), `src/Roleplay.jsx` (3 tình huống sẵn + tự tạo), `src/situations.js` (6 tình huống 5 phút), `src/passages.js` (8 bài đọc, 4 bài đầu có MP3), `src/Study.jsx` (8 bài công việc mẫu + nạp gói `speakly-study-1`), `src/films.json` + `src/modernFilms.json` + `src/dialogues.json` (8 phim, 78 câu đơn, 24 hội thoại).

---

## Nhóm 1 · Chốt nền & giảm ma sát dùng hằng ngày (Làm ngay)

### 1.1. Khóa mốc nhánh `redesign/adapt-feuerwerk`
- [ ] Chạy kiểm thử toàn bộ bản portable để đảm bảo giao diện mới không làm gãy tương tác hoặc lỗi bố cục:
  ```sh
  npm run portable
  PORTABLE=1 npm test
  ```
- [ ] Kiểm tra nhanh trên màn hình nhỏ (mobile), từ chối quyền micrô và tình huống hết quota (429).
- [ ] Commit sạch phần redesign hiện tại thành một mốc riêng trước khi sửa tiếp cho bản cá nhân.

### 1.2. Mở app lên là có sẵn AI (không cần nhập lại key)
Hiện `src/main.jsx` giữ `settings` trong `useState(initial)` (chỉ tự nạp qua `local.js`/`personal.js`), nên mở bằng `npm run dev` hay `Speakly.html` bị mất key mỗi lần reload và phải bấm xác nhận lại. Vì đây là app cá nhân:
- [ ] **Lưu thẳng `settings` (gồm pool API key + lựa chọn giọng/model) vào `localStorage`** trong `src/main.jsx` (ví dụ key `speakly-settings`) để mở ở `localhost`, `Speakly.html` hay host riêng đều nhớ luôn.
- [ ] Tùy chọn: rút gọn bước checkbox xác nhận Free Tier trong `src/main.jsx` và `src/KeySettings.jsx` thành bật mặc định cho gọn thao tác.
- [ ] Nếu muốn học trên **iPhone / Safari**: bọc HTTPS nội bộ (như Tailscale Serve hoặc Caddy) trỏ vào server cá nhân vì Safari chặn micrô qua HTTP thường (chỉ mở ngoại lệ trên `localhost`).

### 1.3. Làm nút Sao lưu & Khôi phục toàn bộ dữ liệu học
Hiện chỉ `src/Flashcards.jsx` có xuất/nhập JSON (`speakly-cards-1`), còn dữ liệu học nằm rải rác ở **9 key `localStorage`** và **IndexedDB `speakly-library`**:

| Key `localStorage` | File quản lý | Dữ liệu đang giữ |
|---|---|---|
| `speakly-stats` | `src/main.jsx` | Chuỗi ngày luyện và câu giáo trình đã ghi âm |
| `speakly-stars` | `src/main.jsx` | Câu đã lưu trong giáo trình |
| `speakly-rate` | `src/main.jsx` | Tốc độ nghe mặc định |
| `speakly-dictation` | `src/main.jsx` | Lịch sử 20 lượt nghe chép gần nhất |
| `speakly-dictation-mistakes` | `src/Dictation.jsx` | Hàng đợi tối đa 12 đoạn nghe sai cần ôn |
| `speakly-review` | `src/Review.jsx` | Lịch ôn giãn cách câu giáo trình (tối đa 180 ngày) |
| `speakly-five-minute` | `src/fiveMinuteStore.js` | Tiến độ và lịch lộ trình 5 phút (tối đa 30 ngày) |
| `speakly-drills` | `src/Study.jsx` | Danh sách bài trong Kho bài nói đã hoàn tất |
| `speakly-flashcards` | `src/Flashcards.jsx` | Thẻ cá nhân và lịch ôn (tối đa 120 ngày) |

- [ ] Viết module backup chung xuất/nhập tất cả dữ liệu học (kể cả `speakly-settings` nếu bạn muốn đồng bộ nhanh sang máy khác).
- [ ] Đặt nút **Xuất / Nhập toàn bộ** ở màn hình **Tiến độ** hoặc **Cài đặt** để không mất dữ liệu khi đổi trình duyệt, xóa cache hoặc đổi cổng chạy.

---

## Nhóm 2 · Nguồn lấy Free API Quota & Chiến lược chia tải cho Speakly

> Tất cả các nguồn dưới đây đều có gói miễn phí hoặc credit khởi tạo **không cần thẻ tín dụng** (trừ mục ghi chú thêm của OpenRouter), phù hợp để luân phiên trong app cá nhân. Lưu ý hạn mức thực tế có thể thay đổi theo thời điểm và khu vực.

### 2.1. Các nơi lấy Free API Quota (Cập nhật 12/2026)

| Tác vụ trong Speakly | Nhà cung cấp | Quota miễn phí & điều kiện | Ghi chú thực tế khi ghép vào Speakly |
|---|---|---|---|
| **Nghe audio chấm phát âm + Chép lời + YouTube + Text** | **Google AI Studio** (`aistudio.google.com`) | Miễn phí dòng Flash / Flash-Lite (không cần thẻ). Mức phổ biến khoảng ~10 RPM, ~250K TPM, ~500 RPD (xem con số chính xác của bạn tại `aistudio.google.com/rate-limit`). | Quota tính theo **Google Cloud Project**, không tính theo từng key. Muốn nhân quota: tạo key từ nhiều **tài khoản/project khác nhau** rồi đưa vào pool `GEMINI_API_KEY_1..N` + bật dùng độc lập (`geminiSeparate` trong `src/quota.js`). |
| **STT (Whisper) + Text LLM (Qwen) + TTS (Orpheus)** | **GroqCloud** (`console.groq.com`) | Vĩnh viễn free theo rate limit, không cần thẻ:<br>• LLM (`qwen/qwen3.8-27b`, Llama...): ~30 RPM, 1.000 RPD, 8K TPM, 200K TPD.<br>• Whisper (`whisper-large-v3-turbo`): ~10 RPM, 100 RPD, tối đa 30 phút audio/giờ, 2 giờ/ngày.<br>• Orpheus TTS (`canopylabs/orpheus-v1-english`): ~10 RPM, 100 RPD. | Quota tính theo **Organization**. Muốn nhân quota cho `GROQ_API_KEY_1..N`, lấy key từ các org/tài khoản khác nhau + bật `groqSeparate`. Orpheus cần chấp nhận điều khoản model trong Groq Console trước. |
| **Text LLM (Sửa câu, Hội thoại)** | **OpenRouter** (`openrouter.ai`) | Các model `:free` và `openrouter/free`: 20 RPM, mặc định **50 RPD** (không cần thẻ). Nếu tài khoản có tổng nạp tối thiểu **$10 credit** thì limit `:free` tăng lên **1.000 RPD**. | Speakly đã tích hợp sẵn `openrouter/free` trong `src/coach.js` (chỉ text, không nhận audio). |
| **Text LLM dự phòng (OpenAI-compatible)** | **NVIDIA NIM** (`build.nvidia.com`) | Miễn phí API catalog cho prototype/dev cá nhân (~40 RPM tùy model: DeepSeek, Qwen, Llama, Nemotron). | Rất dễ nối thêm vào `src/coach.js` / `src/guide.js` theo chuẩn OpenAI Chat Completions để đỡ tốn quota Gemini/Groq. |
| **Text LLM dự phòng (Edge / Serverless)** | **Cloudflare Workers AI** (`dash.cloudflare.com`) | **10.000 Neurons/ngày** miễn phí trên gói Workers Free (reset mỗi ngày), hỗ trợ REST chuẩn OpenAI cho các model hosted (Llama, Gemma, Qwen, DeepSeek). | Dùng trực tiếp qua REST API hoặc bọc 1 Cloudflare Worker mỏng cho riêng bạn (không áp dụng cho proxied external models). |
| **Text LLM tốc độ cao** | **SambaNova Cloud** | Có developer free tier qua endpoint OpenAI-compatible (fair-use rate limit, tốc độ token/s rất nhanh cho Llama / open models). | Phù hợp làm nguồn dự phòng cho Roleplay / tạo câu hỏi phỏng vấn / Trợ lý. |
| **Text LLM dự phòng** | **Cohere** (`dashboard.cohere.com`) | Trial API key miễn phí (không cần thẻ): **1.000 calls/tháng**, 20 RPM. | Phù hợp dự phòng nhẹ cho các tác vụ text không cần phản hồi dài. |
| **STT chuyên dụng (Credit lớn)** | **Deepgram** (`console.deepgram.com`) | **$200 credit miễn phí** khi đăng ký Pay-As-You-Go (không cần thẻ) → ~12.000+ phút (~200 giờ) audio với Nova-3. | Rất đáng nối thêm vào `src/transcription.js` làm phương án 2 bên cạnh Groq Whisper nếu bạn luyện nghe/nói cường độ cao. |
| **STT chuyên dụng (Trial)** | **AssemblyAI** (`assemblyai.com`) | Tặng free starting credits khi tạo tài khoản mới. | Dự phòng thêm khi hết credit Deepgram hoặc cần tách người nói. |
| **TTS chất lượng cao (Cloud Free)** | **Cartesia** (`cartesia.ai`) & **ElevenLabs** | • **Cartesia**: Free Plan $0/tháng (~20.000 credits/tháng ≈ 27 phút Sonic TTS, trễ cực thấp).<br>• **ElevenLabs**: Free Plan ~10.000 ký tự/tháng. | Dùng cho các câu quan trọng muốn nghe giọng thật tự nhiên nhất; hết tháng tự reset. |
| **TTS không giới hạn (Tự chạy trên máy)** | **Kokoro-82M** / **Edge TTS** / **Piper** | **100% miễn phí, không giới hạn quota**:<br>• **Kokoro-82M** (Apache 2.0): chạy local/Docker chất lượng gần ngang dịch vụ trả phí.<br>• **`edge-tts`**: Python wrapper miễn phí gọi giọng Microsoft Edge.<br>• **Piper** (`en_US-lessac-medium`): đang dùng cho bộ MP3 sẵn của Speakly. | Giải pháp triệt để nhất cho app cá nhân: bật 1 endpoint TTS local (Kokoro/Piper) hoặc pre-render sẵn file MP3 cho pack `Speakly-study.json`, khỏi lo cạn quota TTS. |

### 2.2. Action tối ưu & mở rộng quota trong code Speakly
- [ ] **Phân luồng tác vụ để không đốt oan quota Gemini**:
  - Giữ **Gemini** cho việc cần nghe WAV / Live / YouTube (`coach.js`, `transcription.js`).
  - Dùng **Groq Whisper** làm mặc định khi bấm *Kiểm tra từ đã đọc* (`src/transcription.js`) để tiết kiệm quota Gemini.
  - Để **Groq / OpenRouter / NVIDIA NIM / Cloudflare AI** gánh các tác vụ text thuần (hỏi đáp Trợ lý, tạo câu hỏi phỏng vấn, trả lời Roleplay khi không cần chấm âm).
- [ ] **Thêm bộ chọn "OpenAI-Compatible Custom Endpoint"** trong `Cài đặt AI`: chỉ 1 form nhập `baseURL + apiKey + model` (cho NVIDIA NIM, SambaNova, Cloudflare Workers AI hoặc Ollama chạy local) là mở khóa được hầu hết provider free mà không phải code riêng từng hãng.
- [ ] **Mở rộng `src/transcription.js` hỗ trợ Deepgram** (1 request `POST` gửi WAV trực tiếp bằng header `Authorization: Token <key>` + trả về word timestamps sẵn) để có thêm ~200 giờ STT miễn phí.
- [ ] **Tích hợp local TTS (Kokoro / Piper server) hoặc script tạo sẵn MP3** cho `scratch/Speakly-study.json` để giọng đọc mẫu nhanh và không bao giờ dính lỗi 429.

---

## Nhóm 3 · Nâng cấp UX cho việc tự học hằng ngày

### 3.1. Biến màn hình đầu tiên thành "Hôm nay" thật sự
Hiện có 4 hàng đợi ôn tập tách rời (`Review.jsx`, `Flashcards.jsx`, `FiveMinute.jsx`, `Dictation.jsx`) và 10 tab điều hướng (`main.jsx`), trong khi `Study.jsx` lồng thêm 4 mục con (`5 phút`, `Kho bài nói`, `Tài liệu của tôi`, `Bài đọc`).
- [ ] Mở rộng cụm `.quickStart` ở `src/main.jsx` thành bảng điều phối trong ngày:
  1. Đếm đúng số bài/thẻ đang đến hạn (Flashcard + Ôn câu đã lưu + Lộ trình 5 phút + Lỗi nghe chép).
  2. Nút vào thẳng **1 phiên luyện 5–10 phút kế tiếp**.
  3. Lối tắt tới 1–2 chế độ bạn dùng nhiều nhất (Phỏng vấn, Hội thoại hoặc Kho bài nói).
- [ ] Ẩn hoặc gom bớt các tab ít dùng trên bản cá nhân để thanh điều hướng gọn hơn.

### 3.2. Lưu ngữ cảnh cá nhân thay vì bắt nhập lại
- [ ] Trong `src/Interview.jsx`: lưu `trackId`, `level`, `currentJob`, `title`, `preferences`, `job` vào `localStorage` để reload hay đổi tab không mất profile phỏng vấn (CV/JD của chính bạn).
- [ ] Trong `src/Study.jsx` / `src/SpeakingLibrary.jsx`: lưu bộ lọc (`category`, `level`, `type`, `unfinished`) và vị trí đang học dở.

### 3.3. Ưu tiên giọng đọc hay thay cho giọng thiết bị mặc định
- [ ] Khi đã cấu hình giọng AI (`gemini` / `groq`) hoặc local TTS, tự ưu tiên dùng cho các bài thiếu MP3 (8 chủ đề sau của `lessons.js`, 4 bài sau của `passages.js`, các bài text trong `Study.jsx`) và tự fallback về `speechSynthesis` nếu mất mạng hoặc hết hạn mức 429.

---

## Nhóm 4 · Định hướng & Action mở rộng Content thực chiến

### Nguyên tắc tách đôi nội dung
- **Trong mã nguồn (`src/`)**: Các bài nền và cấu trúc giao diện chung.
- **Kho cá nhân (`scratch/Speakly-study.json` + Thư viện IndexedDB/YouTube)**: Giáo trình sống thay đổi theo mục tiêu từng tháng của riêng bạn (không làm phình `Speakly.html` nếu chưa cần).

### 4.1. Xây bộ `scratch/Speakly-study.json` trọng tâm B1–C1
`lessons.js` hiện thiên về A1–A2 du lịch (chỉ có 1 bài Công việc và 1 bài B2). Hãy tạo bộ bài cá nhân nạp tự động qua `local.js` (hoặc import trực tiếp ở `Study.jsx`) theo chuẩn `speakly-study-1`:
- [ ] **Pack Công việc & Tech (B1–B2)**: daily standup, giải thích đánh đổi kỹ thuật, báo trễ deadline, hỏi làm rõ yêu cầu, phản biện lịch sự trong review/meeting, small talk đầu cuộc họp.
- [ ] **Pack Phản xạ tự nhiên**: mẫu câu câu giờ tự nhiên (*buying time*), chuyển ý, đưa ví dụ nhanh, chốt quan điểm trong 30–60 giây để bỏ thói quen dịch word-by-word từ tiếng Việt.
- [ ] **Pack Câu chuyện STAR của bạn**: 10–15 câu chuyện thật từ chính dự án bạn đã làm để luyện nói trôi chảy trước khi bấm vào **Phỏng vấn**.

**Ràng buộc schema `speakly-study-1` (theo `src/Study.jsx`)**:
- JSON `{ "format": "speakly-study-1", "lessons": [...] }`, 1–100 bài, ≤ 16 MB.
- Bắt buộc 6 chuỗi không rỗng (≤ 1.800 ký tự/trường): `title`, `question`, `text`, `tip`, `phrase`, `meaning`.
- Tùy chọn: `category` (mặc định `'Công việc'`), `level` (`'A2' | 'B1' | 'B2'`, mặc định `'B1'`), `source`, `url` (`drive.google.com` / `docs.google.com`), `audio` (`data:audio/mpeg;base64,...`).

### 4.2. Tăng chiều sâu cho Roleplay & Luyện 5 phút
- [ ] Mở rộng `src/Roleplay.jsx` (hiện có 3 kịch bản `cafe`, `travel`, `work`) và `src/situations.js` (6 tình huống) thêm các kịch bản **có ma sát giao tiếp thật**: bị phản đối đề xuất, giải thích lại khi người nghe hiểu nhầm, từ chối khéo yêu cầu gấp.
- [ ] Dùng tính năng **Tự tạo tình huống** trong `Roleplay.jsx` để tập phản ứng với ngữ cảnh công việc/đời sống thật bằng AI.

### 4.3. Dùng clip đời thường thay phim cổ 1940 & hoạt hình mẫu
- [ ] Dùng tab **YouTube** hoặc **Thư viện → Nhập hàng loạt** trên máy với các clip **30–90 giây** từ podcast, phỏng vấn thật, talkshow hoặc vlog nói tự nhiên có phụ đề `.en.srt`/`.vtt`.
- [ ] Áp dụng vòng lặp **"lấy lỗi của mình làm giáo trình"**:
  1. Mỗi tuần chọn đúng 10–15 câu/cụm muốn nói được.
  2. Shadowing (**Cụm từ**/**Từ** + chỉnh đoạn) và **Nghe chép**.
  3. Lưu chính các từ nghe sót / phát âm vấp thành **Flashcard** (chiều Việt → Anh + Gõ đáp án).

### 4.4. Chuẩn biên soạn giữ đúng "chất Speakly"
- [ ] Mỗi bài nói mới giữ đủ 4 mảnh: **đoạn ngắn 2–4 câu**, **1 cụm đắt (`phrase`)**, **1 câu hỏi buộc tự ứng biến (`question`)**, và **mẹo phát âm đánh thẳng lỗi người Việt** (âm cuối `-ed`/`-s`/`-t`/`-k`, cụm phụ âm `/skr/`, `/spl/`, `/kst/`, nối âm, cặp `/iː/`–`/ɪ/`, `/θ/`–`/ð/`) kèm **IPA giọng Mỹ**.
- [ ] Cập nhật lại con số trong `README.md` (hiện vẫn ghi "48 câu", thực tế `src/lessons.js` đã có **14 chủ đề · 112 câu · 56 câu hỏi**).

---

## Nhóm 5 · Bảo trì codebase & Rào chắn kỹ thuật (Làm dần)

- [ ] **Tách dần `src/main.jsx` (2.015 dòng)**: Mỗi lần sửa phần nào thì tách phần đó ra module riêng (`aiSettings`, `audioEngine`, `ProgressView`, `SavedModal`).
- [ ] **Cô lập CSS (16 file toàn cục)**: Chuyển dần các component mới sang CSS Modules để không dẫm class cũ.
- [ ] **Thêm check tĩnh nhẹ (`npm run check`)**: Tự kiểm tra đồng bộ allowlist model AI, schema `Speakly-study.json`, và asset đóng gói trong `portable.js`.

### Các bất biến kỹ thuật không nên vô tình phá
| Rủi ro | Quy tắc cần giữ | File liên quan |
|---|---|---|
| Hỏng lịch ôn & tiến độ cũ đang lưu ở máy | **Không đảo thứ tự** các bài cũ trong `lessons.js` hay phim cũ trong `filmCatalog.js`; giữ `recordedTopics = 6` nếu chưa thêm đủ MP3 mới; `film` index trong `dialogues.json` tính từ `0`. | `src/lessons.js`, `src/topicAudio.js`, `src/filmCatalog.js`, `src/dialogues.json` |
| Nhầm model ngoài gói Free Tier | Chỉ thêm các model thật sự nằm trong gói miễn phí vào allowlist (hoặc đánh dấu rõ model free trong cấu hình) để tránh gọi nhầm endpoint trả phí. | `src/gemini.js`, `personal.js` |
| Vỡ bản `Speakly.html` | Nếu thêm ảnh/SVG/font/thư mục audio tĩnh mới trong `public/`, phải cập nhật logic inline tương ứng trong `portable.js` (hiện chỉ inline `dist/audio/**/*.mp3`, `.woff2`, `/logo.svg`, `/cafe.svg`, `/cinema.svg`). | `portable.js` |
| Lệch Trợ lý AI & routing | Đổi tên nút, thêm màn hình hoặc đổi luồng thì cập nhật `manual` và `routes`. | `src/guide.js`, `src/main.jsx` |
| Lệch hệ thống giao diện | Dùng đúng bộ CSS variables ở `:root` trong `src/style.css`. | `src/style.css`, các file `src/*.css` |
| Hồi quy chức năng | Chốt thay đổi lớn bằng `npm run portable && PORTABLE=1 npm test`. | `package.json`, `tests/*.spec.js` |
