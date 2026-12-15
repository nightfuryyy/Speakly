import React, { useEffect, useState } from 'react'
import { restoreBackup } from './backup.js'
import { localProgress, progressGroups, validProgress, validRevision, validScope } from './progress.js'
import { useUiText } from './UiLanguage.jsx'

// This client is only for the authenticated Sites adapter. Static, standalone
// and portable builds keep all existing local behavior, with no background I/O.
const supported = () => location.protocol === 'https:' &&
  location.hostname.endsWith('.chatgpt.site') && !window.speaklyAudio
const key = 'speakly-progress-tab-v1'
const validCursor = value => validScope(value?.scope) &&
  (value.revision === null || validRevision(value.revision))
const same = (a, b) => a?.scope === b?.scope && a?.revision === b?.revision
const idle = { status: 'idle' }
const labels = {
  idle: 'Tiến độ đang lưu trên trình duyệt này.',
  disabled: 'Máy chủ chưa bật lưu tiến độ. Bạn vẫn có thể xuất bản sao lưu bên dưới.',
  'sign-in': 'Đăng nhập để lưu tiến độ riêng theo tài khoản.',
  checking: 'Đang kiểm tra bản lưu…',
  ready: 'Chưa có bản lưu trên máy chủ Speakly.',
  exists: 'Có bản lưu trên máy chủ Speakly. Chọn bản bạn muốn dùng.',
  saving: 'Đang lưu lên máy chủ Speakly…',
  active: 'Đã bật tự lưu lên máy chủ Speakly trên tab này.',
  saved: 'Đã lưu lên máy chủ Speakly. Tự lưu đang bật trên tab này.',
  changed: 'Tài khoản hoặc bản lưu đã thay đổi. Đã dừng tự lưu để tránh ghi đè.',
  offline: 'Chưa thể đồng bộ. Dữ liệu trên trình duyệt vẫn được giữ nguyên.',
  invalid: 'Không đồng bộ được dữ liệu này. Hãy kiểm tra bộ nhớ và xuất bản sao lưu.',
}

// Session storage contains only a scope check and a revision, never credentials
// or snapshots. The server identifies the owner separately on every operation.
function createSync(show) {
  let cursor, linked = false, inflight, timer, dirty = false
  function remember() {
    sessionStorage.setItem(key, JSON.stringify(cursor))
  }
  function stop(status = 'idle') {
    linked = dirty = false
    clearTimeout(timer)
    inflight?.abort()
    inflight = cursor = null
    try { sessionStorage.removeItem(key) } catch {}
    show({ status })
  }
  async function exchange(body) {
    const controller = new AbortController()
    inflight = controller
    const timeout = setTimeout(() => controller.abort(), 9000)
    try {
      const res = await fetch('/__speakly/progress', {
        method: body ? 'PUT' : 'GET', credentials: 'same-origin', cache: 'no-store',
        redirect: 'error', referrerPolicy: 'no-referrer', signal: controller.signal,
        headers: { 'x-speakly': 'progress', ...(body && { 'Content-Type': 'application/json' }) },
        ...(body && { body: JSON.stringify(body) }),
      })
      if (!res.ok) throw Error([401, 409].includes(res.status) ? 'changed' : 'offline')
      if (!res.headers.get('content-type')?.startsWith('application/json')) throw Error()
      const result = await res.json()
      if (inflight !== controller || controller.signal.aborted) throw Error()
      if (['sign-in', 'disabled'].includes(result.status)) {
        stop(result.status)
        return
      }
      if (!validCursor(result) || (body
        ? result.scope !== body.scope || !result.revision
        : result.revision === null ? result.data !== null : !validProgress(result.data))) throw Error()
      return result
    } catch (error) {
      if (inflight === controller) stop(error.message === 'changed' ? 'changed' : 'offline')
    } finally {
      clearTimeout(timeout)
      if (inflight === controller) inflight = null
    }
  }
  async function save() {
    if (!linked || inflight) return
    dirty = false
    let data
    try {
      data = localProgress()
      if (!data && cursor.revision) throw Error()
    } catch { return stop('invalid') }
    if (!data) return show({ status: 'active' })
    show({ status: 'saving' })
    const result = await exchange({ ...cursor, data })
    if (!result || !linked) return
    cursor = { scope: result.scope, revision: result.revision }
    try { remember() } catch { return stop('invalid') }
    show({ status: 'saved' })
    if (dirty) changed()
  }
  function changed() {
    if (!linked && !inflight) return
    dirty = true
    clearTimeout(timer)
    if (linked) timer = setTimeout(save, 1000)
  }
  async function check(previous) {
    if (inflight || linked) return
    show({ status: 'checking' })
    const result = await exchange()
    if (!result) return
    cursor = { scope: result.scope, revision: result.revision }
    if (!previous) return show({ status: result.data ? 'exists' : 'ready' })
    if (!same(cursor, previous)) return stop('changed')
    // Never restore or push different data silently after reload, even if
    // another tab modified or cleared localStorage while this tab was closed.
    try {
      const local = localProgress()
      if (JSON.stringify(local, sortedKeys) !== JSON.stringify(result.data, sortedKeys))
        return stop('changed')
    } catch { return stop('invalid') }
    linked = true
    show({ status: 'active' })
  }
  function start(confirm) {
    if (!cursor || inflight || linked || (cursor.revision && !confirm())) return
    try { remember() } catch { return stop('invalid') }
    linked = true
    void save()
  }
  async function restore(confirm) {
    if (!cursor?.revision || inflight || linked) return
    show({ status: 'checking' })
    const fresh = await exchange()
    if (!fresh) return
    if (!same(cursor, fresh)) return stop('changed')
    if (!confirm()) return show({ status: 'exists' })
    try {
      restoreBackup(Object.entries(fresh.data))
      stop()
      location.reload()
    } catch { stop('invalid') }
  }
  function attach() {
    if (!supported()) return
    const outside = event => {
      if ((linked || inflight) && (!event.key || progressGroups.includes(event.key))) stop('changed')
    }
    window.addEventListener('speakly-progress', changed)
    window.addEventListener('storage', outside)
    try {
      const prior = JSON.parse(sessionStorage.getItem(key))
      if (validCursor(prior)) void check(prior)
    } catch {}
    return () => {
      window.removeEventListener('speakly-progress', changed)
      window.removeEventListener('storage', outside)
      clearTimeout(timer)
      inflight?.abort()
      inflight = null
    }
  }
  return { attach, start, restore, stop, check: () => check() }
}

// TiDB JSON can return object keys in a different order.
function sortedKeys(_, value) {
  return value && Object.getPrototypeOf(value) === Object.prototype
    ? Object.fromEntries(Object.keys(value).sort().map(name => [name, value[name]])) : value
}

export function useProgressSync() {
  const [state, show] = useState(idle)
  const [actions] = useState(() => createSync(show))
  useEffect(actions.attach, [actions])
  return { ...state, ...actions }
}

export function ProgressSync({ sync }) {
  const ui = useUiText()
  if (!supported()) return null
  const { status } = sync
  const connected = ['active', 'saving', 'saved'].includes(status)
  return (
    <section className="card detail dataBackup" aria-label={ui('Lưu trên máy chủ Speakly')}>
      <h2>{ui('Lưu trên máy chủ Speakly')}</h2>
      <p>{ui('Tùy chọn theo tài khoản: tiến độ, câu đã lưu, lịch ôn, tốc độ nghe, điểm nghe chép, bài hoàn tất và lộ trình 5 phút. Không gồm bản thu, câu trả lời, hồ sơ, flashcard hay API key.')}</p>
      <p role="status">{ui(labels[status])}</p>
      <div className="dataBackupActions">
        {connected ? (
          <button className="bordered" onClick={() => sync.stop()}>{ui('Tắt tự lưu')}</button>
        ) : status === 'sign-in' ? (
          <a className="bordered" target="_top" href="/signin-with-chatgpt?return_to=/%23tien-do">{ui('Đăng nhập bằng ChatGPT')}</a>
        ) : ['ready', 'exists'].includes(status) ? (
          <>
            <button className="bordered" onClick={() => sync.start(() =>
              window.confirm(ui('Thay thế bản trên máy chủ Speakly bằng tiến độ trên thiết bị này và bật tự lưu trên tab này?')))}>
              {ui(status === 'exists' ? 'Dùng bản trên máy và bật tự lưu' : 'Bật tự lưu trên tab này')}
            </button>
            {status === 'exists' && <button className="bordered" onClick={() => sync.restore(() =>
              window.confirm(ui('Khôi phục từ máy chủ Speakly và tải lại trang? Dữ liệu trong bản lưu sẽ thay thế các nhóm tương ứng trên trình duyệt này. Các nhóm khác được giữ nguyên.')))}>
              {ui('Khôi phục từ máy chủ Speakly')}
            </button>}
          </>
        ) : status !== 'checking' && (
          <button className="bordered" onClick={sync.check}>{ui('Kiểm tra bản lưu trên máy chủ')}</button>
        )}
      </div>
    </section>
  )
}
