import React, { useEffect, useState } from 'react'
import { useContent } from './Curriculum.jsx'
import { requestPage, mergePage } from './content.js'
import { useUiText } from './UiLanguage.jsx'

async function readPack(kind, bundled, signal) {
  let result
  const seen = new Set()
  // Bound both the connection time and the number of requests a bad cursor
  // can cause. Read only the open pack (currently at most 5 pages per kind).
  for (let page = 0; page < 8; page++) {
    const next = await requestPage(kind, result?.next, signal)
    result = mergePage(kind, bundled, next, result)
    if (result.next === null) return result
    if (seen.has(result.next)) break
    seen.add(result.next)
  }
  throw Error('Incomplete practice pack')
}

function RemotePack({ sources, children }) {
  const ui = useUiText()
  const [snapshot, setSnapshot] = useState(null)
  useEffect(() => {
    if (snapshot) return
    const controller = new AbortController()
    let active = true
    const timer = setTimeout(() => controller.abort(), 22000)
    const read = async ([kind, bundled]) => {
      try {
        return [kind, await readPack(kind, bundled, controller.signal)]
      } catch {
        return [kind, { content: bundled, skipped: true }]
      }
    }
    Promise.all(Object.entries(sources).map(read)).then(results => {
      if (!active) return
      const data = {}
      let loaded = 0
      let total = 0
      let incomplete = false
      for (const [kind, result] of results) {
        data[kind] = result.content
        total += result.content.length
        loaded += result.loaded?.size || 0
        if (result.skipped) incomplete = true
      }
      // Never replace an exercise, recording target or score mid-session.
      setSnapshot(current => current ?? { data, loaded, total, incomplete })
    })
    return () => {
      active = false
      clearTimeout(timer)
      controller.abort()
    }
  }, [sources, snapshot])

  if (!snapshot) return (
    <div className="contentStatus">
      <span role="status">{ui('Đang tải bài từ máy chủ Speakly…')}</span>
      <button type="button" className="keyLink" onClick={() => setSnapshot({ data: sources })}>
        {ui('Nội dung có sẵn')}
      </button>
    </div>
  )
  const { loaded, total, incomplete } = snapshot
  return <>
    <div className="contentStatus" role="status">
      {loaded ? ui('{count} mục từ máy chủ Speakly', { count: loaded }) : ui('Đang dùng bài có sẵn.')}
      {!!loaded && loaded < total && ' · ' + ui('{count} mục dùng bản có sẵn', { count: total - loaded })}
      {incomplete && ' ' + ui('Một số mục chưa tải được.')}
    </div>
    {children(snapshot.data)}
  </>
}

// The offline route is synchronous and never requests the catalog endpoint.
export function PracticePack({ sources, children }) {
  const { remote } = useContent()
  return remote ? <RemotePack sources={sources}>{children}</RemotePack> : children(sources)
}
