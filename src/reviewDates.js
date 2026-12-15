// Compare calendar days, not elapsed hours (including short/long DST days).
export function tomorrowCount(ids, schedule, now) {
  const date = new Date(now)
  date.setHours(0, 0, 0, 0)
  const start = date.setDate(date.getDate() + 1)
  const end = date.setDate(date.getDate() + 1)
  return ids.filter(id => {
    const due = schedule[id]?.dueAt
    return due >= start && due < end
  }).length
}
