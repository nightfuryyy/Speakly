// The second story in each pair stays out of the topic picker and the practice outline.
export const storyPairs = [
  [
    { title: ['Một lần đổi kế hoạch', 'A change of plans'],
      prompt: 'Tell a friend about a time you had to change your plans.',
      points: ['What was the plan?', 'What went wrong?', 'What did you do instead?'] },
    { title: ['Một lần giúp người lạ', 'Helping a stranger'],
      prompt: 'Tell a new colleague about a time you helped someone you did not know.',
      points: ['Where were you?', 'What did they need?', 'How did things turn out?'] },
  ],
  [
    { title: ['Một kỹ năng mới', 'A new skill'],
      prompt: 'Tell a classmate how you learned a new skill.',
      points: ['Why did you start?', 'What was difficult?', 'What helped you improve?'] },
    { title: ['Một nơi đáng ghé thăm', 'A place worth visiting'],
      prompt: 'Recommend a place you know to a visitor.',
      points: ['Where is it?', 'What can they do there?', 'What should they bring?'] },
  ],
  [
    { title: ['Một lần làm việc nhóm', 'Working as a team'],
      prompt: 'Describe a time your team had to solve a problem.',
      points: ['What was at stake?', 'What was your role?', 'What changed as a result?'] },
    { title: ['Một thói quen đáng giữ', 'A habit worth keeping'],
      prompt: 'Tell a friend about a small habit that makes your day easier.',
      points: ['What do you do?', 'How did you start?', 'What difference does it make?'] },
  ],
  [
    { title: ['Một món ăn đáng nhớ', 'A memorable meal'],
      prompt: 'Tell a friend about a meal you still remember.',
      points: ['Who was there?', 'What did you eat?', 'Why was it special?'] },
    { title: ['Một cuộc hẹn suýt lỡ', 'Almost missing an appointment'],
      prompt: 'Describe a time you nearly missed an appointment.',
      points: ['Where were you going?', 'What delayed you?', 'How did you handle it?'] },
  ],
]

export const retellTimes = { standard: [240, 180, 120], gentle: [30, 30] }

export function clockText(seconds) {
  return Math.floor(seconds / 60) + ':' + String(seconds % 60).padStart(2, '0')
}

// A timed round may finish early, but not before it actually starts.
export function elapsedSeconds(start, now, duration) {
  return Math.min(duration, Math.max(0, Math.floor((now - start) / 1000)))
}

// These are explicit speech acts, never a guess at what the learner recorded.
// Only a relevant question unlocks the partner's constraint; a viable proposal
// still needs a concrete read-back before both parties agree.
const yes = (line, reply) => ({ line, reply, advances: true })
const retry = (line, reply) => ({ line, reply, advances: false })
const vague = retry('Great, thanks!', 'Could you repeat what we agreed on so I can check?')

export const gapScenes = [
  {
    title: ['Hẹn phỏng vấn', 'Schedule an interview'],
    rounds: [
      {
        brief: ['Bạn tuyển dụng. Hôm nay bạn chỉ rảnh sau 2 giờ chiều.', 'You are the recruiter. You are only free after 2 pm today.'],
        opening: 'Hi! Could we arrange my interview for today?',
        ask: [
          retry('Would you like directions?', 'Thanks, I know the building. We still need to pick a time.'),
          yes('What times work for you?', 'I can come at noon or at 3 pm. My shift starts at 4 pm.'),
          retry('Have you sent your CV?', 'Yes, I have. Can we talk about the time?'),
        ],
        plan: [
          retry('Can we meet at noon?', 'That works for me, but are you free that early?'),
          retry('Would 5 pm work?', 'My shift starts at four. I need an earlier time.'),
          yes('How about 3 pm?', 'That works. Could you confirm the interview time?'),
        ],
        confirm: [
          yes('So your interview is today at 3 pm, right?', 'Yes, see you at three today!'),
          vague,
          retry('Just to check, we said 5 pm?', 'That is during my shift. What was the earlier time we picked?'),
        ],
      },
      {
        brief: ['Bạn ứng tuyển. Bạn chỉ có thể phỏng vấn trực tuyến.', 'You are the candidate. You can only interview online.'],
        opening: 'Thanks for applying. We have a few slots left this week.',
        ask: [
          yes('Which slots are available for a video call?', 'Tuesday is in person only. We can do a video call on Thursday morning.'),
          retry('What should I wear?', 'Smart casual is fine. Which kind of interview do you need?'),
          retry('Is there parking?', 'There is. Would you like to check the interview options first?'),
        ],
        plan: [
          yes('Could we have a video call on Thursday morning?', 'That works for us. Please confirm the day and format.'),
          retry('Can I come in on Tuesday?', 'We can do that in person. Can you travel here?'),
          retry('Could we meet online on Tuesday?', 'Tuesday is for in-person interviews only.'),
        ],
        confirm: [
          vague,
          retry('So I should come to the office on Thursday morning?', 'We agreed not to meet in person. Can you confirm the format?'),
          yes('Just to confirm, a video call on Thursday morning?', 'Exactly. I will send the link.'),
        ],
      },
    ],
  },
  {
    title: ['Đặt bữa trưa', 'Order lunch'],
    rounds: [
      {
        brief: ['Bạn đặt bữa trưa cho cả hai. Mỗi suất tối đa 12 đô.', 'You are ordering lunch for two. Your budget is $12 per person.'],
        opening: 'Could we order the same dish for both of us?',
        ask: [
          retry('Where should we sit?', 'By the window. We still need to choose a dish.'),
          retry('Do we have enough time?', 'Yes, we have an hour. What can we both eat?'),
          yes('Is there anything you do not eat?', 'I do not eat meat or fish. Vegetables and tofu are fine.'),
        ],
        plan: [
          retry('How about the $9 chicken soup?', 'I do not eat chicken. Is there a vegetarian option?'),
          yes('How about the $12 tofu salad?', 'I like that idea. Could you check the order and price?'),
          retry('What about the $15 vegetable curry?', 'It sounds lovely. Is that within your budget?'),
        ],
        confirm: [
          retry('So two chicken soups at $9 each?', 'Not chicken, remember? Which vegetarian dish did we pick?'),
          yes('Two tofu salads at $12 each, right?', 'Exactly. That is $24 for both of us.'),
          vague,
        ],
      },
      {
        brief: ['Bạn là khách. Bạn muốn một món nóng.', 'You are the guest. You want a hot dish.'],
        opening: 'Lunch is on me this time. What would you like?',
        ask: [
          yes('How much can we spend per person?', 'I can spend up to eight dollars on each meal.'),
          retry('Do you come here often?', 'Every week. Let’s decide how much to spend today.'),
          retry('Can I sit here?', 'Of course. What would you like to order?'),
        ],
        plan: [
          retry('How about a cold sandwich for $5?', 'That is affordable, but would you enjoy a cold lunch?'),
          retry('Could I get the hot pasta for $10?', 'That costs more than I can spend.'),
          yes('Could I have the hot soup for $7?', 'Sure. What should I order for you?'),
        ],
        confirm: [
          vague,
          yes('The hot soup for $7, please.', 'One hot soup for seven dollars. Got it!'),
          retry('The hot pasta for $10, please.', 'We picked a cheaper dish. Can you check?'),
        ],
      },
    ],
  },
  {
    title: ['Chọn phòng họp', 'Choose a meeting room'],
    rounds: [
      {
        brief: ['Bạn đặt phòng cho 10 người.', 'You are booking a room for ten people.'],
        opening: 'I will be giving the presentation. Could you reserve a room?',
        ask: [
          yes('What equipment will you need?', 'I need a projector to show the slides.'),
          retry('Will we serve coffee?', 'Yes, but I also need something for my slides.'),
          retry('Who wrote the report?', 'My team did. Can we talk about the room setup?'),
        ],
        plan: [
          yes('How about Room A with twelve seats and a projector?', 'Perfect. Can you confirm the room and equipment?'),
          retry('Room B has six seats and a projector. Is that OK?', 'Will the whole group fit?'),
          retry('Could we use Room C with twelve seats but no projector?', 'How would I show my slides?'),
        ],
        confirm: [
          retry('Room B with six seats, right?', 'We need a larger room. Which one did we agree on?'),
          vague,
          yes('So we are booking Room A with a projector, right?', 'Yes, Room A with a projector. Thank you!'),
        ],
      },
      {
        brief: ['Bạn thuyết trình. Bạn cần phòng yên tĩnh để ghi hình.', 'You are presenting. You need a quiet room to record the talk.'],
        opening: 'I can book a room for your talk. What do you need to know?',
        ask: [
          retry('Can we share the slides?', 'Yes. We still need to choose a room.'),
          yes('Which rooms are available?', 'Only Room B and Room C are free. Room A is booked.'),
          retry('Who will introduce me?', 'I will. Shall we look at the rooms?'),
        ],
        plan: [
          retry('How about quiet Room A?', 'Room A has already been booked.'),
          yes('Could we use quiet Room C?', 'Good choice. Could you confirm the room and why you need it?'),
          retry('Shall we take Room B next to the noisy café?', 'It is free, but will the background noise be a problem?'),
        ],
        confirm: [
          yes('So Room C for a quiet recording, correct?', 'Correct. I will reserve Room C.'),
          vague,
          retry('Room B next to the café for the recording?', 'The café would be noisy. Which room did we pick?'),
        ],
      },
    ],
  },
]
