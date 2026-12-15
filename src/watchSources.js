const startingOut = 'https://learnenglish.britishcouncil.org/free-resources/general/video-series/starting-out/'
const youreHired = 'https://learnenglish.britishcouncil.org/free-resources/business/youre-hired/'

const episodes = (base, level, series, rows) =>
  rows.map(([path, title, situation, task]) => ({
    url: base + path,
    level,
    kind: 'lesson',
    source: 'British Council · ' + series,
    title,
    situation,
    task,
    access: 'Có lời thoại tiếng Anh và bài tập trên trang nguồn',
  }))

export const watchSources = [
  ...episodes(startingOut, 'A1–A2', 'Starting Out', [
    ['episode-01-they-meet', 'They meet', 'Xin lỗi và đề nghị đi chung xe', 'Apologize and offer to share a ride.'],
    ['episode-02-toms-party', 'Tom’s party', 'Bắt chuyện ở một buổi tiệc', 'Introduce yourself and find one thing you have in common.'],
    ['episode-04-where-are-you', 'Where are you?', 'Hẹn điểm gặp khi lạc nhau', 'Give a landmark and a meeting time.'],
    ['episode-06-ill-pay', 'I’ll pay', 'Xử lý khi thanh toán gặp trục trặc', 'Suggest a different way to pay and ask if it is possible.'],
    ['episode-08-brown-bread', 'Brown bread', 'Đổi món khi nhận nhầm', 'Explain what you ordered and politely ask for a replacement.'],
    ['episode-09-family-photos', 'Family photos', 'Kể về người thân', 'Pick a photo and describe two people in it.'],
    ['episode-15-there-campsite', 'Is there a campsite?', 'Tìm chỗ cắm trại và nghĩ phương án dự phòng', 'Ask about a campsite and suggest a backup plan.'],
  ]),
  ...episodes(youreHired, 'B1–B2', 'You’re Hired', [
    ['episode-01', 'Chọn tiêu chí tuyển dụng', 'Ra quyết định trong nhóm', 'Give two hiring criteria and explain why each matters.'],
    ['episode-03', 'Hẹn phỏng vấn qua điện thoại', 'Xác nhận thời gian và giấy tờ', 'Confirm the time and ask what you should bring.'],
    ['episode-05', 'Đi phỏng vấn', 'Kể ví dụ về cách làm việc nhóm', 'Describe a time you helped a team solve a problem.'],
    ['episode-06', 'Thuyết trình ngắn', 'Đề xuất thay đổi và giải thích lý do', 'Pitch one change and give a concrete reason to try it.'],
    ['episode-10', 'Ngày đầu đi làm', 'Giới thiệu bản thân và nhờ hỗ trợ', 'Introduce yourself and ask a colleague for help.'],
  ]),
  ...[
  [
    "He Named Me Malala",
    "B1",
    "https://learnenglishteens.britishcouncil.org/study-break/video-zone/he-named-me-malala",
    "Cơ hội đến trường",
    "How could your town make school easier to reach?"
  ],
  [
    "A Plastic Ocean",
    "B2",
    "https://learnenglishteens.britishcouncil.org/study-break/video-zone/plastic-ocean",
    "Hành trình của một chai nhựa",
    "How could a bottle from your street reach the sea?"
  ],
  [
    "The Last Tourist",
    "B2",
    "https://learnenglish.britishcouncil.org/free-resources/general/video-zone/last-tourist",
    "Lợi và hại của du lịch",
    "How can a visitor support local people?"
  ],
  [
    "David Attenborough: A Life on Our Planet",
    "B2",
    "https://learnenglish.britishcouncil.org/free-resources/general/video-zone/david-attenborough-life-planet",
    "Môi trường thay đổi qua thời gian",
    "What has changed in your hometown?"
  ]
].map(([title, level, url, situation, task]) => ({
    title,
    level,
    url,
    kind: 'film',
    source: 'British Council · Trailer phim tài liệu',
    situation,
    task,
    access: 'Có lời thoại tiếng Anh trên trang nguồn; đây là trailer, không phải phim đầy đủ',
  })),
  ...[
    ['midsummer-nights-dream', 'A Midsummer Night’s Dream', 'Kể lại một hiểu lầm', 'What went wrong in the forest?'],
    ['twelfth-night', 'Twelfth Night', 'Giải thích một màn cải trang', 'Why does Viola hide her identity?'],
    ['romeo-juliet', 'Romeo and Juliet', 'Nêu cách tránh hiểu lầm', 'What message could have changed the ending?'],
    ['hamlet', 'Hamlet', 'Khuyên một người bạn', 'What advice would you give Hamlet?'],
    ['macbeth', 'Macbeth', 'Cân nhắc một quyết định', 'Which decision would you change and why?'],
  ].map(([slug, title, situation, task]) => ({
    title,
    level: 'A2–B1',
    url: 'https://learnenglishkids.britishcouncil.org/listen-watch/short-stories/' + slug,
    kind: 'film',
    source: 'British Council · Truyện phim ngắn Shakespeare',
    situation,
    task,
    access: 'Có lời thoại tiếng Anh dạng PDF ở mục Print the story',
  })),
  ...[
    ['the-new-yorker-documentary-float-grandma-learns-to-swim', 'Float: A Grandma Learns to Swim', 'B1', 'Học một kỹ năng mới khi đã lớn tuổi', 'How would you encourage a nervous beginner?'],
    ['the-new-yorker-documentary-margie-soudeks-salt-and-pepper-shakers-bonding-over-grandmas-quirky-collection', 'Margie Soudek’s Salt and Pepper Shakers', 'B1', 'Một bộ sưu tập gắn với ký ức gia đình', 'Describe an object that reminds you of someone.'],
    ['the-originals', 'The Originals', 'B2', 'Những ký ức về một khu phố ở Brooklyn', 'Compare the street you grew up on with the same street today.'],
  ].map(([slug, title, level, situation, task]) => ({
    title,
    level,
    url: 'https://www.newyorker.com/video/watch/' + slug,
    kind: 'film',
    source: 'The New Yorker · Phim tài liệu ngắn',
    situation,
    task,
    access: 'Có lời thoại tiếng Anh trên trang nguồn; khả năng phát tùy khu vực và trang nguồn',
  })),
]
