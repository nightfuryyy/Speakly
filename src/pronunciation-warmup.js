// Reading owns the download, not the individual recorder (which is keyed by
// sentence). Only the panel subscribes, so byte reports don't redraw the lesson.
export function createPronunciationWarmup() {
  const listeners = new Set()
  let controller, snapshot = null, running = false
  function publish(next) {
    snapshot = next
    for (const listener of listeners) listener()
  }

  function stop() {
    controller?.abort()
    running = false
    publish(null)
  }

  function schedule() {
    controller = new AbortController()
    const { signal } = controller
    let frame, idle, timer

    function clearSchedule() {
      window.removeEventListener('load', scheduleFrame)
      document.removeEventListener('visibilitychange', scheduleFrame)
      window.cancelAnimationFrame(frame)
      window.cancelIdleCallback?.(idle)
      window.clearTimeout(timer)
    }
    function scheduleFrame() {
      clearSchedule()
      if (signal.aborted) return
      if (document.readyState !== 'complete') return window.addEventListener('load', scheduleFrame)
      if (document.hidden) return document.addEventListener('visibilitychange', scheduleFrame)
      // Leave the first paint to the lesson, even on a client-side navigation.
      frame = window.requestAnimationFrame(() => {
        if (window.requestIdleCallback) idle = window.requestIdleCallback(start, { timeout: 1500 })
        else timer = window.setTimeout(start, 80)
      })
    }
    async function start() {
      if (signal.aborted) return
      if (document.hidden) return scheduleFrame()
      const connection = window.navigator.connection
      if (connection?.saveData || connection?.metered) return publish({ stage: 'manual' })
      try {
        const { warmPronunciation } = await import('./pronunciation-client.js')
        if (signal.aborted) return
        if (document.hidden) return scheduleFrame()
        running = true
        publish({ stage: 'checking' })
        const result = await warmPronunciation(signal, publish)
        if (!signal.aborted) publish({ stage: result.status === 'ready' ? 'ready' : 'manual' })
      } catch {
        // A speculative failure must not show a scoring error or block retry.
        if (!signal.aborted) publish({ stage: 'manual' })
      } finally {
        if (!signal.aborted) running = false
      }
    }
    signal.addEventListener('abort', clearSchedule, { once: true })
    scheduleFrame()
    return stop
  }

  return {
    schedule,
    getSnapshot: () => snapshot,
    subscribe(listener) {
      listeners.add(listener)
      return () => listeners.delete(listener)
    },
    // A user check takes precedence over a scheduled or still-importing warmup.
    // Once the worker starts the check can join its in-flight request instead.
    beforeCheck() { if (!running) stop() },
    cancel() { stop(); publish({ stage: 'manual' }) },
  }
}
