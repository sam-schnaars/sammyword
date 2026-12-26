// Pixel (default) or Sleek, remembered per device. index.html applies the saved
// choice before the first paint so there's no flash; Sleek's styles live in
// sleek.css under html[data-theme='sleek'], and pixel.css only applies without it.
// Mirrors `Theme` in ios/SammyWordMessages/Theme.swift ("sw-theme").
const KEY = 'sw-theme'

export function getTheme() {
  try {
    return localStorage.getItem(KEY) === 'sleek' ? 'sleek' : 'pixel'
  } catch {
    return 'pixel'
  }
}

export function setTheme(t) {
  const theme = t === 'sleek' ? 'sleek' : 'pixel'
  try {
    localStorage.setItem(KEY, theme)
  } catch {
    /* storage blocked */
  }
  if (theme === 'sleek') document.documentElement.dataset.theme = 'sleek'
  else delete document.documentElement.dataset.theme
}
