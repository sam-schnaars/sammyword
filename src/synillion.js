// Synillion: samarei.com's daily synonym game, played here. Ported from
// src/Pages/Synillion.tsx in sam-schnaars/samarei, and mirrored by
// ios/SammyWordMessages/Synillion.swift. Listed answers arrive as short
// hashes with their depth, so most guesses are checked right here; a guess
// that isn't on the list goes to the judge.

export const TRIES = 3

// Same origin on samarei.com (shares the player's own judge limit); our
// proxy everywhere else.
export function endpoint() {
  return /(^|\.)samarei\.com$/.test(location.hostname) ? '/api/synillion' : `${import.meta.env.BASE_URL}api/synillion`
}

export function normalize(s) {
  return s
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .replace(/[^a-z\s-]/g, '')
    .replace(/[-\s]+/g, ' ')
    .trim()
}

/** The guess plus its other likely forms, so "strolling" still matches "stroll". */
export function variants(g) {
  const out = new Set([g])
  if (g.includes(' ') || g.length < 4) return [...out]
  const stems = new Set([g])
  for (const suf of ['ing', 'ed', 'd', 'es', 's', 'ly', 'ily', 'er', 'est', 'ness']) {
    if (g.endsWith(suf) && g.length - suf.length >= 3) {
      const base = g.slice(0, -suf.length)
      stems.add(base)
      stems.add(base + 'e')
      if (suf === 'ily') stems.add(base + 'y')
      if (/(.)\1$/.test(base)) stems.add(base.slice(0, -1))
    }
  }
  for (const st of stems) {
    out.add(st)
    for (const suf of ['ed', 'd', 's', 'ing', 'ly']) out.add(st + suf)
    if (st.endsWith('e')) out.add(st.slice(0, -1) + 'ing')
    if (st.endsWith('ure')) out.add(st.slice(0, -3) + 'ed')
  }
  return [...out]
}

export async function hashAnswer(day, round, slot, text) {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(`${day}|${round}|${slot}|${normalize(text)}`))
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, '0')).join('').slice(0, 16)
}

export function mark(r) {
  if (!r) return '·'
  if (!r.guess) return '⬜'
  if (r.gem) return '💎'
  if (r.depth >= 3000) return '⬛'
  if (r.depth >= 800) return '🟪'
  if (r.depth >= 200) return '🟦'
  return '🟩'
}

export const meters = (n) => `${n.toLocaleString('en-US')} m`

// Scoring out of 100 (Sam, 2026-12-26): each word scores by how rare the
// answer is, and a set scores the average of its three words.
export const TIERS = [
  { min: Infinity, points: 100, label: 'Synillion' }, // the gem: the day's rarest answer
  { min: 3000, points: 85, label: 'ultra rare' },
  { min: 800, points: 60, label: 'rare' },
  { min: 200, points: 30, label: 'common' },
  { min: 0, points: 10, label: 'easy' },
]
export function tier({ gem, depth }) {
  if (gem) return TIERS[0]
  return TIERS.find((t) => t.min !== Infinity && depth >= t.min)
}
/** A word's points: 0 for no answer. */
export const points = (r) => (r?.guess ? tier(r).points : 0)
/** A finished or partial set's score out of 100 (unanswered words count 0). */
export const setScore = (rs) => Math.round((rs ?? []).reduce((s, r) => s + points(r), 0) / 3)

// Same key and shape as samarei.com, so progress carries over on that site.
export function load(day) {
  try {
    return JSON.parse(localStorage.getItem(`synillion2:${day}`) ?? '{}') || {}
  } catch {
    return {}
  }
}
export function save(day, s) {
  try {
    localStorage.setItem(`synillion2:${day}`, JSON.stringify(s))
  } catch {
    /* private mode */
  }
}

export const totalDepth = (saved) =>
  Object.values(saved).reduce((sum, rs) => sum + (rs || []).reduce((s, r) => s + (r?.depth ?? 0), 0), 0)
export const setDone = (rs) => !!rs && rs.length === 3 && rs.every(Boolean)

export function shareText(day, saved) {
  const lines = Object.keys(saved)
    .map(Number)
    .sort((a, b) => a - b)
    .map((r) => (saved[r] ?? []).map(mark).join(''))
  return `Synillion ${day}: ${setScore(saved[0])}/100\n${lines.join('\n')}\nsamarei.com/synillion`
}
