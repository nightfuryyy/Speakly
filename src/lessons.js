// English | US pronunciation | Vietnamese | focused practice
const lesson = (name, level, role, lines, questions) => ({
  name,
  level,
  role,
  lines: lines
    .trim()
    .split('\n')
    .map((line) => line.split('|')),
  questions: questions.map(([en, vi, hint]) => ({ en, vi, hint })),
})
export const topics = [
  lesson(
    'Tại quán cà phê',
    'A1',
    'a barista',
    `
Could I get an iced latte, please?|kʊd aɪ ɡɛt ən aɪst ˈlɑːteɪ pliːz|Cho tôi một ly latte đá được không ạ?|Nối âm cuối /d/ trong “could” với âm /aɪ/ trong “I”. Thử đọc liền “could I” như một nhịp.
What sizes do you have?|wʌt ˈsaɪzɪz du ju hæv|Quán có những cỡ nào ạ?|Đọc “sizes” thành hai âm tiết. Cả hai chữ s ở cuối mỗi âm tiết đều phát âm là /z/.
A medium, please.|ə ˈmiːdiəm pliːz|Cho tôi cỡ vừa nhé.|Kéo dài /iː/ ở đầu từ “medium”, rồi lướt nhẹ qua hai âm tiết sau.
Can I have it with oat milk?|kæn aɪ hæv ɪt wɪð oʊt mɪlk|Tôi có thể đổi sang sữa yến mạch không?|Giữ âm /t/ cuối “oat” thật gọn trước khi khép môi để đọc “milk”.
No sugar, please.|noʊ ˈʃʊɡɚ pliːz|Không đường nhé.|Hơi chu môi khi đọc /ʃ/ trong “sugar”, giống như khi ra hiệu giữ im lặng.
Could you make it less sweet?|kʊd ju meɪk ɪt lɛs swiːt|Bạn pha ít ngọt hơn được không?|Nối /k/ trong “make” sang “it”. Đọc chậm “make it” rồi tăng tốc dần.
To go, please.|tə ɡoʊ pliːz|Cho tôi mang đi nhé.|Đọc nhẹ “to” thành /tə/ và nhấn vào “go”.
Can I pay by card?|kæn aɪ peɪ baɪ kɑːrd|Tôi thanh toán bằng thẻ được không?|Khi đọc “card”, hơi cong lưỡi cho âm /r/ rồi chạm lợi để kết thúc bằng /d/.`,
    [
      ['Hi! What can I get for you?', 'Chào bạn! Bạn muốn gọi gì?', 0],
      ['What size would you like?', 'Bạn muốn cỡ nào?', 2],
      ['Any milk preferences?', 'Bạn thích dùng loại sữa nào?', 3],
      ['Is that for here or to go?', 'Bạn dùng ở đây hay mang đi?', 6],
    ],
  ),
  lesson(
    'Du lịch & sân bay',
    'A2',
    'an airport agent',
    `
Where can I check in?|wɛr kən aɪ tʃɛk ɪn|Tôi có thể làm thủ tục ở đâu?|Nối âm /k/ của “check” với “in”, tránh ngắt giữa hai từ.
Here is my passport.|hɪr ɪz maɪ ˈpæspɔːrt|Đây là hộ chiếu của tôi.|Mở miệng rộng khi đọc /æ/ và nhấn âm đầu của “passport”.
I'm flying to London.|aɪm ˈflaɪɪŋ tə ˈlʌndən|Tôi sẽ bay đến London.|Đọc “flying” thành hai nhịp, kết thúc bằng âm mũi /ŋ/.
I have one bag to check.|aɪ hæv wʌn bæɡ tə tʃɛk|Tôi có một kiện hành lý cần ký gửi.|Giữ rung ở cổ khi kết thúc “bag” bằng âm /ɡ/.
Could I have a window seat?|kʊd aɪ hæv ə ˈwɪndoʊ siːt|Cho tôi chỗ cạnh cửa sổ được không?|Kéo dài /iː/ trong “seat” để phân biệt với “sit”.
Where is gate twelve?|wɛr ɪz ɡeɪt twɛlv|Cổng số mười hai ở đâu?|Kết thúc “twelve” bằng cách chạm răng trên vào môi dưới và rung nhẹ.
Is the flight on time?|ɪz ðə flaɪt ɑːn taɪm|Chuyến bay có đúng giờ không?|Nối liền /f/ và /l/ ở đầu “flight”, tránh thêm nguyên âm ở giữa.
When does boarding start?|wɛn dʌz ˈbɔːrdɪŋ stɑːrt|Mấy giờ bắt đầu lên máy bay?|Nhấn âm tiết đầu “boarding” và kết thúc bằng âm mũi /ŋ/.`,
    [
      ['Where are you flying today?', 'Hôm nay bạn bay đi đâu?', 2],
      ['May I see your passport?', 'Cho tôi xem hộ chiếu được không?', 1],
      ['Do you have any bags to check?', 'Bạn có hành lý ký gửi không?', 3],
      ['Which seat would you prefer?', 'Bạn muốn ngồi chỗ nào?', 4],
    ],
  ),
  lesson(
    'Công việc',
    'B1',
    'a coworker',
    `
Are you free this afternoon?|ɑːr ju friː ðɪs ˌæftɚˈnuːn|Chiều nay bạn rảnh không?|Nhấn vào “noon” và kéo dài nguyên âm /uː/ trong “afternoon”.
Let's schedule a meeting.|lɛts ˈskɛdʒuːl ə ˈmiːtɪŋ|Chúng ta lên lịch họp nhé.|Với giọng Mỹ, đọc “schedule” bắt đầu bằng cụm /sk/.
Does two work for you?|dʌz tuː wɝːk fər ju|Hai giờ có tiện cho bạn không?|Tròn môi khi đọc “two”, sau đó chuyển thẳng sang âm /w/ của “work”.
I'll send you the details.|aɪl sɛnd ju ðə ˈdiːteɪlz|Tôi sẽ gửi thông tin chi tiết cho bạn.|Để đầu lưỡi chạm lợi ở âm /l/ cuối “I’ll”.
Could you share your screen?|kʊd ju ʃɛr jʊr skriːn|Bạn chia sẻ màn hình được không?|Thử đọc chậm cụm /skr/ trong “screen” mà không chèn thêm nguyên âm.
I'm still working on the report.|aɪm stɪl ˈwɝːkɪŋ ɑːn ðə rɪˈpɔːrt|Tôi vẫn đang làm báo cáo.|Đọc nhẹ “re” và nhấn vào “port” trong “report”.
I need one more day.|aɪ niːd wʌn mɔːr deɪ|Tôi cần thêm một ngày.|Nhấn vào “one” và “day” để làm rõ thời hạn.
Thanks for your feedback.|θæŋks fər jʊr ˈfiːdbæk|Cảm ơn góp ý của bạn.|Đặt nhẹ đầu lưỡi giữa hai hàm răng và thổi hơi cho âm /θ/ trong “thanks”.`,
    [
      ['How is the report going?', 'Báo cáo đến đâu rồi?', 5],
      ['How much more time do you need?', 'Bạn cần thêm bao lâu?', 6],
      ['When can we meet tomorrow?', 'Ngày mai chúng ta gặp lúc nào?', 2],
      ['Can you send me the meeting details?', 'Bạn gửi tôi thông tin buổi họp được không?', 3],
    ],
  ),
  lesson(
    'Mua sắm',
    'A1',
    'a clothing store assistant',
    `
How much is this shirt?|haʊ mʌtʃ ɪz ðɪs ʃɝːt|Áo sơ mi này bao nhiêu tiền?|Chu môi nhẹ cho âm /ʃ/ của “shirt”, rồi hơi cong lưỡi khi đọc /ɝː/.
I'm looking for a jacket.|aɪm ˈlʊkɪŋ fər ə ˈdʒækɪt|Tôi đang tìm một chiếc áo khoác.|Nhấn vào âm đầu của “jacket”. Bật âm /dʒ/ có rung.
Do you have this in blue?|du ju hæv ðɪs ɪn bluː|Bạn có mẫu này màu xanh dương không?|Khép môi ở /b/, rồi chạm đầu lưỡi lên lợi ở /l/ trong “blue”.
Can I try it on?|kæn aɪ traɪ ɪt ɑːn|Tôi thử được không?|Đọc liền “try it on”, lướt nhẹ từ âm /aɪ/ sang /ɪ/.
I usually wear a medium.|aɪ ˈjuːʒuəli wɛr ə ˈmiːdiəm|Tôi thường mặc cỡ vừa.|Khi đọc “usually”, thử phát âm /ʒ/ giống /ʃ/ nhưng có rung ở cổ.
It's a bit too small.|ɪts ə bɪt tuː smɔːl|Cái này hơi nhỏ.|Đọc liền /sm/ ở đầu từ “small” với âm /s/ nhẹ.
Do you have a larger size?|du ju hæv ə ˈlɑːrdʒɚ saɪz|Bạn có cỡ lớn hơn không?|Kết thúc “size” bằng /z/ có rung, khác với /s/ ở đầu từ.
I'll take it.|aɪl teɪk ɪt|Tôi lấy cái này.|Nối âm /k/ của “take” với nguyên âm /ɪ/ trong “it”.`,
    [
      ['What are you looking for today?', 'Hôm nay bạn đang tìm gì?', 1],
      ['What size do you wear?', 'Bạn mặc cỡ nào?', 4],
      ['How does it fit?', 'Bạn mặc có vừa không?', 5],
      ['Here is a bigger one. What do you think?', 'Đây là cỡ lớn hơn. Bạn thấy sao?', 7],
    ],
  ),
  lesson(
    'Tại nhà hàng',
    'A2',
    'a restaurant server',
    `
A table for two, please.|ə ˈteɪbəl fər tuː pliːz|Cho tôi một bàn hai người nhé.|Đọc lướt “for” thành /fər/ và nhấn rõ “two”.
Could we see the menu?|kʊd wi siː ðə ˈmɛnjuː|Cho chúng tôi xem thực đơn được không?|Nhấn âm đầu của “menu” rồi đọc âm sau như “you” với /n/ phía trước.
What do you recommend?|wʌt du ju ˌrɛkəˈmɛnd|Bạn gợi ý món gì?|Nhấn mạnh âm cuối “mend” trong “recommend”.
I'll have the grilled chicken.|aɪl hæv ðə ɡrɪld ˈtʃɪkɪn|Cho tôi món gà nướng.|Đọc “grilled” trong một âm tiết, kết thúc nhẹ bằng /d/.
I'm allergic to peanuts.|aɪm əˈlɝːdʒɪk tə ˈpiːnʌts|Tôi bị dị ứng với đậu phộng.|Nhấn âm giữa của “allergic” và bật gọn /k/ ở cuối.
Just water, thanks.|dʒʌst ˈwɔːtɚ θæŋks|Chỉ nước lọc thôi, cảm ơn.|Trong giọng Mỹ, âm /t/ giữa từ “water” thường được vỗ lưỡi rất nhanh.
Everything was delicious.|ˈɛvriθɪŋ wəz dɪˈlɪʃəs|Mọi thứ đều ngon.|Nhấn vào âm giữa của “delicious” và thả lỏng âm cuối.
Could we get the check?|kʊd wi ɡɛt ðə tʃɛk|Cho chúng tôi xin hóa đơn nhé.|Bật nhẹ /tʃ/ ở đầu “check”, rồi chặn hơi gọn ở /k/.`,
    [
      ['How many people are in your party?', 'Nhóm bạn có mấy người?', 0],
      ['What would you like to drink?', 'Bạn muốn uống gì?', 5],
      ['Are you ready to order?', 'Bạn sẵn sàng gọi món chưa?', 3],
      ['How was everything?', 'Bạn thấy bữa ăn thế nào?', 6],
    ],
  ),
  lesson(
    'Làm quen',
    'A1',
    'a new friend',
    `
It's nice to meet you.|ɪts naɪs tə miːt ju|Rất vui được gặp bạn.|Kéo dài /iː/ trong “meet”. Đọc nhẹ “to” để giữ nhịp câu.
My name is Alex.|maɪ neɪm ɪz ˈælɪks|Tên tôi là Alex.|Khép môi khi kết thúc “name” rồi mở nhẹ để nối vào “is”.
Where are you from?|wɛr ɑːr ju frʌm|Bạn đến từ đâu?|Nhấn vào “where” và “from”, hạ giọng ở cuối câu.
I'm from Vietnam.|aɪm frəm ˌviːɛtˈnɑːm|Tôi đến từ Việt Nam.|Đọc nhẹ “from” và nhấn vào âm cuối của “Vietnam”.
What do you do?|wʌt du ju duː|Bạn làm nghề gì?|Đọc nhẹ “do” đầu tiên và kéo dài “do” cuối câu.
I work in design.|aɪ wɝːk ɪn dɪˈzaɪn|Tôi làm trong ngành thiết kế.|Nhấn âm thứ hai trong “design” và đọc chữ s thành /z/.
I love reading books.|aɪ lʌv ˈriːdɪŋ bʊks|Tôi thích đọc sách.|Đọc “books” với âm /ʊ/ ngắn, kết thúc bằng cụm /ks/.
Let's keep in touch.|lɛts kiːp ɪn tʌtʃ|Mình giữ liên lạc nhé.|Nối /p/ ở cuối “keep” với “in” rồi nhấn vào “touch”.`,
    [
      ['Hi! What is your name?', 'Chào bạn! Bạn tên gì?', 1],
      ['Where are you from?', 'Bạn đến từ đâu?', 3],
      ['What do you do for work?', 'Bạn làm nghề gì?', 5],
      ['What do you enjoy doing?', 'Bạn thích làm gì?', 6],
    ],
  ),
  lesson(
    'Đi xe buýt',
    'A1',
    'a bus driver',
    `
Does this bus go downtown?|dʌz ðɪs bʌs ɡoʊ ˌdaʊnˈtaʊn|Xe này có vào trung tâm không ạ?|Đọc “does” với âm cuối /z/, khác với /s/ trong “bus”.
I'm going to the museum.|aɪm ˈɡoʊɪŋ tə ðə mjuˈziːəm|Tôi muốn đến bảo tàng.|Nhấn âm giữa /ziː/ trong “museum”.
How much is the fare?|haʊ mʌtʃ ɪz ðə fɛr|Vé xe bao nhiêu tiền ạ?|Đọc liền “much is” rồi nhấn vào “fare”.
Can I pay in cash?|kən aɪ peɪ ɪn kæʃ|Tôi trả tiền mặt được không?|Mở miệng rộng ở /æ/ rồi chu môi nhẹ khi đọc /ʃ/ trong “cash”.
One ticket, please.|wʌn ˈtɪkɪt pliːz|Cho tôi một vé ạ.|Đọc hai âm /ɪ/ ngắn trong “ticket”, nhấn âm đầu.
Which stop is mine?|wɪtʃ stɑːp ɪz maɪn|Tôi cần xuống ở trạm nào?|Khép hai môi ở cuối “stop” rồi bật nhẹ sang “is”.
Is it far from here?|ɪz ɪt fɑːr frəm hɪr|Từ đây đến đó còn xa không ạ?|Đọc nhẹ “from” để làm nổi bật “far” và “here”.
I'll get off here, thanks.|aɪl ɡɛt ɔːf hɪr θæŋks|Tôi xuống đây, cảm ơn nhé.|Đưa đầu lưỡi ra giữa hai hàm răng khi bắt đầu “thanks”.`,
    [
      ['Where are you headed?', 'Bạn đi đâu?', 1],
      ['How would you like to pay?', 'Bạn muốn thanh toán thế nào?', 3],
      ['How many tickets do you need?', 'Bạn cần mấy vé?', 4],
      ['Are you getting off here or at the next stop?', 'Bạn xuống đây hay ở trạm tiếp theo?', 7],
    ],
  ),
  lesson(
    'Nhận phòng khách sạn',
    'A2',
    'a hotel receptionist',
    `
I'd like to check in.|aɪd laɪk tə tʃɛk ɪn|Tôi muốn nhận phòng.|Nối /k/ cuối “check” với “in”, nhấn vào “in”.
The room is under Lee.|ðə ruːm ɪz ˈʌndɚ liː|Phòng được đặt dưới tên Lee.|Khép môi ở âm /m/ của “room” rồi nối sang “is”.
I'm staying for two nights.|aɪm ˈsteɪɪŋ fər tuː naɪts|Tôi ở hai đêm.|Giữ cả /t/ và /s/ ở cuối “nights”.
Here's my passport.|hɪrz maɪ ˈpæspɔːrt|Hộ chiếu của tôi đây ạ.|Nhấn âm đầu của “passport”, giữ âm /s/ trước /p/.
Is breakfast included?|ɪz ˈbrɛkfəst ɪnˈkluːdɪd|Giá phòng đã bao gồm bữa sáng chưa?|Đọc đuôi “-ed” trong “included” thành một âm tiết /ɪd/.
Could I have a quiet room?|kʊd aɪ hæv ə ˈkwaɪət ruːm|Cho tôi xin phòng yên tĩnh được không?|Đọc “quiet” thành hai âm tiết /kwaɪ/ và /ət/, khác với “quite”.
What time is checkout?|wʌt taɪm ɪz ˈtʃɛkaʊt|Mấy giờ phải trả phòng ạ?|Nhấn âm đầu của danh từ “checkout” và lướt từ /a/ sang /ʊ/ ở âm sau.
Can I leave my bags here?|kən aɪ liːv maɪ bæɡz hɪr|Tôi gửi hành lý ở đây được không?|Đọc “bags” với âm /z/ sau /ɡ/, không thêm âm tiết.`,
    [
      ['Welcome! How can I help?', 'Xin chào! Tôi có thể giúp gì cho bạn?', 0],
      ['What name is the reservation under?', 'Bạn đặt phòng dưới tên gì?', 1],
      ['How long will you be staying?', 'Bạn sẽ ở bao lâu?', 2],
      ['Do you have any room preferences?', 'Bạn có yêu cầu gì về phòng không?', 5],
    ],
  ),
  lesson(
    'Đổi lịch hẹn',
    'A2',
    'a receptionist at a hair salon',
    `
I need to change my appointment.|aɪ niːd tə tʃeɪndʒ maɪ əˈpɔɪntmənt|Tôi cần đổi lịch hẹn.|Đọc nhẹ âm đầu /ə/ rồi nhấn vào “point” trong “appointment”.
It's for a haircut.|ɪts fər ə ˈhɛrkʌt|Tôi đã đặt lịch cắt tóc.|Đọc “for a” thật nhẹ rồi nhấn âm đầu của “haircut”.
I'm booked for Monday morning.|aɪm bʊkt fər ˈmʌndeɪ ˈmɔːrnɪŋ|Tôi có lịch vào sáng thứ Hai.|Đọc “booked” trong một âm tiết với âm cuối /kt/.
I can't make it then.|aɪ kænt meɪk ɪt ðɛn|Lúc đó tôi không đến được.|Nhấn “can’t” để người nghe không nhầm với “can”.
Do you have anything on Friday?|du ju hæv ˈɛniθɪŋ ɑːn ˈfraɪdeɪ|Thứ Sáu còn giờ nào trống không ạ?|Đọc /θ/ không rung dây thanh trong “anything”.
Any time after three works.|ˈɛni taɪm ˈæftɚ θriː wɝːks|Sau ba giờ thì lúc nào cũng được.|Chuyển thẳng từ /θ/ sang /r/ trong “three”, không chèn nguyên âm.
Four thirty would be great.|fɔːr ˈθɝːti wʊd bi ɡreɪt|Bốn giờ rưỡi thì tốt quá.|Nhấn âm đầu của “thirty” để phân biệt với “thirteen”.
Could you text me the details?|kʊd ju tɛkst mi ðə ˈdiːteɪlz|Bạn nhắn cho tôi thông tin lịch hẹn nhé?|Đọc chậm cụm /kst/ ở cuối “text” trước khi nối với “me”.`,
    [
      ['What service did you book?', 'Bạn đã đặt dịch vụ gì?', 1],
      ['When was your original appointment?', 'Lịch hẹn ban đầu của bạn là khi nào?', 2],
      ['What time on Friday would suit you?', 'Thứ Sáu bạn tiện lúc nào?', 5],
      ['How about four thirty?', 'Bốn giờ rưỡi được không?', 6],
    ],
  ),
  lesson(
    'Ở phòng khám',
    'A2',
    'a nurse at a clinic',
    `
I have a sore throat.|aɪ hæv ə sɔːr θroʊt|Tôi bị đau họng.|Chuyển từ /θ/ sang /r/ trong “throat” rồi khép lại bằng /t/.
It started yesterday.|ɪt ˈstɑːrtɪd ˈjɛstɚdeɪ|Tôi bắt đầu thấy đau từ hôm qua.|Đọc “started” thành hai âm tiết, âm sau là /ɪd/.
It hurts when I talk.|ɪt hɝːts wɛn aɪ tɔːk|Tôi thấy đau khi nói.|Đọc rõ /ts/ cuối “hurts”; chữ l trong “talk” không phát âm.
I've had a cough, too.|aɪv hæd ə kɔːf tuː|Tôi còn bị ho nữa.|Chữ “gh” cuối “cough” được đọc là /f/.
I haven't checked my temperature.|aɪ ˈhævənt tʃɛkt maɪ ˈtɛmprətʃɚ|Tôi chưa đo nhiệt độ.|Tập đọc “temperature” theo ba nhịp /tɛm/ – /prə/ – /tʃɚ/.
I'm allergic to penicillin.|aɪm əˈlɝːdʒɪk tə ˌpɛnəˈsɪlɪn|Tôi dị ứng với penicillin.|Nhấn âm thứ hai của “allergic” và âm “sil” trong “penicillin”.
Could you say that more slowly?|kʊd ju seɪ ðæt mɔːr ˈsloʊli|Bạn nói lại chậm hơn được không ạ?|Giữ cụm /sl/ ở đầu “slowly” liền nhau.
Could you write that down for me?|kʊd ju raɪt ðæt daʊn fər miː|Bạn ghi lại giúp tôi được không ạ?|Bắt đầu “write” bằng /r/ và nhấn vào “down”.`,
    [
      ['What brings you in today?', 'Hôm nay bạn đến khám vì vấn đề gì?', 0],
      ['When did it start?', 'Bạn bắt đầu thấy đau từ khi nào?', 1],
      ['Have you noticed any other symptoms?', 'Bạn có thấy triệu chứng nào khác không?', 3],
      ['Are you allergic to any medicines?', 'Bạn có dị ứng với thuốc nào không?', 5],
    ],
  ),
  lesson(
    'Hỏi lại bài trên lớp',
    'B1',
    'an English teacher',
    `
I missed the last part.|aɪ mɪst ðə læst pɑːrt|Em không nghe kịp phần cuối.|Đọc “missed” trong một âm tiết, kết thúc bằng /st/.
Could you go over it again?|kʊd ju ɡoʊ ˈoʊvɚ ɪt əˈɡɛn|Thầy cô giảng lại phần đó được không ạ?|Nối âm /r/ ở cuối “over” với “it”.
What does this phrase mean?|wʌt dʌz ðɪs freɪz miːn|Cụm từ này có nghĩa là gì ạ?|Đọc “ph” trong “phrase” thành /f/ và kết thúc bằng /z/.
Could you give us an example?|kʊd ju ɡɪv ʌs ən ɪɡˈzæmpəl|Thầy cô cho chúng em một ví dụ được không ạ?|Nhấn âm /zæm/ trong “example”, không đọc chữ x thành /ks/.
Can I try it in a sentence?|kən aɪ traɪ ɪt ɪn ə ˈsɛntəns|Em thử đặt câu với cụm đó được không ạ?|Đọc liền “it in a” rồi nhấn âm đầu của “sentence”.
Is that too formal for a text?|ɪz ðæt tuː ˈfɔːrməl fər ə tɛkst|Dùng cách nói đó khi nhắn tin có trang trọng quá không ạ?|Nhấn “too formal” rồi đọc nhẹ “for a”.
I think I get it now.|aɪ θɪŋk aɪ ɡɛt ɪt naʊ|Em nghĩ giờ em hiểu rồi ạ.|Giữ /ŋ/ trước /k/ trong “think”, sau đó nối /k/ với “I”.
Which pages should we review?|wɪtʃ ˈpeɪdʒɪz ʃʊd wi rɪˈvjuː|Chúng em nên ôn những trang nào ạ?|Đọc “pages” với đuôi /ɪz/ và nhấn âm cuối của “review”.`,
    [
      ['Which part did you miss?', 'Em chưa nghe kịp phần nào?', 0],
      ['What would help you understand the phrase?', 'Điều gì sẽ giúp em hiểu cụm từ này?', 3],
      ['Would you like to practice using it?', 'Em có muốn tập dùng cụm từ này không?', 4],
      ['Does it make sense now?', 'Giờ em hiểu rồi chứ?', 6],
    ],
  ),
  lesson(
    'Báo hỏng trong căn hộ',
    'B1',
    'a building manager',
    `
There's a leak under the sink.|ðɛrz ə liːk ˈʌndɚ ðə sɪŋk|Có chỗ rò nước bên dưới bồn rửa.|Phân biệt âm dài /iː/ trong “leak” với âm ngắn /ɪ/ trong “sink”.
I noticed it this morning.|aɪ ˈnoʊtɪst ɪt ðɪs ˈmɔːrnɪŋ|Sáng nay tôi mới để ý thấy.|Nối /t/ cuối “noticed” với “it”, không đọc thêm âm tiết cho “-ed”.
The floor is still wet.|ðə flɔːr ɪz stɪl wɛt|Sàn nhà vẫn còn ướt.|Giữ âm /l/ trong “still” trước khi tròn môi đọc “wet”.
It drips even when the tap is off.|ɪt drɪps ˈiːvən wɛn ðə tæp ɪz ɔːf|Ngay cả khi khóa vòi, nước vẫn nhỏ giọt.|Khép môi ở /p/ rồi thả hơi sang /s/ trong “drips”.
I can send you a photo.|aɪ kən sɛnd ju ə ˈfoʊtoʊ|Tôi có thể gửi ảnh cho bạn.|Đọc nhẹ “can” và nhấn âm đầu của “photo”.
Could someone take a look today?|kʊd ˈsʌmwʌn teɪk ə lʊk təˈdeɪ|Hôm nay có ai qua xem giúp được không?|Nối /k/ của “take” với “a”, đọc “look” với /ʊ/ ngắn.
I'll be home until noon.|aɪl bi hoʊm ənˈtɪl nuːn|Tôi sẽ ở nhà đến trưa.|Nhấn âm thứ hai của “until” rồi kéo dài /uː/ trong “noon”.
Please call before you come over.|pliːz kɔːl bɪˈfɔːr ju kʌm ˈoʊvɚ|Vui lòng gọi cho tôi trước khi qua nhé.|Khép môi ở cuối “come” rồi nối ngay sang “over”.`,
    [
      ['What seems to be wrong?', 'Căn hộ có vấn đề gì vậy?', 0],
      ['When did you first notice it?', 'Bạn phát hiện ra chuyện này khi nào?', 1],
      ['Does it stop when you turn off the tap?', 'Khóa vòi rồi thì nước có ngừng nhỏ không?', 3],
      ['When will you be home today?', 'Hôm nay mấy giờ bạn có nhà?', 6],
    ],
  ),
  lesson(
    'Xử lý đơn hàng thất lạc',
    'B1',
    'a customer support agent',
    `
I'm calling about an online order.|aɪm ˈkɔːlɪŋ əˈbaʊt ən ˌɑːnˈlaɪn ˈɔːrdɚ|Tôi gọi để hỏi về một đơn hàng trực tuyến.|Đọc liền “about an” rồi nhấn vào “order”.
The tracking page says it was delivered.|ðə ˈtrækɪŋ peɪdʒ sɛz ɪt wəz dɪˈlɪvɚd|Trang theo dõi báo là đã giao hàng.|Đọc “says” là /sɛz/, không đọc giống “say” thêm /z/.
I haven't received it yet.|aɪ ˈhævənt rɪˈsiːvd ɪt jɛt|Tôi vẫn chưa nhận được hàng.|Phát âm /v/ rồi nối /d/ cuối “received” với “it”.
I've already checked with my neighbors.|aɪv ɔːlˈrɛdi tʃɛkt wɪð maɪ ˈneɪbɚz|Tôi đã hỏi hàng xóm rồi.|Đọc “neighbors” với /eɪ/ ở âm đầu và /z/ ở cuối.
The address on file is correct.|ði əˈdrɛs ɑːn faɪl ɪz kəˈrɛkt|Địa chỉ lưu trong hệ thống là đúng.|Nhấn âm cuối trong “correct” và giữ cụm /kt/.
Could you check where it was left?|kʊd ju tʃɛk wɛr ɪt wəz lɛft|Bạn kiểm tra giúp xem hàng được để ở đâu nhé?|Nối “where it”, đọc nhẹ “was” rồi nhấn “left”.
I'd prefer a replacement.|aɪd prɪˈfɝː ə rɪˈpleɪsmənt|Tôi muốn được đổi hàng mới hơn.|Nhấn âm sau của “prefer” và âm “place” trong “replacement”.
When can I expect an update?|wɛn kən aɪ ɪkˈspɛkt ən ˈʌpdeɪt|Khi nào tôi sẽ nhận được thông tin mới ạ?|Nhấn âm đầu của danh từ “update”, khác với động từ “update”.`,
    [
      ['What does the tracking page show?', 'Trang theo dõi hiển thị gì?', 1],
      ['Have you asked anyone next door?', 'Bạn đã hỏi nhà bên cạnh chưa?', 3],
      ['Is your delivery address correct?', 'Địa chỉ nhận hàng của bạn có đúng không?', 4],
      ['Would you prefer a refund or a replacement?', 'Bạn muốn được hoàn tiền hay gửi lại hàng?', 6],
    ],
  ),
  lesson(
    'Thương lượng kế hoạch đi chơi',
    'B2',
    'a friend planning a group trip',
    `
I'm all for a weekend away.|aɪm ɔːl fər ə ˈwiːkɛnd əˈweɪ|Mình rất ủng hộ việc đi chơi xa cuối tuần.|Nhấn “all”, lướt nhẹ “for a” rồi nhấn vào “away”.
My only concern is the cost.|maɪ ˈoʊnli kənˈsɝːn ɪz ðə kɔːst|Mình chỉ lo về chi phí thôi.|Nhấn âm thứ hai của “concern” rồi nối /n/ sang “is”.
I'd rather not spend that much.|aɪd ˈræðɚ nɑːt spɛnd ðæt mʌtʃ|Mình không muốn chi nhiều đến thế.|Rung nhẹ dây thanh khi đọc /ð/ trong “rather” và nhấn “not”.
What if we stayed closer to home?|wʌt ɪf wi steɪd ˈkloʊsɚ tə hoʊm|Hay là mình chọn chỗ nghỉ gần nhà hơn nhỉ?|Đọc “closer” với /s/ vì đang so sánh khoảng cách.
We could split the cost of a cabin.|wi kʊd splɪt ðə kɔːst əv ə ˈkæbɪn|Mình có thể chia nhau tiền thuê một căn nhà gỗ.|Đọc liền cụm ba phụ âm /spl/ ở đầu “split”.
That way, nobody feels left out.|ðæt weɪ ˈnoʊbədi fiːlz lɛft aʊt|Như vậy sẽ không ai cảm thấy bị bỏ rơi.|Ngắt nhẹ sau “that way” rồi nối /t/ của “left” với “out”.
Let's see what everyone thinks first.|lɛts siː wʌt ˈɛvriwʌn θɪŋks fɝːst|Mình hỏi ý kiến mọi người trước nhé.|Tập nói chậm phần cuối /ŋks/ trong “thinks” trước khi ghép với “first”.
I can look into a few options tonight.|aɪ kən lʊk ˈɪntu ə fjuː ˈɑːpʃənz təˈnaɪt|Tối nay mình có thể tìm hiểu vài phương án.|Nối /k/ của “look” sang “into” rồi nhấn âm đầu của “options”.`,
    [
      ['How do you feel about a weekend trip?', 'Bạn thấy đi chơi xa cuối tuần thế nào?', 0],
      ['Is there anything you’re worried about?', 'Bạn có băn khoăn gì không?', 1],
      ['How could we make the lodging cheaper?', 'Làm sao để tiết kiệm tiền chỗ ở nhỉ?', 4],
      ['Who can check out some places to stay?', 'Ai có thể tìm hiểu vài chỗ nghỉ?', 7],
    ],
  ),
]
