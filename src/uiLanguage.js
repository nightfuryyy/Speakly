import english from './ui-en.json' with { type: 'json' }

export const UI_LANGUAGE_KEY = 'speakly-ui-language'
export const DEFAULT_UI_LANGUAGE = 'vi'

export function normalizeUiLanguage(value) {
  return value === 'en' ? 'en' : DEFAULT_UI_LANGUAGE
}

export function readUiLanguage(storage) {
  try {
    return normalizeUiLanguage(storage.getItem(UI_LANGUAGE_KEY))
  } catch {
    return DEFAULT_UI_LANGUAGE
  }
}

export function uiText(language, phrase, values) {
  const message = language === 'en' && Object.hasOwn(english, phrase) ? english[phrase] : phrase
  return typeof message === 'string' && values
    ? message.replace(/\{([A-Za-z][A-Za-z0-9_]*)\}/g, (match, name) =>
        Object.hasOwn(values, name) ? String(values[name]) : match,
      )
    : message
}
