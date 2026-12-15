import { ChevronDown } from 'lucide-react'
import React, { createContext, useContext, useEffect, useMemo, useState } from 'react'
import { DEFAULT_UI_LANGUAGE, UI_LANGUAGE_KEY, normalizeUiLanguage, readUiLanguage, uiText } from './uiLanguage.js'

const languageContext = createContext({
  language: DEFAULT_UI_LANGUAGE,
  setLanguage() {},
  text: (phrase, values) => uiText(DEFAULT_UI_LANGUAGE, phrase, values),
})

export function UiLanguageProvider({ children }) {
  const [language, setCurrent] = useState(() => {
    try {
      return readUiLanguage(window.localStorage)
    } catch {
      return DEFAULT_UI_LANGUAGE
    }
  })
  useEffect(() => {
    document.documentElement.lang = language
  }, [language])
  useEffect(() => {
    function sync(event) {
      if (event.key === null) setCurrent(DEFAULT_UI_LANGUAGE)
      else if (event.key === UI_LANGUAGE_KEY) setCurrent(normalizeUiLanguage(event.newValue))
    }
    window.addEventListener('storage', sync)
    return () => window.removeEventListener('storage', sync)
  }, [])
  const value = useMemo(() => ({
    language,
    setLanguage(next) {
      const nextLanguage = normalizeUiLanguage(next)
      setCurrent(nextLanguage)
      try {
        window.localStorage.setItem(UI_LANGUAGE_KEY, nextLanguage)
      } catch {
        // Language switching still works for this tab if browser storage is disabled.
      }
    },
    text: (phrase, values) => uiText(language, phrase, values),
  }), [language])
  return <languageContext.Provider value={value}>{children}</languageContext.Provider>
}

export function useUiLanguage() {
  return useContext(languageContext).language
}

export function useUiText() {
  return useContext(languageContext).text
}

export function UiLanguagePicker() {
  const { language, setLanguage, text } = useContext(languageContext)
  return (
    <span className="uiLanguageControl">
      <span aria-hidden="true">{language.toUpperCase()}</span>
      <select
        className="uiLanguagePicker"
        aria-label={text('Ngôn ngữ giao diện')}
        value={language}
        onChange={(event) => setLanguage(event.target.value)}
      >
        <option value="vi" lang="vi">Tiếng Việt</option>
        <option value="en" lang="en">English</option>
      </select>
      <ChevronDown aria-hidden="true" size={15} />
    </span>
  )
}
