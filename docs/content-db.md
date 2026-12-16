# Kho nội dung Speakly trên TiDB Cloud

Muốn giữ tiến độ khi tải lại hoặc lưu riêng theo tài khoản? Xem [Tiến độ cá nhân và TiDB](progress-db.md). Việc chọn nguồn giáo trình không bật đồng bộ tiến độ.

> **Trạng thái:** Đã thử lược đồ và nhập liệu trên TiDB 8.5.8 cục bộ. Chưa xác minh toàn tuyến với TiDB Cloud. Cần tài khoản mới đúng phạm vi, kho thử và bí mật máy chủ trước khi thực hiện các bước có kết nối.

Kho này chỉ chứa **giáo trình được phép phân phối**. Không nhập gói học riêng, tệp trong `scratch/`, bản thu của người học, lịch ôn, tiến độ, phim tự nhập, hồ sơ phỏng vấn, bản sao lưu hay khóa API. Không cấp cho máy chủ đọc nội dung quyền vào cơ sở dữ liệu cá nhân. Quyền xem trang web vẫn do nơi triển khai quyết định.

## Thử trên máy, không cần tài khoản

Từ thư mục dự án, dùng Node.js 22.12 trở lên:

```sh
npm ci
npm run content:seed
npm run test:seed
npm run test:content
```

Theo mặc định, lệnh nhập chỉ lập danh sách, kiểm tra dữ liệu và in số lượng cùng SHA-256. Không có kết nối TiDB trong bước này. [Danh sách nguồn](../scripts/seed/manifest.js) lấy từ các tệp đi kèm mã nguồn:

| Loại | Số mục | Nội dung |
| --- | ---: | --- |
| `topic` | 22 | 176 câu Anh–Việt, phiên âm, 104 câu hỏi, 28 thẻ mẫu và 3 kịch bản nhập vai |
| `film` | 8 | 78 câu thoại, mốc từ và [thông tin bản quyền](../public/film-credits.txt) |
| `dialogue` | 24 | Đoạn nghe chép liên kết tới phim |
| `song` | 6 | 2 trích đoạn có giọng hát, 4 bài tự soạn có giai điệu mẫu, [nguồn](../public/audio/songs/CREDITS.txt) |
| `passage` | 16 | Bài đọc chia theo câu |
| `interview` | 4 | Nhóm phỏng vấn với 24 câu hỏi |
| `lesson` | 24 | Bài nói tự soạn, không bao gồm tài liệu người dùng |
| `situation` | 14 | Tình huống luyện nói gắn với chủ đề |
| `watch` | 24 | Liên kết và đề luyện, không sao chép video hay bài trên trang nguồn |
| `ipa` | 37 | Hướng dẫn khẩu hình, ví dụ từ, cụm và câu, câu hỏi tự kiểm tra |
| `word` | 100 | Từ dễ đọc sai, phiên âm, âm tiết, trọng âm, ví dụ và mẹo song ngữ |
| `vocabulary` | 42 | Cụm từ theo 7 chủ đề nghề nghiệp, câu mẫu và bài gợi nhớ |
| `stress`, `endings`, `linking` | 12 mỗi loại | Chọn trọng âm, âm cuối, vị trí nối âm và xem lời giải |

Bộ mẫu hiện có **357 mục, 938 đoạn, 463 bài tập, 338 tệp âm thanh và 398 liên kết tới tệp**. Nhiều mục dùng chung một tệp. Khi bổ sung bài, đối chiếu với kết quả chạy ở đúng phiên bản mã nguồn, không dùng các con số này để giới hạn dung lượng.

**Chuyển sang nơi triển khai khác:** giữ nguyên 5 bảng, mã nguồn và các tệp tĩnh của đúng phiên bản. Không cần Site cũ để đọc giáo trình. Dùng tài khoản chỉ đọc ở máy chủ mới và bản dựng Worker độc lập ở bước 4. Không sao chép bí mật hay thư mục riêng vào bản dựng. Đây không phải bản chuyển đăng nhập, đồng bộ cá nhân, tài liệu riêng, âm thanh đã tải lên hay tính năng AI.

Kho đã có đủ 142 mục cũ đúng bản thì chỉ thêm 215 mục, 489 đoạn và 215 bài tập. Không cần sửa lược đồ hay nạp lại tệp. Nếu một hàng cũ khác bản, dừng để đối chiếu; không ghi đè. Để kiểm tra phân trang sau khi nhập, đọc `/__speakly/content?kind=word`, chuyển giá trị `next` thành tham số `after` cho tới khi nhận `null`. Bản mẫu đúng có 5 trang (24 + 24 + 24 + 24 + 4), 100 mã khác nhau, không bỏ qua mục nào. Kiểm tra tương tự cho 5 loại mới còn lại.

## Hai đường kết nối

Dùng **TiDB Cloud Starter hoặc Essential tương thích MySQL**, TiDB 8.5 trở lên. Bản tương thích PostgreSQL không chạy lược đồ này. Kết nối trực tiếp từ trang tĩnh hoặc từ trình duyệt tới TiDB không được hỗ trợ trong Speakly.

| Nơi dùng | Bí mật riêng | Quyền trên 5 bảng | Cách kết nối |
| --- | --- | --- | --- |
| Máy nhập liệu tin cậy | `TIDB_SEED_DATABASE_URL` | `SELECT, INSERT` tạm thời | `mysql2` qua TLS, cổng 4000; hoặc driver HTTPS với `--https` |
| Máy chủ phục vụ web | `TIDB_DATABASE_URL` | Chỉ `SELECT` | [@tidbcloud/serverless](https://docs.pingcap.com/developer/serverless-driver/) qua HTTPS |

Thay `<host>` bằng tên máy chủ đầy đủ kết thúc bằng `.tidbcloud.com` từ **Connect** của đúng cụm và nhánh. Tên người dùng phải gồm cả tiền tố nếu Connect hiển thị tiền tố. Mã hóa ký tự đặc biệt trong tên người dùng và mật khẩu theo quy tắc URL (ví dụ, `@` thành `%40`). Tên cơ sở dữ liệu dài 1–64 ký tự, chỉ dùng chữ ASCII, chữ số và dấu gạch dưới. Không dùng `test` hay tên cơ sở dữ liệu hệ thống. Không thêm tham số truy vấn, không tắt xác minh TLS.

```text
mysql://<seed-user>:<encoded-password>@<host>:4000/speaklyqa
mysql://<reader-user>:<encoded-password>@<host>/speaklyqa
```

Hai mật khẩu phải khác nhau. **Đổi mật khẩu đã từng lộ trước khi thử** và rà soát nơi khác đang dùng nó. Không dùng tài khoản quản trị làm một trong hai tài khoản trên. Không đưa URL thật vào tin nhắn, Git, lệnh gõ thẳng trên shell, nhật ký, biến `VITE_*`, `.env` của ứng dụng, HTML, mục **Cài đặt AI** hay tệp sao lưu.

## 1. Tạo kho thử tách biệt

Người quản trị chọn một cụm thử hoặc nhánh riêng, kiểm tra [quy tắc truy cập](https://docs.pingcap.com/tidbcloud/connect-via-standard-connection-serverless/) và chỉ cho phép nguồn cần thiết. Không mở toàn Internet để xử lý lỗi kết nối. Từ thư mục dự án, dùng MySQL 8 CLI trên máy tin cậy với [xác minh chứng chỉ và tên máy chủ](https://docs.pingcap.com/tidb/stable/enable-tls-between-clients-and-servers/). Thay các phần trong dấu `<>` trước khi chạy. `-p` hỏi mật khẩu riêng.

```sh
MYSQL_HISTFILE=/dev/null mysql -h '<host>' -P 4000 -u '<schema-owner>' -p \
  --ssl-mode=VERIFY_IDENTITY --ssl-ca='<CA-bundle>' --default-character-set=utf8mb4
```

Tạo **một lần**. Nếu tên đã tồn tại, dừng và xác nhận lại đích. Người áp dụng lược đồ cần quyền tạo bảng và `REFERENCES` trên bảng cha. Không trao quyền này cho hai tài khoản ứng dụng.

```sql
CREATE DATABASE speaklyqa CHARACTER SET utf8mb4 COLLATE utf8mb4_bin;
USE speaklyqa;
SELECT DATABASE(), VERSION(), @@foreign_key_checks, @@sql_mode;
SHOW GLOBAL VARIABLES LIKE 'tidb_enable_check_constraint';
```

Kiểm tra đúng đích, chế độ SQL nghiêm ngặt và `foreign_key_checks = 1`, rồi nạp [001_content.sql](../db/migrations/001_content.sql) ngay trong MySQL CLI:

```sql
SOURCE db/migrations/001_content.sql
SHOW CREATE TABLE content_items;
SHOW CREATE TABLE content_segments;
SHOW CREATE TABLE content_exercises;
SHOW CREATE TABLE media_assets;
SHOW CREATE TABLE content_media;
```

Đối chiếu 5 khóa chính, 1 ràng buộc duy nhất `(kind, slug)`, 5 [khóa ngoại](https://docs.pingcap.com/tidbcloud/foreign-key/) và các chỉ mục với tệp SQL. Nếu thấy `FOREIGN KEY INVALID`, dừng. TiDB mặc định [tắt CHECK](https://docs.pingcap.com/tidbcloud/constraints/); có thể có cảnh báo và thiếu 3 điều kiện CHECK trong kết quả. Không thay đổi biến toàn cụm. [Trình kiểm tra trước khi nhập](../scripts/seed/validate.js) vẫn bắt buộc kiểm tra tiêu đề, phiên bản và thời gian.

Migration chỉ tạo bảng chưa có. DDL không nằm trong giao dịch nhập liệu. Nếu bị ngắt, kiểm tra các bảng đã tạo, chọn lại đúng cơ sở dữ liệu rồi chạy lại tệp. `IF NOT EXISTS` **không sửa bảng khác cấu trúc**. Nếu có khác biệt, dừng và dùng migration mới được kiểm tra riêng. Giữ nguyên tệp đã áp dụng, đánh số các tệp tiếp theo và lưu số phiên bản cùng mã băm trong hồ sơ triển khai.

## 2. Cấp quyền tối thiểu

Người quản trị [tạo hai tài khoản SQL](https://docs.pingcap.com/tidbcloud/sql-statement-create-user/) mới với mật khẩu ngẫu nhiên qua kênh quản trị bảo mật. Không gán vai trò đọc toàn cụm. Thay `<reader-user>` và `<seed-user>` bằng tên đã tạo, ví dụ dạng `<prefix>.reader` và `<prefix>.seeder` trên cụm dùng chung endpoint. Nếu tài khoản có chỉ định host, dùng đúng phần `@'host'` cho mọi lệnh cấp và thu hồi quyền.

```sql
GRANT SELECT ON speaklyqa.content_items TO '<reader-user>';
GRANT SELECT ON speaklyqa.content_segments TO '<reader-user>';
GRANT SELECT ON speaklyqa.content_exercises TO '<reader-user>';
GRANT SELECT ON speaklyqa.media_assets TO '<reader-user>';
GRANT SELECT ON speaklyqa.content_media TO '<reader-user>';

GRANT SELECT, INSERT ON speaklyqa.content_items TO '<seed-user>';
GRANT SELECT, INSERT ON speaklyqa.content_segments TO '<seed-user>';
GRANT SELECT, INSERT ON speaklyqa.content_exercises TO '<seed-user>';
GRANT SELECT, INSERT ON speaklyqa.media_assets TO '<seed-user>';
GRANT SELECT, INSERT ON speaklyqa.content_media TO '<seed-user>';

SHOW GRANTS FOR '<reader-user>';
SHOW GRANTS FOR '<seed-user>';
```

Kiểm tra cả quyền thừa hưởng từ vai trò. Tài khoản đọc không được ghi; cả hai không được cấp quyền quản trị, `GRANT OPTION`, sửa, xóa hay đọc bảng ngoài danh sách. Tài khoản đọc có thể thấy các hàng nháp trong SQL. Bộ lọc `published` thuộc máy chủ, không phải phân quyền theo hàng. Vì vậy không lưu bản nháp riêng tư hay chưa có quyền phân phối trong kho này.

## 3. Nhập và kiểm chứng

Chỉ chạy trên kho thử đã xác nhận. Ưu tiên để kho bí mật của môi trường cấp biến trực tiếp cho tiến trình. Trên máy cá nhân tin cậy có thể dùng Bash để nhập URL ẩn, giới hạn trong phiên con:

```bash
(
  set -e
  set +x
  IFS= read -r -s -p 'URL của tài khoản nhập: ' TIDB_SEED_DATABASE_URL
  printf '\n'
  export TIDB_SEED_DATABASE_URL
  npm run content:seed -- --apply --database speaklyqa
  npm run content:seed -- --verify --database speaklyqa
  npm run content:seed -- --apply --database speaklyqa
)
```

Nếu môi trường không đến được cổng 4000 nhưng truy cập được [driver TiDB qua HTTPS](https://docs.pingcap.com/tidbcloud/serverless-driver-config/), giữ nguyên URL cấp cho tài khoản nhập và thêm `--https` ở cuối mỗi lệnh. Máy chủ mới chỉ nhận chuỗi của tài khoản đọc. Trình nhập HTTPS chỉ dùng lược đồ đã tạo và giao dịch của driver; nếu mất phản hồi khi xác nhận giao dịch, chạy `--verify` bằng kết nối độc lập trước khi thử lại. Kiểm thử giao dịch mô phỏng dùng `node --experimental-sqlite --test tests/content-seed-https.node.js` trên Node 22.12.

Lần đầu, trình nhập so sánh theo khóa, chỉ chèn hàng thiếu và đọc lại trước khi xác nhận giao dịch. `--verify` chỉ đọc. Lần nhập thứ hai phải thêm **0 hàng** ở cả 5 bảng. Nếu một bản ghi cùng khóa khác nội dung, giao dịch dừng thay vì ghi đè. Kiểm tra đúng phiên bản mã, đúng cơ sở dữ liệu và đối chiếu khác biệt. Không xóa bảng hoặc tắt khóa ngoại để ép nhập.

Kết thúc phiên nhập và thu hồi quyền tạm ngay cả khi thử không thành công. Người quản trị chạy trên đúng tài khoản thử:

```sql
REVOKE SELECT, INSERT ON speaklyqa.content_items FROM '<seed-user>';
REVOKE SELECT, INSERT ON speaklyqa.content_segments FROM '<seed-user>';
REVOKE SELECT, INSERT ON speaklyqa.content_exercises FROM '<seed-user>';
REVOKE SELECT, INSERT ON speaklyqa.media_assets FROM '<seed-user>';
REVOKE SELECT, INSERT ON speaklyqa.content_media FROM '<seed-user>';
SHOW GRANTS FOR '<seed-user>';
```

Khóa tài khoản nhập nếu không dùng nữa. Không sao chép bí mật này sang máy chủ web.

## 4. Thử luồng đọc trên máy chủ

Cài `TIDB_DATABASE_URL` của **tài khoản chỉ đọc** vào kho bí mật phía máy chủ của đúng môi trường thử. Nếu dùng Cloudflare Workers riêng, [thiết lập Secret](https://developers.cloudflare.com/workers/configuration/secrets/) thay vì biến công khai. Tạo phiên bản thử chưa phát hành. Lưu ý lệnh `wrangler secret put` thông thường triển khai ngay. Nếu nơi lưu trữ không cấp bí mật cho mã máy chủ, giữ bản tĩnh thay vì nhúng URL vào ứng dụng.

[API chỉ đọc](../worker/content.js) dùng [driver của TiDB Cloud](https://docs.pingcap.com/tidbcloud/integrate-tidbcloud-with-cloudflare/) qua [Fetch của Workers](https://developers.cloudflare.com/workers/runtime-apis/fetch/), không cần mở socket MySQL trong Worker. Driver này đang ở giai đoạn preview. `execute(sql, params)` của [driver HTTP](https://github.com/tidbcloud/serverless-js) xử lý tham số ở phía thư viện, không phải `PREPARE` trên TiDB. Giữ nguyên danh sách loại được đọc, tên bảng cố định và tham số `?` cho giá trị. Trình nhập chạy độc lập, dùng prepared statement của `mysql2` ở chế độ TCP và ràng buộc giá trị qua adapter riêng ở chế độ HTTPS.

### Chọn cách chạy

- **Thử trên máy:** cấp riêng biến môi trường `TIDB_DATABASE_URL` cho tiến trình máy chủ. Chạy `npm run local` trên máy tin cậy và mở <http://127.0.0.1:4174>. Không dùng `npm run dev` hay `npm start` để kiểm chứng API. Không đưa máy chủ cá nhân lên Internet.
- **Worker độc lập từ kho GitHub:** `npm run build:worker` tạo `dist/client`, `dist/server/index.js` và `dist/server/wrangler.json`. [Điểm vào độc lập](../worker/catalog.js) chỉ phục vụ danh mục và tệp tĩnh, không thay thế máy chủ AI. Kiểm tra tên Worker, môi trường và đường dẫn trong cấu hình sinh ra trước khi chọn đích triển khai. Lệnh build không phát hành.
- **Site đang có máy chủ AI:** giữ nguyên điểm vào, cách xác thực, các tuyến AI và cấu hình triển khai hiện có. Không thay bằng `worker/catalog.js`. Chỉ làm các bước dưới đây nếu dự án Site có đúng cấu trúc này.

Trong `worker/index.js` của **Site**, nhập hàm ở đầu tệp; trong hàm `fetch(request, env)`, đặt nhánh đọc ngay sau dòng tạo `url` từ `request.url`, trước xử lý AI hoặc tệp tĩnh. Giữ kiểm tra quyền truy cập hiện có cho cả nhánh mới.

```diff
+import { contentResponse } from './content.js'
```

```diff
+if (url.pathname === '/__speakly/content') return contentResponse(request, env)
```

Đưa `worker/content.js` và các mô-đun phụ thuộc vào cùng dự án. Trong lần gọi `build` thứ hai của `scripts/build-sites.mjs` (bản máy chủ), thêm tùy chọn sau **ngang cấp** với `publicDir: false`. Nếu đã có `ssr`, gộp thay vì ghi đè:

```diff
 publicDir: false,
+ssr: { target: 'webworker', noExternal: ['@tidbcloud/serverless'] },
```

Giữ nguyên các bí mật AI. Chỉ bổ sung **một** bí mật `TIDB_DATABASE_URL` phía máy chủ. Xây dựng lại bằng công cụ của Site và thử cả API nội dung lẫn các tuyến cũ trên bản thử. Không tự phát hành hay đổi quyền chia sẻ khi thử.

### Xác nhận luồng đọc

Trên **đúng địa chỉ thử** đã chạy máy chủ và nhận bí mật chỉ đọc:

1. Mở `/__speakly/content?kind=song`. Với bộ mẫu, cần HTTP 200, 6 phần tử `items`, `skipped: 0`, `next: null`. Vào **Thư viện → Nguồn bài học → Bài học từ máy chủ Speakly**, kiểm tra chỉ báo số mục từ TiDB rồi thử phát bản hát, đọc lời Việt, làm bài điền từ và mở một đoạn phim. Chỉ thấy giao diện hoạt động chưa đủ chứng minh TiDB đã trả dữ liệu vì còn bản ngoại tuyến.
2. Mở `/__speakly/content?kind=topic&after=0%3Atopic%3Atopic-0`. Mục đầu phải là `topic:topic-1`. Khi có nhiều trang, dùng `next` của phản hồi trước làm `after` đã mã hóa URL. Loại không hỗ trợ phải trả 400; POST tới API phải trả 405. Không được trả thông tin đăng nhập, câu SQL hay lỗi gốc của driver.
3. Thử riêng một môi trường không có bí mật: API trả 503, bản học có sẵn vẫn dùng được. Máy chủ tĩnh thuần túy không có API này. Không dùng HTML hoặc HTTP 200 từ trang thay thế của SPA làm bằng chứng kết nối.

## Lược đồ và cách mở rộng

- **Mục:** `content_items.id = kind:slug` là khóa ổn định. Có thể tìm đúng một mục qua `id` hoặc cặp duy nhất `(kind, slug)`. `parent_id` nối đoạn nghe chép với phim hoặc tình huống với chủ đề. Giữ nguyên mã và vị trí cũ của [các bài dựa trên chỉ số](../src/builtinIds.js) để không làm lệch tiến độ và đường dẫn âm thanh.
- **Đoạn và bài tập:** `content_segments` và `content_exercises` dùng khóa `(content_id, position)`, đánh số liên tục từ 0 trong từng bảng. Đoạn có lời Anh, bản dịch nếu có, người nói, phiên âm, mẹo và mốc `start_ms`/`end_ms` theo mili giây trên dòng thời gian nguồn. Giữ `NULL` khi không biết mốc. Trường riêng theo loại nằm ở `metadata` từng hàng, như đáp án, lựa chọn và mốc từ. Mốc từ, `origin` của đoạn phim và `start` của hội thoại trong JSON vẫn tính bằng giây như tệp gốc. Không lưu cả bộ bài trong một trường JSON.
- **Tệp:** `content_media` liên kết mục với `media_assets` theo vai trò và vị trí. TiDB chỉ giữ tham chiếu, định dạng, thời lượng nếu biết và nguồn. Bản hiện tại phục vụ MP3 tại `/audio/...`. Có thể đặt tệp lớn ở kho đối tượng và ánh xạ đường dẫn cùng miền qua CDN. Không lưu BLOB, base64, URL ký tạm hoặc khóa kho tệp trong bảng. Muốn thêm định dạng hay nguồn mới phải cập nhật kiểm tra đường dẫn, quyền sử dụng và trình phát.
- **Phiên bản:** `draft` là mặc định; API chỉ chọn `published`; `archived` ngừng phân phối từ API sau khi bộ nhớ đệm hết hạn. `version` bắt đầu từ 1, là số bản sửa, không lưu lịch sử. Việc sửa nội dung đang phát hành cần quy trình riêng có kiểm duyệt: giữ bản cũ, tăng phiên bản khi thay mục hoặc các hàng con, cập nhật đồng bộ trong giao dịch và xác nhận lại sau khi làm mới bộ nhớ đệm. Công cụ nhập ban đầu không sửa bài. Khi cần thay toàn bộ giáo trình, nạp vào kho mới, kiểm chứng rồi mới chuyển máy chủ sang kho mới; để quay lại, trỏ về kho cũ. Bản đóng gói ngoại tuyến phải được cập nhật riêng.
- **Kịch bản dài:** lược đồ đã biểu diễn được `kind=script` với từng lượt thoại có `speaker`, `text_en`, `text_vi` và mốc. Đây chưa phải loại bài có thể nhập hoặc hiển thị. Khi hỗ trợ, bổ sung quy tắc nhập, [hợp đồng dữ liệu](../src/contentContract.js), bộ chuyển đổi và trình phát. Phân trang các lượt thoại theo `position`, tra theo thời gian bằng `ix_segment_time`, không tải cả phim để mở một câu.

### Khi số lượng tệp tăng

**Đây là phương án mở rộng, chưa có dịch vụ tải bản thu lên đám mây.** Bộ mẫu vẫn dùng các MP3 tĩnh đã cắt sẵn, không tự tải phim hay bản thu lên TiDB hoặc kho đối tượng.

- **Giáo trình:** nếu có quyền lưu và phát cả bản gốc, giữ một tệp gốc theo phiên bản cho mỗi bản thu hoặc video, gắn với mục qua `content_media` và phát từng đoạn theo mốc thời gian. Không nhân bản tệp cho mỗi câu. Chỉ tạo sẵn đoạn rời khi số liệu cho thấy đoạn đó được nghe nhiều hoặc cần dùng ngoại tuyến. Nếu chỉ có quyền dùng trích đoạn, lưu đúng phần được phép. Với video lớn, dùng trình phát hỗ trợ tua và [đọc từng phần](https://developers.cloudflare.com/r2/api/workers/workers-api-reference/); mốc mili giây không phải vị trí byte. Giữ nguồn và giấy phép. Chỉ xóa tệp sau khi xác nhận không còn bài hay phiên bản đang dùng nó.
- **Bản thu người học:** mặc định không tải lên. Nếu sau này người học chọn đồng bộ, dùng kho tệp riêng, không công khai, tách tài khoản truy cập khỏi giáo trình. Một bảng riêng ngoài 5 bảng trên chỉ lưu mã chủ sở hữu, khóa tệp ngẫu nhiên, loại, kích thước, thời lượng và hạn xóa. Máy chủ phải xác thực người dùng và kiểm tra quyền sở hữu trước khi cấp [URL ký tạm](https://developers.cloudflare.com/r2/api/s3/presigned-urls/) cho một tệp, một thao tác và thời gian ngắn. Ai có URL đều dùng được đến lúc hết hạn; không ghi URL vào nhật ký hoặc bộ nhớ đệm dùng chung.
- **Xóa dữ liệu:** chỉ giữ bản thu trong thời gian cần thiết. Khi người học xóa hoặc hết hạn, chặn cấp URL mới, xóa tệp và bản dẫn xuất, kiểm tra kết quả rồi dọn bản ghi. Thử lại khi lỗi và kiểm tra định kỳ tệp mồ côi. [Quy tắc vòng đời](https://developers.cloudflare.com/r2/buckets/object-lifecycles/) là lớp dự phòng, không bảo đảm xóa ngay. Hết hạn URL không đồng nghĩa với xóa tệp.

### Kiểm tra truy vấn

Mỗi trang lấy tối đa 24 mục theo `(sort_order, id)`. Truy vấn đọc thêm một hàng để biết còn trang sau, không dùng `OFFSET` hay đếm toàn bảng. Ba truy vấn theo lô chỉ đọc các mục của trang, tránh gọi riêng từng bài hay nhân số hàng giữa đoạn, bài tập và tệp. Worker giới hạn kích thước phản hồi, lưu đệm từng trang trong bộ nhớ tối đa 90 giây. Các yêu cầu HTTP độc lập có thể đọc dữ liệu tại những thời điểm khác nhau. Tránh sửa trực tiếp kho đang phục vụ khi có thể chuyển sang bản mới đã kiểm tra.

[Kiểm tra kế hoạch](https://docs.pingcap.com/tidbcloud/explain-overview/) trên kho thử bằng tài khoản đọc:

```sql
EXPLAIN SELECT sort_order, id FROM content_items
WHERE kind = 'topic' AND status = 'published'
  AND (sort_order > 0 OR (sort_order = 0 AND id > 'topic:topic-0'))
ORDER BY sort_order, id LIMIT 5;

EXPLAIN SELECT id FROM content_items
WHERE kind = 'song' AND slug = 'twinkle-star' AND status = 'published';

EXPLAIN SELECT position, text_en, text_vi FROM content_segments
WHERE content_id = 'song:twinkle-star' AND position > 0
ORDER BY position LIMIT 20;
```

Tìm lần lượt `ix_item_page`, `uq_item_kind_slug` và phạm vi của khóa chính `(content_id, position)`. Kế hoạch có thể thay đổi theo số hàng và thống kê. Khi dữ liệu tăng, thử với phân bố gần thực tế, đo độ trễ, dung lượng phản hồi, số hàng đọc và chi phí trước khi tăng giới hạn. Không bỏ giới hạn để xử lý một trang quá lớn: tách danh sách tóm tắt khỏi nội dung chi tiết và mở từng phần theo nhu cầu.

### Lưu ý khi tích hợp

- Thử trên staging trước khi phát hành. Không dùng bản build Worker danh mục để thay Worker AI hiện có. Xác nhận riêng luồng AI, quyền truy cập, nội dung TiDB và trường hợp thiếu cấu hình trên môi trường thử.
- Tùy chọn TiDB chỉ áp dụng cho giáo trình công khai. Máy chủ cá nhân chỉ trả cờ `personalStudy: true` khi có tệp đọc được. Ứng dụng chỉ yêu cầu gói riêng sau khi nhận đúng cờ này; bản tĩnh mặc định là `false`.
- Để giữ đúng dấu trang và lịch ôn cũ, không sắp lại hoặc sửa câu tiếng Anh trong chủ đề có sẵn. Tạo chủ đề với mã mới khi thay những câu này. Đoạn nghe chép trỏ tới phim qua `parent_id` (trả về `filmId`); chỉ số tệp ngoại tuyến không quyết định thứ tự tải phim mới.
