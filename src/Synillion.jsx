import { useEffect, useRef, useState } from 'react'
import { burst } from './burst.js'
import './synillion.css'
import Sprite from './Sprite.jsx'
import { record } from './dailyStore.js'
import {
  TRIES, endpoint, hashAnswer, load, mark, normalize, points, save, setDone, setScore, shareText, tier, variants,
} from './synillion.js'

const SITE = 'https://www.samarei.com/synillion'

async function getJSON(url, init) {
  const r = await fetch(url, init)
  const body = await r.json().catch(() => ({}))
  if (!r.ok) throw Object.assign(new Error(body.error || 'the puzzle didn’t load'), { status: r.status, body })
  return body
}

// Synillion, from samarei.com: three words at a time. Name a synonym for
// each; the rarer it is, the more it scores (out of 100). The first set is the day's
// (it counts for your streak), and you can keep diving through four more.
export default function Synillion({ onHome }) {
  const [puzzle, setPuzzle] = useState(null)
  const [error, setError] = useState(null)
  const [saved, setSaved] = useState({})
  const [round, setRound] = useState(0)
  const [reveals, setReveals] = useState({})
  const [showNote, setShowNote] = useState(false)
  const [shareMsg, setShareMsg] = useState('')

  useEffect(() => {
    getJSON(endpoint())
      .then((p) => {
        const s = load(p.day)
        setPuzzle(p)
        setSaved(s)
        const open = p.rounds.findIndex((_, r) => !setDone(s[r]))
        setRound(open < 0 ? p.rounds.length - 1 : open)
      })
      .catch((e) => setError(e.message))
  }, [])

  const results = saved[round] ?? [null, null, null]
  const done = setDone(results)
  const today = setScore(saved[0])
  const thisSet = setScore(results)

  // Today's three count for the streak; the total keeps growing as you dive.
  useEffect(() => {
    if (setDone(saved[0])) record('y', `${setScore(saved[0])}/100`)
  }, [saved])

  useEffect(() => {
    if (!done || reveals[round]) return
    getJSON(`${endpoint()}?reveal=${round}`)
      .then((r) => setReveals((rv) => ({ ...rv, [round]: r.words })))
      .catch(() => {})
  }, [done, round, reveals])

  const finish = (slot, res) => {
    setSaved((s) => {
      const rs = [...(s[round] ?? [null, null, null])]
      rs[slot] = res
      const next = { ...s, [round]: rs }
      save(puzzle.day, next)
      return next
    })
  }

  const share = async () => {
    const text = shareText(puzzle.day, saved)
    try {
      if (navigator.share && /Mobi|Android|iPhone/i.test(navigator.userAgent)) {
        await navigator.share({ title: 'Synillion', text })
        return
      }
      await navigator.clipboard.writeText(text)
      setShareMsg('Copied. Paste it anywhere.')
    } catch {
      /* cancelled or blocked */
    }
  }

  return (
    <div className="syn">
      <header className="cap-bar">
        <button className="cap-back" onClick={onHome} aria-label="Back to the games">←</button>
        <span className="cap-title syn-title"><Sprite name="synillion" size={22} /> SYNILLION</span>
        <button className="syn-depth" onClick={() => setShowNote((v) => !v)} aria-expanded={showNote}>
          <small>TODAY ⓘ</small>
          <b>{today}<span className="syn-of">/100</span></b>
        </button>
      </header>
      <p className="syn-lede">Name a synonym for each word. The rarer it is, the more it scores: up to 100.</p>
      {showNote && (
        <div className="syn-note">
          {puzzle?.note && <p>{puzzle.note}</p>}
          <p>
            Points: the Synillion 💎 100, ultra rare 85, rare 60, common 30, easy 10. Today’s score is your first three
            words, averaged. Bonus sets don’t change it.
          </p>
        </div>
      )}

      {error && (
        <section className="syn-card">
          <p className="cap-problem">{error}</p>
          <a className="cap-btn" href={SITE} target="_blank" rel="noreferrer">Play on samarei.com</a>
        </section>
      )}
      {!puzzle && !error && <p className="cap-hint">Fetching today’s words…</p>}

      {puzzle && (
        <>
          <div className="syn-set">
            <span>{round === 0 ? 'TODAY’S THREE' : `BONUS SET ${round}`}</span>
            <span>SET {round + 1} OF {puzzle.rounds.length}</span>
          </div>

          {puzzle.rounds[round].map((w, slot) => (
            <WordCard key={`${puzzle.day}-${round}-${slot}`} day={puzzle.day} round={round} slot={slot} word={w}
              result={results[slot] ?? null} onDone={(r) => finish(slot, r)} />
          ))}

          {done && (
            <section className="syn-done">
              <div className="syn-done-head">
                <b>{thisSet}<small>/100 {round === 0 ? 'today' : 'this set'}</small></b>
                <span>{results.map(mark).join('')}</span>
              </div>
              {(reveals[round] ?? []).map((rv, i) => (
                <div key={rv.word} className="syn-reveal">
                  <div className="syn-reveal-head">
                    <b>{rv.word}</b>
                    <span>{results[i]?.guess ? `${results[i].guess} · ${points(results[i])}` : 'no answer · 0'}</span>
                  </div>
                  <p>
                    rarest:{' '}
                    {rv.answers.slice(0, 5).map((a, k) => (
                      <span key={a.text}>
                        {k > 0 && ', '}
                        <span className={a.gem ? 'syn-gem' : ''}>{a.text}{a.gem && ' 💎'}</span>{' '}
                        <span className="syn-m">{tier(a).points}</span>
                      </span>
                    ))}
                  </p>
                </div>
              ))}
              {!reveals[round] && <p className="cap-hint">Finding the rarest answers…</p>}
              <div className="syn-actions">
                {round + 1 < puzzle.rounds.length ? (
                  <button className="cap-btn" onClick={() => setRound(round + 1)}>Dive 3 more ↓</button>
                ) : (
                  <p className="cap-hint">That’s every word today. New ones at midnight Pacific.</p>
                )}
                <button data-burst="y" className="cap-btn" onClick={share}>Share your score</button>
              </div>
              {shareMsg && <p className="cap-ok">{shareMsg}</p>}
            </section>
          )}

          {round > 0 && (
            <button className="cap-link" onClick={() => setRound(round - 1)}>← back to set {round}</button>
          )}
        </>
      )}
    </div>
  )
}

function WordCard({ day, round, slot, word, result, onDone }) {
  const [guess, setGuess] = useState('')
  const [misses, setMisses] = useState([])
  const [note, setNote] = useState(null)
  const [busy, setBusy] = useState(false)
  const input = useRef(null)

  const submit = async (e) => {
    const el = e.currentTarget
    // The rarer the answer, the bigger the burst.
    const land = (res) => {
      burst(el, 'y', { count: res.gem ? 8 : res.depth >= 3000 ? 7 : res.depth >= 800 ? 6 : 4 })
      onDone(res)
    }
    e.preventDefault()
    const g = normalize(guess)
    if (!g || busy || result) return
    if (g === normalize(word.word)) return setNote('that’s the word itself, dig deeper')
    if (misses.includes(g)) return setNote('you tried that one')

    for (const f of variants(g)) {
      const h = await hashAnswer(day, round, slot, f)
      const found = word.answers.find((a) => a.h === h)
      if (found) return land({ guess: g, depth: found.d, gem: !!found.g, misses })
    }

    setBusy(true)
    setNote('not on our list, asking the judge…')
    let ok = false
    let depth = 0
    let limited = false
    try {
      const r = await fetch(endpoint(), {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ round, slot, guess: g }),
      })
      limited = r.status === 429
      const body = await r.json().catch(() => ({}))
      ok = !!body.ok
      depth = body.depth ?? 0
    } catch {
      /* counts as a miss */
    }
    setBusy(false)
    if (ok) return land({ guess: g, depth, gem: false, misses })
    if (limited) return setNote('the judge is done for today. Try a word from the list, or finish on samarei.com')

    const next = [...misses, g]
    setGuess('')
    if (next.length >= TRIES) {
      setNote(null)
      onDone({ guess: null, depth: 0, gem: false, misses: next })
    } else {
      setMisses(next)
      const left = TRIES - next.length
      setNote(`not a synonym here. ${left} ${left === 1 ? 'try' : 'tries'} left`)
      input.current?.focus()
    }
  }

  return (
    <section className="syn-card">
      <div className="syn-word">
        <span>
          <b>{word.word}</b> <i>{word.clue}</i>
        </span>
        <small>{word.total} answers</small>
      </div>
      {result ? (
        <div className="syn-result">
          {result.guess ? (
            <b className={result.gem || result.depth >= 3000 ? 'syn-gem' : ''}>{result.guess}{result.gem && ' 💎'}</b>
          ) : (
            <span className="syn-miss">no answer{result.misses.length ? ` · tried ${result.misses.join(', ')}` : ''}</span>
          )}
          <span className="syn-score">{mark(result)} {result.guess ? tier(result).label : 'no answer'} · +{points(result)}</span>
        </div>
      ) : (
        <>
          <form className="syn-form" onSubmit={submit}>
            <input ref={input} value={guess} onChange={(e) => { setGuess(e.target.value); setNote(null) }}
              placeholder="a synonym…" aria-label={`A synonym for ${word.word}`} autoComplete="off"
              autoCapitalize="none" spellCheck={false} maxLength={40} />
            <button type="submit" className="cap-btn" disabled={busy}>{busy ? '…' : 'Dive'}</button>
          </form>
          <div className="syn-meta">
            <span>{note ?? (misses.length ? `missed: ${misses.join(', ')}` : '')}</span>
            <button type="button" className="syn-skip" onClick={() => onDone({ guess: null, depth: 0, gem: false, misses })}>skip</button>
          </div>
        </>
      )}
    </section>
  )
}
