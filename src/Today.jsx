import { useEffect, useState } from 'react'
import Sprite from './Sprite.jsx'
import './today.css'
import { OWN_GAMES, WEB_GAMES, dayLabel, dayNumber, featured } from './today.js'
import { anyStreak, played, streak } from './dailyStore.js'
import { fetchStreak, forget, friends as loadFriends, invite, streakNote } from './friendStreaks.js'
import { getTheme, setTheme } from './theme.js'

// The home screen: today's day number, the game of the day, your streak,
// friend streaks, then every other game. Mirrors `GameMenu` in
// ios/SammyWordMessages/RootView.swift.
export default function Today({ name, onPick, notice }) {
  const today = new Date()
  const hero = featured(today)
  const total = anyStreak()
  const [theme, setThemeState] = useState(getTheme)
  const [pals, setPals] = useState(() => loadFriends().map((f) => ({ ...f, s: null })))
  const [inviting, setInviting] = useState(false)
  const [friendName, setFriendName] = useState('')
  const [link, setLink] = useState('')
  const [msg, setMsg] = useState('')

  useEffect(() => {
    let alive = true
    for (const f of loadFriends()) {
      fetchStreak(f.token)
        .then((s) => alive && setPals((all) => all.map((p) => (p.token === f.token ? { ...p, s } : p))))
        .catch(() => {})
    }
    return () => {
      alive = false
    }
  }, [link])

  const pickTheme = (t) => {
    setTheme(t)
    setThemeState(t)
  }

  const makeInvite = async () => {
    const url = invite(name, friendName)
    setLink(url)
    setPals(loadFriends().map((f) => pals.find((p) => p.token === f.token) || { ...f, s: null }))
    const text = `Keep a daily streak with me on Sammy Word: we both play one game a day.`
    try {
      if (navigator.share && /Mobi|Android|iPhone/i.test(navigator.userAgent)) {
        await navigator.share({ title: 'Sammy Word', text, url })
      } else {
        await navigator.clipboard.writeText(`${text} ${url}`)
        setMsg('Link copied. Send it to your friend.')
      }
    } catch {
      setMsg('Copy this link and send it to your friend:')
    }
  }

  const remove = (token) => {
    if (!window.confirm('Stop showing this streak?')) return
    forget(token)
    setPals((all) => all.filter((p) => p.token !== token))
  }

  const heroDone = played(hero.store)
  const row = (g) => {
    const done = g.store ? played(g.store) : null
    const run = g.store ? streak(g.store) : 0
    return (
      <button key={g.mode} className="td-row" onClick={() => onPick(g.mode)}>
        <span className="td-icon" aria-hidden><Sprite name={g.sprite} size={36} /></span>
        <span className="td-row-text">
          <span className="td-row-title">{g.title}</span>
          <span className={`td-row-sub ${done ? 'done' : ''}`}>{done ? `Done today · ${done}` : g.blurb}</span>
        </span>
        {run > 1 && <span className="td-flame">🔥{run}</span>}
        <span className={`td-go ${done ? 'done' : ''}`}>{done ? '✓' : '▶'}</span>
      </button>
    )
  }

  return (
    <div className="td">
      <header className="td-head">
        <div className="td-theme" role="radiogroup" aria-label="Look">
          {['pixel', 'sleek'].map((t) => (
            <button key={t} role="radio" aria-checked={theme === t} className={theme === t ? 'on' : ''} onClick={() => pickTheme(t)}>
              {t === 'pixel' ? 'pixel' : 'sleek'}
            </button>
          ))}
        </div>
        <h1 className="td-logo">
          SAMMY <span className="td-logo-word">WORD</span>
        </h1>
        <p className="td-date">DAY {dayNumber(today)} · {dayLabel(today)}</p>
      </header>

      {notice && <p className="td-notice">{notice}</p>}

      {pals.map((p) => (
        <section key={p.token} className="td-friend">
          <span className="td-friend-flame" aria-hidden>🔥</span>
          <div className="td-friend-body">
            <p className="td-friend-big">{p.s?.streak > 0 ? `${p.s.streak} DAY STREAK` : 'NO STREAK YET'}</p>
            <p className="td-friend-with">{p.name ? `WITH ${p.name.toUpperCase()}` : 'WITH A FRIEND'}</p>
            <p className="td-note">
              {p.s?.configured === false ? 'Friend streaks are offline right now.' : p.s ? streakNote(p.s, p.name) : 'Checking…'}
            </p>
          </div>
          <button className="td-x" onClick={() => remove(p.token)} aria-label="Remove this streak">×</button>
        </section>
      ))}

      <section className="td-hero">
        <p className="td-kicker">
          <span className="td-star">★ </span>GAME OF THE DAY<span className="td-star"> ★</span>
        </p>
        <div className="td-hero-icon" aria-hidden>
          <Sprite name={hero.sprite} size={72} />
        </div>
        <h2 className="td-hero-title">{hero.title}</h2>
        <p className="td-hero-blurb">{hero.blurb}</p>
        {heroDone && <p className="td-done">✓ TODAY: {heroDone}</p>}
        <button className="td-play" onClick={() => onPick(hero.mode, { daily: true })}>
          <span className="td-star">▶ </span>
          {heroDone ? 'PLAY AGAIN' : 'PLAY'}
        </button>
      </section>

      {total > 0 && (
        <section className="td-streak">
          <p className="td-streak-big">🔥 {total} DAY STREAK</p>
          <p className="td-note">Days in a row you finished at least one game.</p>
        </section>
      )}

      <section className="td-invite">
        {!inviting ? (
          <button className="td-link" onClick={() => setInviting(true)}>+ Start a streak with a friend</button>
        ) : (
          <div className="td-invite-form">
            <p className="td-note">You each play one daily game a day, and the streak grows. They open your link once.</p>
            <label>
              Their name
              <input value={friendName} maxLength={20} placeholder="optional" onChange={(e) => setFriendName(e.target.value)} />
            </label>
            <button className="td-play small" onClick={makeInvite}>Get the link</button>
            {msg && <p className="td-note ok">{msg}</p>}
            {link && <input className="td-linkbox" readOnly value={link} onFocus={(e) => e.target.select()} />}
          </div>
        )}
      </section>

      <section className="td-section">
        <h3>OUR GAMES</h3>
        {OWN_GAMES.filter((g) => g.store !== hero.store).map(row)}
      </section>

      <section className="td-section">
        <h3>MORE DAILY GAMES</h3>
        <p className="td-note">Made by their own creators and here with their permission. They open on their websites.</p>
        {WEB_GAMES.map(row)}
      </section>
    </div>
  )
}
