import { createContext, useContext, useLayoutEffect, useState, type ReactNode } from 'react';
import { isLocale, localePreferenceKey, preferredLocale, translator, type Locale } from './localization';

const LocaleContext = createContext({ locale: 'en' as Locale, setLocale: (_locale: Locale) => {} });

export function browserLocale(): Locale {
  try {
    const saved = localStorage.getItem(localePreferenceKey);
    if (isLocale(saved)) return saved;
  } catch {
    // A browser with disabled storage can still use its language preference.
  }
  return preferredLocale([...(navigator.languages ?? []), navigator.language]);
}

export function LocaleProvider({ initial, children }: { initial: Locale; children: ReactNode }) {
  const [locale, updateLocale] = useState(initial);
  useLayoutEffect(() => { document.documentElement.lang = locale; }, [locale]);

  function setLocale(next: Locale) {
    updateLocale(next);
    try { localStorage.setItem(localePreferenceKey, next); } catch { /* Keep the selection for this session. */ }
  }

  return <LocaleContext.Provider value={{ locale, setLocale }}>{children}</LocaleContext.Provider>;
}

export function useLocale() {
  return useContext(LocaleContext);
}

export function useTranslate() {
  return translator(useLocale().locale);
}
