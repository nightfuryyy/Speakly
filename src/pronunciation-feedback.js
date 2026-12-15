// The WASM alignment scores *target* phones. It cannot tell us a replacement
// sound or which letters produced it. Keep positions in the target phone list.
export function feedbackWords(target, words) {
  if (!words?.length || words.length !== target.words.length ||
      words.some((word, index) => word.text !== target.words[index].text)) return null
  return words.map((word, index) => {
    const phones = word.phones.map(phone => ({
      ipa: phone.ipa,
      status: word.status === 'unclear' ? 'unclear' : phone.status,
    }))
    const practice = phones.flatMap((phone, i) => phone.status === 'practice' ? [i] : [])
    const unclear = phones.findIndex(phone => phone.status === 'unclear')
    // A high whole-word score can mask a lower score on its final consonant.
    // Conversely, never infer a particular sound from a word-only hint.
    const status = practice.length ? 'practice'
      : word.status === 'matched' && unclear !== -1 ? 'unclear' : word.status
    const end = target.words[index].char_span[1]
    const next = target.words[index + 1]?.char_span[0]
    const punctuation = target.text.slice(end, next).trim()
    return { text: word.text, punctuation, status, phones, practice, index }
  })
}

// Short production cues for the current reading set. They describe the goal,
// not what the learner did. Keep the model's original IPA notation.
const cues = {
  'θ': ['Đặt nhẹ đầu lưỡi giữa hai hàm răng, thổi hơi không rung cổ họng như trong “think”.', 'Let air flow past the tongue tip between your teeth, without voicing, as in “think”.'],
  'ð': ['Đặt nhẹ đầu lưỡi giữa hai hàm răng, để hơi đi qua và rung cổ họng như trong “this”.', 'Let air flow past the tongue tip between your teeth with voicing, as in “this”.'],
  'ɪ': ['Thả lỏng môi, nâng nhẹ phần trước lưỡi. Đọc ngắn như trong “sit”.', 'Relax your lips and lift the front of your tongue slightly, as in “sit”.'],
  'i': ['Nâng phần trước lưỡi lên cao, hơi kéo môi sang hai bên như trong “see”.', 'Raise the front of your tongue and spread your lips slightly, as in “see”.'],
  'æ': ['Hạ hàm và giữ lưỡi ở phía trước như trong “cat”.', 'Drop your jaw and keep your tongue forward, as in “cat”.'],
  'ɛ': ['Mở miệng vừa phải, giữ lưỡi ở phía trước như trong “bed”.', 'Open your mouth partway and keep your tongue forward, as in “bed”.'],
  'ʌ': ['Thả lỏng môi, hạ hàm một chút và giữ lưỡi ở giữa miệng như trong “cup”.', 'Relax your lips, lower your jaw slightly and keep your tongue central, as in “cup”.'],
  'ɑ': ['Hạ hàm, giữ môi tự nhiên như khi đọc “hot” theo giọng Mỹ.', 'Drop your jaw and leave your lips unrounded, as in American “hot”.'],
  'ɔ': ['Hạ hàm và hơi tròn môi như trong “law”.', 'Lower your jaw and round your lips slightly, as in “law”.'],
  'ʊ': ['Thả lỏng lưỡi, hơi tròn môi và đọc ngắn như trong “book”.', 'Relax your tongue and round your lips slightly, as in “book”.'],
  'u': ['Nâng lưỡi và tròn môi như trong “blue”.', 'Raise your tongue and round your lips, as in “blue”.'],
  'ə': ['Giữ lưỡi ở giữa miệng, thả lỏng môi và hàm.', 'Relax your lips and jaw, with your tongue in the middle of your mouth.'],
  'ɜ˞': ['Nâng phần giữa lưỡi, không chạm vòm miệng, như trong “bird”.', 'Raise the middle of your tongue without touching the roof of your mouth, as in “bird”.'],
  'aɪ': ['Mở miệng rồi nâng dần phần trước lưỡi, liền một nhịp như trong “my”.', 'Start open and glide up toward the front of your mouth, as in “my”.'],
  'eɪ': ['Nâng dần phần trước lưỡi và khép hàm nhẹ như trong “day”.', 'Lift the front of your tongue as your jaw closes slightly, as in “day”.'],
  'aʊ': ['Mở miệng rồi tròn môi dần, liền một nhịp như trong “now”.', 'Start open and gradually round your lips, as in “now”.'],
  'oʊ': ['Tròn môi rồi khép miệng dần, liền một nhịp như trong “go”.', 'Round your lips and glide toward a smaller opening, as in “go”.'],
  'ɔɪ': ['Bắt đầu với môi tròn rồi thả môi và nâng phần trước lưỡi như trong “boy”.', 'Start with rounded lips, then relax them and lift the front of your tongue, as in “boy”.'],
  'ɹ': ['Hơi tròn môi, nâng lưỡi nhưng không chạm vòm miệng như trong “red”.', 'Round your lips slightly and lift your tongue without touching the roof of your mouth, as in “red”.'],
  'l': ['Chạm đầu lưỡi vào gờ lợi sau răng trên, để hơi đi qua hai bên lưỡi.', 'Touch the ridge behind your upper teeth with the tongue tip and let air pass around the sides.'],
  'l̴': ['Nâng phần sau lưỡi như khi đọc âm cuối của “feel”.', 'Lift the back of your tongue, as at the end of “feel”.'],
  'ŋ': ['Áp phần sau lưỡi vào vòm mềm, để hơi đi qua mũi như ở cuối “sing”.', 'Lift the back of your tongue to the soft palate and let air through your nose, as in “sing”.'],
  'n': ['Chạm đầu lưỡi vào gờ lợi sau răng trên và để hơi đi qua mũi.', 'Touch the ridge behind your upper teeth with the tongue tip and let air through your nose.'],
  'm': ['Khép hai môi và để hơi đi qua mũi như trong “more”.', 'Close both lips and let air through your nose, as in “more”.'],
  't': ['Chạm đầu lưỡi vào gờ lợi sau răng trên, chặn luồng hơi trong chốc lát.', 'Briefly stop the airflow with your tongue tip on the ridge behind your upper teeth.'],
  'd': ['Chạm nhanh đầu lưỡi vào gờ lợi sau răng trên như trong “day”.', 'Briefly touch the ridge behind your upper teeth with your tongue tip, as in “day”.'],
  'k': ['Nâng phần sau lưỡi chạm vòm mềm để chặn hơi như trong “key”.', 'Use the back of your tongue to stop air at the soft palate, as in “key”.'],
  'g': ['Chặn hơi bằng phần sau lưỡi và bật âm như trong “go”.', 'Stop the airflow with the back of your tongue, as in “go”.'],
  'p': ['Khép hai môi để chặn hơi trong chốc lát như trong “pen”.', 'Close both lips briefly to stop the air, as in “pen”.'],
  'b': ['Khép hai môi rồi bật âm như trong “bus”.', 'Close both lips, then release as in “bus”.'],
  's': ['Đưa lưỡi sát gờ lợi sau răng trên, để hơi rít nhẹ như trong “see”.', 'Let air hiss through a narrow gap just behind your upper teeth, as in “see”.'],
  'z': ['Giữ vị trí lưỡi như khi đọc /s/ nhưng thêm rung ở cổ họng như trong “zoo”.', 'Make the /s/ shape and add voicing, as in “zoo”.'],
  'ʃ': ['Hơi tròn môi và đẩy hơi qua khe hẹp như ở đầu “ship”.', 'Round your lips slightly and let air flow as at the start of “ship”.'],
  'ʒ': ['Giữ vị trí lưỡi như khi đọc /ʃ/ nhưng thêm rung ở cổ họng như trong “vision”.', 'Make the /ʃ/ shape and add voicing, as in “vision”.'],
  'dʒ': ['Chặn rồi nhả hơi có rung thành một âm liền như ở đầu “job”.', 'Stop the air briefly and release with voicing in one sound, as in “job”.'],
  'tʃ': ['Chặn rồi nhả hơi thành một âm liền như ở đầu “chair”.', 'Briefly stop the air and release it in one sound, as in “chair”.'],
  'v': ['Chạm nhẹ răng trên vào môi dưới, thổi hơi có rung như trong “very”.', 'Rest your upper teeth lightly on your lower lip and add voicing, as in “very”.'],
  'f': ['Chạm nhẹ răng trên vào môi dưới và thổi hơi như trong “fine”.', 'Rest your upper teeth lightly on your lower lip and let air flow, as in “fine”.'],
  'h': ['Thả lỏng cổ họng, đẩy hơi nhẹ như ở đầu “home”.', 'Keep your throat relaxed and let air out gently, as in “home”.'],
  'w': ['Tròn môi rồi chuyển ngay sang nguyên âm như trong “we”.', 'Round your lips and glide into the vowel, as in “we”.'],
  'j': ['Nâng phần trước lưỡi rồi chuyển ngay sang nguyên âm như trong “yes”.', 'Lift the front of your tongue and glide into the vowel, as in “yes”.'],
}

export function pronunciationCue(ipa, language) {
  // Equivalent symbols in the broad US IPA drills and the alignment model.
  const key = ipa === 'ɝ' ? 'ɜ˞' : ipa === 'ɡ' ? 'g' : ipa
  return cues[key]?.[language === 'en' ? 1 : 0]
}
