import React, { lazy, Suspense } from 'react'
import { useUiLanguage, useUiText } from './UiLanguage.jsx'

function Unavailable() {
  const en = useUiLanguage() === 'en'
  return (
    <div role="alert">
      <p>{en
        ? 'Could not load this section. Check your connection and reload the page.'
        : 'Không tải được mục này. Kiểm tra kết nối rồi tải lại trang.'}</p>
      <button type="button" className="bordered" onClick={() => location.reload()}>
        {en ? 'Reload page' : 'Tải lại trang'}
      </button>
    </div>
  )
}

// Create once at module scope, not on each render. Browsers can cache failed
// imports; a user-initiated reload gets the current asset URLs after a deploy.
export function lazySection(load, name) {
  const Section = lazy(() => load().then(
    module => ({ default: module[name] }),
    () => ({ default: Unavailable }),
  ))
  return function LazySection(props) {
    const ui = useUiText()
    return (
      <Suspense fallback={<p className="preparing" role="status" data-section-loading>{ui('Đang tải…')}</p>}>
        <Section {...props} />
      </Suspense>
    )
  }
}
