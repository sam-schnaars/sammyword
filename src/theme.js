// Sleek is the only look (Sam, 2026-12-26). index.html sets it before the first
// paint; sleek.css styles everything under html[data-theme='sleek'] on top of
// the pixel base styles. Mirrors `Look` in ios/SammyWordMessages/Sleek.swift.
export function getTheme() {
  return 'sleek'
}

export function setTheme() {
  document.documentElement.dataset.theme = 'sleek'
}
