// Screenplay: a shared, Google-Docs-style screenplay written together a few
// lines a day. Logic + client for /api/scripts. Mirrors
// ios/SammyWordMessages/Screenplay.swift (same kinds, Enter/Tab rules,
// auto-detection, author colors and day number).
import { getClientId } from './leaderboard.js'

// Line kinds, in Tab order. `next` is what Enter makes after a line of this kind.
export const KINDS = {
  s: { label: 'Scene', short: 'SCENE', next: 'a', placeholder: 'INT. LOCATION - DAY' },
  a: { label: 'Action', short: 'ACTION', next: 'a', placeholder: 'What we see.' },
  c: { label: 'Character', short: 'CHAR', next: 'd', placeholder: 'NAME' },
  p: { label: 'Parenthetical', short: 'PAREN', next: 'd', placeholder: '(quietly)' },
  d: { label: 'Dialogue', short: 'DIALOG', next: 'c', placeholder: 'What they say.' },
  t: { label: 'Transition', short: 'TRANS', next: 's', placeholder: 'CUT TO:' },
}
export const KIND_ORDER = ['s', 'a', 'c', 'p', 'd', 't']
export const MAX_TEXT = 300
export const MAX_TITLE = 60

// Tab: the next kind in order (Shift+Tab: the previous).
export const cycleKind = (kind, back = false) => {
  const i = KIND_ORDER.indexOf(kind)
  return KIND_ORDER[(i + (back ? KIND_ORDER.length - 1 : 1)) % KIND_ORDER.length]
}

// Typing "INT. " / "EXT. " in an action or character line makes it a scene
// heading, and a line ending in "TO:" (all caps, or on a character line where
// everything shows in caps) a transition, like screenwriting apps do.
export function autoKind(kind, text) {
  if (kind !== 'a' && kind !== 'c') return kind
  if (/^(INT|EXT|EST|INT\.?\/EXT|I\/E)[.\s]/i.test(text)) return 's'
  const t = text.trim()
  if (/^[A-Z][A-Z\s]*TO:$/.test(kind === 'c' ? t.toUpperCase() : t)) return 't'
  return kind
}

// How a line shows on the page (scene, character and transition in caps,
// parentheticals wrapped).
export function display(kind, text) {
  if (kind === 's' || kind === 'c' || kind === 't') return text.toUpperCase()
  if (kind === 'p' && text && !text.startsWith('(')) return `(${text})`
  return text
}

// One color per writer, from the short author hash the server hands out.
export const AUTHOR_COLORS = ['#ff6ad5', '#7ab8f5', '#7be89a', '#ffc94a', '#ff8a65', '#b18cff', '#3fc9b0', '#f07a84']
export const colorFor = (author) =>
  AUTHOR_COLORS[(parseInt(String(author || '0').slice(0, 2), 16) || 0) % AUTHOR_COLORS.length]

// Sammy Word day number in the local calendar: day 1 = 2026-11-18.
export function dayNumber(date = new Date()) {
  const start = new Date(2026, 10, 18)
  const today = new Date(date.getFullYear(), date.getMonth(), date.getDate())
  return Math.round((today - start) / 86400000) + 1
}

const randomToken = (n) => {
  const abc = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789'
  const bytes = crypto.getRandomValues(new Uint8Array(n))
  return Array.from(bytes, (b) => abc[b % abc.length]).join('')
}
export const newLineId = () => `l-${randomToken(12)}`

// Which script to open: #s=<room> from a shared link, else this browser's own.
export function readRoomFromUrl() {
  const m = location.hash.match(/[#&]s=([A-Za-z0-9]{12,40})/)
  return m ? m[1] : null
}
export function myRoom() {
  try {
    let r = localStorage.getItem('sw-script-room')
    if (!r) {
      r = randomToken(20)
      localStorage.setItem('sw-script-room', r)
    }
    return r
  } catch {
    return randomToken(20)
  }
}
export const shareLink = (room) => `${location.origin}${import.meta.env.BASE_URL}#s=${room}`

// --- Server ---------------------------------------------------------------

const endpoint = () => `${import.meta.env.BASE_URL}api/scripts`

async function parse(res) {
  let data = null
  try {
    data = await res.json()
  } catch {
    /* not JSON (e.g. vite dev has no functions) */
  }
  if (!res.ok || !data) {
    const e = new Error(data?.message || data?.error || `scripts failed (${res.status})`)
    e.status = res.status
    throw e
  }
  return data
}

export async function fetchScript({ room, name, focus, since }) {
  const q = new URLSearchParams({ room, clientId: getClientId(), day: dayNumber() })
  if (name != null) q.set('name', name)
  if (focus) q.set('focus', focus)
  if (since != null) q.set('since', since)
  return parse(await fetch(`${endpoint()}?${q}`))
}

export async function writeScript(room, action, data = {}) {
  const res = await fetch(endpoint(), {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ ...data, action, room, clientId: getClientId(), day: dayNumber() }),
  })
  return parse(res)
}

// --- Offline fallback -----------------------------------------------------
// With no server (local dev, or Redis not set up) the script still works,
// saved in this browser only.

export function loadLocal(room) {
  try {
    return JSON.parse(localStorage.getItem(`sw-script-${room}`)) || { title: '', lines: [] }
  } catch {
    return { title: '', lines: [] }
  }
}
export function saveLocal(room, doc) {
  try {
    localStorage.setItem(`sw-script-${room}`, JSON.stringify({ title: doc.title, lines: doc.lines }))
  } catch {
    /* storage blocked */
  }
}

// Fountain-ish plain text, for copying the script out.
export function toPlainText(title, lines) {
  const out = []
  if (title) out.push(title.toUpperCase(), '')
  for (const l of lines) {
    const t = display(l.kind, l.text)
    if (!t) continue
    if (l.kind === 's' || l.kind === 'a' || l.kind === 't') out.push('', l.kind === 't' ? `${' '.repeat(40)}${t}` : t)
    else if (l.kind === 'c') out.push('', `${' '.repeat(20)}${t}`)
    else if (l.kind === 'p') out.push(`${' '.repeat(15)}${t}`)
    else out.push(`${' '.repeat(10)}${t}`)
  }
  return out.join('\n').replace(/^\n+/, '') + '\n'
}
