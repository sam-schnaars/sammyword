// The game-of-the-day home: today's day number, the featured game and the
// game list. Mirrors `Daily` in ios/SammyWordMessages/DailyStore.swift and
// `Game` in GameMessage.swift (same letters, same App Store rotation, same
// day 1 = 2026-11-18 in the local calendar).
import { dayNumber } from './screenplay.js'

export { dayNumber }

// Our games, in menu order. `store` is the dailyStore / iOS game letter (null
// for Deep Cut, which is web-only and not daily). `mode` is the App.jsx mode.
export const OWN_GAMES = [
  { store: 'w', mode: 'hunt', icon: '🔤', sprite: 'wordHunt', title: 'Word Hunt', daily: true,
    blurb: "Today's board, the same for everyone: trace words before the clock runs out" },
  { store: 'f', mode: 'flags', icon: '🚩', sprite: 'flagMatch', title: 'Flag Match', daily: true,
    blurb: "Today's 12 flags: name each country before the minute runs out" },
  { store: 'c', mode: 'caption', icon: '🖼️', sprite: 'captionMeme', title: 'Caption the Art', daily: true,
    blurb: "Today's weird old portrait, the same for everyone: write the funniest caption" },
  { store: 'r', mode: 'space', icon: '🪐', sprite: 'spaceFacts', title: 'Space Facts', daily: true,
    blurb: "Today's 8 space questions. Every answer comes with a fact worth knowing" },
  { store: 'b', mode: 'books', icon: '📚', sprite: 'books', title: 'Book Club', daily: true,
    blurb: 'Great free books, 7 minutes a day. Commit with friends and keep the streak' },
  { store: 's', mode: 'script', icon: '🎬', sprite: 'screenplay', title: 'Screenplay', daily: true,
    blurb: 'Write a screenplay with friends, a few lines a day. Keep the streak going' },
  { store: 'y', mode: 'synillion', icon: '💠', sprite: 'synillion', title: 'Synillion', daily: true,
    blurb: 'Name a synonym for each word. The rarer it is, the deeper you sink' },
  { store: null, mode: 'deep', icon: '💎', sprite: 'deepCut', title: 'Deep Cut', daily: false,
    blurb: 'Name something: the more obscure your answer, the more it scores' },
]

// Daily games made by other people, played with their permission. They open
// on the creator's site; you bring back the score.
export const WEB_GAMES = [
  { store: 'm', mode: 'magnitudle', icon: '🧮', sprite: 'magnitudle', title: 'Magnitudle', daily: true, site: 'https://magnitudle.com/daily',
    blurb: 'One mind-bending number a day. Guess it, scored out of 100', max: 100,
    scoreLabel: 'Score out of 100', format: (n) => `${n}/100` },
  { store: 'h', mode: 'hundred', icon: '🌍', sprite: 'hundredOfUs', title: '100 of Us', daily: true, site: 'https://logicers.com/100-of-us/',
    blurb: 'Of 100 people in the world, how many…? Get closest', max: 100, lowerWins: true,
    scoreLabel: 'How far off were you?', format: (n) => (n === 0 ? 'spot on' : `off by ${n}`) },
]

export const ALL_GAMES = [...OWN_GAMES, ...WEB_GAMES]
export const gameByMode = (mode) => ALL_GAMES.find((g) => g.mode === mode)
export const gameByStore = (store) => ALL_GAMES.find((g) => g.store === store)

// The games that take turns being featured: the App Store build's rotation.
export const ROTATION = ['w', 'f']
export function featured(date = new Date()) {
  const n = dayNumber(date)
  return gameByStore(ROTATION[(((n - 1) % ROTATION.length) + ROTATION.length) % ROTATION.length])
}

// "TUE NOV 18".
export function dayLabel(date = new Date()) {
  const d = date.toLocaleDateString('en-US', { weekday: 'short', month: 'short', day: 'numeric' })
  return d.replace(',', '').toUpperCase()
}

// Reads a score (and puzzle number) out of a game's pasted share text.
// Mirrors `ScoreParser` in ExternalGameView.swift.
export function parseScore(text, store) {
  const first = (re) => {
    const m = re.exec(text)
    return m ? Number(m[1].replace(/\D/g, '')) : null
  }
  const day = first(/#\s*(\d+)/) ?? first(/day\s*(\d+)/i)
  let score
  if (store === 'm') score = first(/(\d+)\s*\/\s*100\b/)
  else if (store === 'h') score = first(/off by\s*(\d+)/i) ?? (/spot on/i.test(text) ? 0 : null)
  else score = first(/(\d[\d,]*)\s*(?:pts|points)/i) ?? first(/score\D{0,3}(\d[\d,]*)/i)
  if (score == null) {
    for (const m of text.matchAll(/(?<![#\d])(\d[\d,]*)/g)) {
      const n = Number(m[1].replace(/\D/g, ''))
      if (n !== day) {
        score = n
        break
      }
    }
  }
  return { score: score ?? null, day: day ?? null }
}
