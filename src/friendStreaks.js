// Friend streaks on the web: days in a row that you and a friend both
// finished a daily game. Same server as the iOS app (api/streaks.js); the iOS
// app shares a pair token through chat bubbles, the web shares it as a link
// (#ps=<token>&pn=<name>). Opening a friend's link adds them here; after that,
// finishing any daily game marks today played for every friend. Mirrors
// ios/SammyWordMessages/FriendStreaks.swift.
import { getClientId } from './leaderboard.js'
import { dayNumber } from './screenplay.js'

const FRIENDS = 'sw-friends' // [{ token, name }]
const PLAYED = 'sw-pair-day' // { token: last day marked played }
const TOKEN_RE = /^[A-Za-z0-9]{12,40}$/

const read = (k, fallback) => {
  try {
    return JSON.parse(localStorage.getItem(k)) ?? fallback
  } catch {
    return fallback
  }
}
const write = (k, v) => {
  try {
    localStorage.setItem(k, JSON.stringify(v))
  } catch {
    /* storage blocked */
  }
}

export const friends = () => read(FRIENDS, []).filter((f) => TOKEN_RE.test(f.token))

const newToken = () =>
  Array.from(crypto.getRandomValues(new Uint8Array(16)), (b) => b.toString(16).padStart(2, '0')).join('')

// A link that starts a streak with whoever opens it. One token per invite:
// it shows up here right away (waiting for the friend) and counts once they play.
export function invite(myName, friendName = '') {
  const token = newToken()
  write(FRIENDS, [...friends(), { token, name: friendName.trim().slice(0, 20) }])
  const q = new URLSearchParams({ ps: token })
  if (myName) q.set('pn', myName.trim().slice(0, 20))
  return `${location.origin}${import.meta.env.BASE_URL}#${q}`
}

// A friend's link: { token, name } or null.
export function readPairFromUrl() {
  const q = new URLSearchParams(location.hash.slice(1))
  const token = q.get('ps')
  return token && TOKEN_RE.test(token) ? { token, name: (q.get('pn') || '').slice(0, 20) } : null
}

// Add (or rename) the friend from a link. Returns true when it's new.
export function adopt({ token, name }) {
  const all = friends()
  const had = all.find((f) => f.token === token)
  if (had) {
    if (name && had.name !== name) had.name = name
    write(FRIENDS, all)
    return false
  }
  write(FRIENDS, [...all, { token, name }])
  // Today already counts if you played something before opening the link.
  return true
}

export function forget(token) {
  write(FRIENDS, friends().filter((f) => f.token !== token))
}

const endpoint = () => `${import.meta.env.BASE_URL}api/streaks`

export async function fetchStreak(token) {
  const q = new URLSearchParams({ pair: token, clientId: getClientId(), day: dayNumber() })
  const res = await fetch(`${endpoint()}?${q}`)
  if (!res.ok) throw new Error('streak failed')
  return res.json()
}

async function post(token) {
  const res = await fetch(endpoint(), {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ pair: token, clientId: getClientId(), day: dayNumber() }),
  })
  if (!res.ok) throw new Error('streak failed')
  return res.json()
}

// You finished a daily game today: count it with every friend (once a day each).
export function markPlayed() {
  const day = dayNumber()
  const done = read(PLAYED, {})
  for (const f of friends()) {
    if (done[f.token] === day) continue
    post(f.token)
      .then(() => write(PLAYED, { ...read(PLAYED, {}), [f.token]: day }))
      .catch(() => {})
  }
}

// What the card says, like FriendStreakCard on iOS.
export function streakNote(s, who) {
  const name = who || 'your friend'
  const counted = (s.today || 0) >= 2
  if (counted) return 'You both played today. See you tomorrow!'
  if (s.you) return `You played today. Waiting on ${name} to keep it going.`
  if ((s.today || 0) > 0) return `${name[0].toUpperCase()}${name.slice(1)} played today. Your turn to keep it going!`
  if ((s.streak || 0) > 0) return 'Both play a game today to keep it going.'
  return `Play a daily game on the same day as ${name} to start a streak.`
}
