// Space Facts: a daily 8-question space quiz. Every answer, right or wrong,
// unlocks a fact. The bank lives in `spacefacts.json`, byte-identical to the
// iOS copy at `ios/SammyWordMessages/Resources/spacefacts.json`; each entry
// lists its right answer first. Mirrored by SpaceFacts.swift.
import DATA from './spacefacts.json' with { type: 'json' }
import { dayNumber } from './screenplay.js'

export const PER_DAY = DATA.perDay
export const QUESTIONS = DATA.questions
export { dayNumber }

// FNV-1a and mulberry32, the same as board.js and iOS SeededRNG.
function hashStr(s) {
  let h = 2166136261
  for (let i = 0; i < s.length; i++) {
    h ^= s.charCodeAt(i)
    h = Math.imul(h, 16777619)
  }
  return h >>> 0
}

function mulberry32(seed) {
  let a = seed >>> 0
  return function () {
    a |= 0
    a = (a + 0x6d2b79f5) | 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

function shuffle(n, rng) {
  const order = Array.from({ length: n }, (_, i) => i)
  for (let i = n - 1; i > 0; i--) {
    const j = Math.min(Math.floor(rng() * (i + 1)), i)
    ;[order[i], order[j]] = [order[j], order[i]]
  }
  return order
}

// One fixed shuffle of the whole bank; each day takes the next 8, so no
// question repeats until the bank has gone all the way round.
const ORDER = shuffle(QUESTIONS.length, mulberry32(hashStr('spacefacts-order')))

// The day's questions, choices shuffled (seeded by day, so iOS matches).
export function quizFor(day) {
  const rng = mulberry32(hashStr('spacefacts-' + day))
  const n = QUESTIONS.length
  const start = (((day - 1) * PER_DAY) % n + n) % n
  return Array.from({ length: PER_DAY }, (_, k) => {
    const item = QUESTIONS[ORDER[(start + k) % n]]
    const order = shuffle(item.options.length, rng)
    return { q: item.q, fact: item.fact, options: order.map((i) => item.options[i]), answer: order.indexOf(0) }
  })
}

// Per-device results: { [day]: { score, marks: '10110111' } }.
const KEY = 'sw-space'
export function saved(day) {
  try {
    return JSON.parse(localStorage.getItem(KEY) || '{}')[day] ?? null
  } catch {
    return null
  }
}
export function save(day, result) {
  try {
    const all = JSON.parse(localStorage.getItem(KEY) || '{}')
    all[day] = result
    localStorage.setItem(KEY, JSON.stringify(all))
  } catch {
    /* private mode */
  }
}

/** Time until the next day's questions (local midnight), as "5h 12m". */
export function untilNext(now = new Date()) {
  const next = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1)
  const mins = Math.max(1, Math.ceil((next - now) / 60000))
  const h = Math.floor(mins / 60)
  return h ? `${h}h ${mins % 60}m` : `${mins}m`
}
