// Per-device record of which daily games were finished each day, for the
// played-today ticks and streaks. Mirrors ios/SammyWordMessages/DailyStore.swift
// (same "YYYY-MM-DD|<game letter>" keys, local calendar, about a year kept).
// Game letters: w Word Hunt (web: Map of the Day), f Flag Match, r Scroll Recall,
// s Screenplay (a day counts once you've written a line), b Book Club (a day counts
// once you've finished a part).
import { markPlayed } from './friendStreaks.js'

const KEY = 'sw-played'

const stamp = (d) =>
  `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
const addDays = (d, n) => new Date(d.getFullYear(), d.getMonth(), d.getDate() + n)

function load() {
  try {
    return JSON.parse(localStorage.getItem(KEY) || '{}')
  } catch {
    return {}
  }
}

// Score text of `game` finished on `date`, or null.
export const played = (game, date = new Date()) => load()[`${stamp(date)}|${game}`] ?? null

// Remember today's result. Returns true the first time today (only that
// round goes to the leaderboard).
export function record(game, scoreText, date = new Date()) {
  const all = load()
  const k = `${stamp(date)}|${game}`
  const first = !(k in all)
  all[k] = String(scoreText)
  const cutoff = stamp(addDays(date, -400))
  for (const key of Object.keys(all)) if (key < cutoff) delete all[key]
  try {
    localStorage.setItem(KEY, JSON.stringify(all))
  } catch {
    /* storage blocked */
  }
  if (first) markPlayed() // counts today with every friend you have a streak with
  return first
}

// Days in a row `done` holds, back from today (or yesterday if today isn't done yet).
function run(done, today = new Date()) {
  let d = today
  if (!done(d)) d = addDays(d, -1)
  let n = 0
  while (n < 400 && done(d)) {
    n++
    d = addDays(d, -1)
  }
  return n
}

export const streak = (game, today) => run((d) => played(game, d) != null, today)
export const anyStreak = (today) => {
  const all = load()
  return run((d) => Object.keys(all).some((k) => k.startsWith(stamp(d) + '|')), today)
}

// UTC date key of the date-seeded boards (Word Hunt, Flag Match).
export const utcKey = (d = new Date()) => d.toISOString().slice(0, 10)
