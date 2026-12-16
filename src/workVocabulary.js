export const workTopics = {
  intro: ['Giới thiệu bản thân', 'Introducing yourself'],
  interview: ['Phỏng vấn', 'Interviews'],
  dev: ['Dev', 'Dev'],
  data: ['Data Scientist', 'Data Scientist'],
  leader: ['Dẫn dắt đội nhóm', 'Leading a team'],
  pm: ['PM: Sản phẩm và Dự án', 'PM: Product and Project'],
  tasks: ['Quản lý công việc', 'Task management'],
}

export function splitExample({ term, example }) {
  const start = example.toLowerCase().indexOf(term.toLowerCase())
  if (start < 0 || !term.trim()) return null
  const end = start + term.length
  if (example.toLowerCase().includes(term.toLowerCase(), end)) return null
  return [example.slice(0, start), example.slice(start, end), example.slice(end)]
}

const normal = text => text.normalize('NFKC').toLowerCase().trim()
  .replace(/[‘’]/gu, "'").replace(/[‐‑]/gu, '-').replace(/\s+/gu, ' ').replace(/[.,!?]+$/u, '').trim()
export const sameExpression = (answer, term) => Boolean(normal(answer)) && normal(answer) === normal(term)
