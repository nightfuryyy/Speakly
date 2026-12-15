const pairs = rows => rows.map(([en, vi, answer, answerVi]) => ({ en, vi, answer, answerVi }))

export const interview = {
  title: 'Phỏng vấn chăm sóc khách hàng',
  role: 'Nhà tuyển dụng',
  learner: 'Ứng viên',
  goal: 'Nêu cách xử lý một khiếu nại và kết quả.',
  turns: pairs([
    ['Tell me about a difficult call.', 'Hãy kể về một cuộc gọi khó xử.',
      'A customer called about a missing order.', 'Một khách hàng gọi vì chưa nhận được đơn hàng.'],
    ['How did you help?', 'Bạn đã hỗ trợ thế nào?',
      'I checked the address and arranged a replacement.', 'Tôi kiểm tra địa chỉ và sắp xếp gửi hàng thay thế.'],
    ['How did it turn out?', 'Kết quả thế nào?',
      'The order arrived the next morning.', 'Sáng hôm sau khách đã nhận được hàng.'],
  ]),
}

export const colleagues = {
  title: 'Dời lịch họp',
  role: 'Đồng nghiệp',
  learner: 'Người tổ chức',
  goal: 'Chốt giờ họp mới và gửi lại lời mời.',
  turns: pairs([
    ['Are we still meeting at two?', 'Mình vẫn họp lúc hai giờ chứ?',
      'Could we move it to three?', 'Dời sang ba giờ được không?'],
    ['I have a call then. What about four?', 'Lúc đó mình có cuộc gọi. Bốn giờ thì sao?',
      'Four works for me.', 'Bốn giờ mình rảnh.'],
    ['Can we use the same room?', 'Mình vẫn dùng phòng cũ được chứ?',
      'Yes, it’s free until five.', 'Được, phòng trống đến năm giờ.'],
    ['Could you send an updated invite?', 'Bạn gửi lại lời mời họp được không?',
      'Sure, I’ll send it now.', 'Được, mình gửi ngay.'],
  ]),
}
