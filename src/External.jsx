import { useState } from 'react'
import Sprite from './Sprite.jsx'
import './caption.css'
import { parseScore } from './today.js'
import { played, record } from './dailyStore.js'
import DailyBoard from './Leaderboard.jsx'

// A daily game made by someone else and played with their permission
// (Magnitudle, 100 of Us). It opens on the creator's site in a new tab; back
// here you paste its share text (or type your score) to count it toward your
// streaks and today's leaderboard. Mirrors ExternalGameView.swift.
export default function External({ game, name, setName, onHome }) {
  const [text, setText] = useState('')
  const [day, setDay] = useState(null)
  const [saved, setSaved] = useState(null) // { score, day, first }
  const [msg, setMsg] = useState('')
  const host = new URL(game.site).host.replace('www.', '')
  const doneToday = played(game.store)
  const n = Number(String(text).replace(/\D/g, ''))
  const score = text !== '' && Number.isFinite(n) && n <= game.max ? n : null

  const paste = async () => {
    try {
      const clip = await navigator.clipboard.readText()
      const p = parseScore(clip, game.store)
      if (p.score != null) setText(String(p.score))
      setDay(p.day)
      setMsg(p.score != null ? 'Got it from your share text.' : "Couldn't find a score in that. Type it instead.")
    } catch {
      setMsg('Paste into the box, or type your score.')
    }
  }

  const onInput = (v) => {
    // A pasted share text (not just digits): read the score and puzzle number out of it.
    if (/\D/.test(v.replace(/\s/g, '')) && v.length > 6) {
      const p = parseScore(v, game.store)
      setText(p.score != null ? String(p.score) : '')
      setDay(p.day)
      return
    }
    setText(v.replace(/\D/g, '').slice(0, 3))
  }

  const save = () => {
    if (score == null) return
    const first = record(game.store, game.format(score))
    setSaved({ score, day, first })
  }

  return (
    <div className="cap">
      <header className="cap-bar">
        <button className="cap-back" onClick={onHome} aria-label="Back to the games">←</button>
        <span className="cap-title">{game.title.toUpperCase()}</span>
      </header>

      <section className="ext-card">
        <span className="ext-icon" aria-hidden><Sprite name={game.sprite} size={64} /></span>
        <h2>{game.title}</h2>
        <p>{game.blurb}</p>
        <p className="ext-small">Made by its own creators and played here with their permission. It opens on their website.</p>
        {doneToday && <p className="ext-done">✓ TODAY: {doneToday}</p>}
      </section>

      <a className="cap-btn ext-play" href={game.site} target="_blank" rel="noreferrer"><span className="td-star">▶ </span>PLAY ON {host.toUpperCase()}</a>

      {!saved ? (
        <section className="ext-report">
          <h3>BACK FROM PLAYING?</h3>
          <p className="cap-hint">Use the game's Share button, then paste it here. Or just type your score.</p>
          <div className="ext-row">
            <label>
              <span>{game.scoreLabel}</span>
              <input inputMode="numeric" value={text} placeholder="0" onChange={(e) => onInput(e.target.value)} />
            </label>
            <button className="cap-vote ext-paste" onClick={paste}>Paste</button>
          </div>
          {day && <p className="cap-hint">Puzzle #{day}</p>}
          {msg && <p className="cap-hint">{msg}</p>}
          <label className="cap-name">
            Name for the leaderboard (optional)
            <input value={name || ''} maxLength={16} onChange={(e) => setName(e.target.value)} />
          </label>
          <button className="cap-btn" data-burst={game.store} disabled={score == null} onClick={save}>Save my score</button>
        </section>
      ) : (
        <section className="ext-report">
          <p className="ext-done big">✓ {game.format(saved.score)}</p>
          {saved.day ? (
            <DailyBoard
              game={game.store}
              store={game.store}
              day={saved.day}
              score={saved.score}
              post={saved.first}
              name={name}
              format={(v) => game.format(v)}
            />
          ) : (
            <p className="cap-hint">Paste the game's share text next time to join today's leaderboard (it carries the puzzle number).</p>
          )}
        </section>
      )}
    </div>
  )
}
