// Book Club: great free books, one short part a day, read together. Client for
// /api/books. Mirrors ios/SammyWordMessages/Books.swift.
import { getClientId } from './leaderboard.js'
import { dayNumber } from './screenplay.js'

export { dayNumber }

const endpoint = () => `${import.meta.env.BASE_URL}api/books`

async function parse(res) {
  let data = null
  try {
    data = await res.json()
  } catch {
    /* not JSON (vite dev without functions) */
  }
  if (!res.ok || !data) {
    const e = new Error(data?.message || data?.error || `books failed (${res.status})`)
    e.status = res.status
    throw e
  }
  return data
}

// The shelf and the text.
export const fetchShelf = async () => parse(await fetch(endpoint()))
export const fetchPart = async (book, part) =>
  parse(await fetch(`${endpoint()}?${new URLSearchParams({ book, part })}`))

// --- The club ---------------------------------------------------------------

const randomToken = (n) => {
  const abc = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789'
  return Array.from(crypto.getRandomValues(new Uint8Array(n)), (b) => abc[b % abc.length]).join('')
}

// Which club: #club=<room> from a shared link, else this browser's own.
export function readClubFromUrl() {
  const m = location.hash.match(/[#&]club=([A-Za-z0-9]{12,40})/)
  return m ? m[1] : null
}
export function myClub() {
  try {
    let r = localStorage.getItem('sw-club-room')
    if (!r) {
      r = randomToken(20)
      localStorage.setItem('sw-club-room', r)
    }
    return r
  } catch {
    return randomToken(20)
  }
}
export const clubLink = (room) => `${location.origin}${import.meta.env.BASE_URL}#club=${room}`

export async function fetchClub(room, name) {
  const q = new URLSearchParams({ club: room, clientId: getClientId(), day: dayNumber() })
  if (name) q.set('name', name)
  return parse(await fetch(`${endpoint()}?${q}`))
}

export async function clubAction(room, action, data = {}, name = '') {
  const res = await fetch(endpoint(), {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ ...data, action, club: room, clientId: getClientId(), day: dayNumber(), name }),
  })
  return parse(res)
}

// --- On-device club (no server) --------------------------------------------
// Same shape as the server's answer, for one reader.

const LOCAL_KEY = (room) => `sw-club-${room}`
const loadLocal = (room) => {
  try {
    return JSON.parse(localStorage.getItem(LOCAL_KEY(room))) || {}
  } catch {
    return {}
  }
}
const saveLocal = (room, s) => {
  try {
    localStorage.setItem(LOCAL_KEY(room), JSON.stringify(s))
  } catch {
    /* storage blocked */
  }
}

export function localClub(room, name = '') {
  const s = loadLocal(room)
  const day = dayNumber()
  const last = s.last || 0
  const streak = last >= day - 1 ? s.run || 0 : 0
  const part = s.book ? s.parts?.[s.book] || 0 : 0
  const you = { reader: 'me', name, part, streak, best: s.best || 0, today: last === day }
  return {
    configured: false,
    book: s.book || null,
    since: s.since || null,
    streak,
    best: s.best || 0,
    readToday: you.today ? 1 : 0,
    you,
    members: [you],
  }
}

export function localAction(room, action, data = {}, name = '') {
  const s = loadLocal(room)
  const day = dayNumber()
  if (action === 'book') {
    s.book = Number(data.book)
    s.since = day
  } else if (action === 'read' && s.book) {
    s.parts = s.parts || {}
    s.parts[s.book] = Math.max(s.parts[s.book] || 0, Number(data.part))
    if (day > (s.last || 0)) {
      s.run = s.last === day - 1 ? (s.run || 0) + 1 : 1
      s.last = day
      s.best = Math.max(s.best || 0, s.run)
    }
  }
  saveLocal(room, s)
  return localClub(room, name)
}

// Reading time, for the shelf.
export const minutesFor = (words) => Math.max(1, Math.round(words / 220))
