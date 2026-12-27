import { useMemo, useState } from 'react'
import { burst } from './burst.js'
import './spacefacts.css'
import Sprite from './Sprite.jsx'
import DailyBoard from './Leaderboard.jsx'
import { record } from './dailyStore.js'
import { loadName } from './share.js'
import { dayNumber, quizFor, saved, save, untilNext } from './spacefacts.js'

// Space Facts: today's 8 space questions, the same for everyone. Pick an
// answer and the fact behind it shows up; tap on when you've read it.
export default function SpaceFacts({ onHome }) {
  const day = useMemo(() => dayNumber(), [])
  const quiz = useMemo(() => quizFor(day), [day])
  const past = useMemo(() => saved(day), [day])
  const [phase, setPhase] = useState(past ? 'done' : 'intro') // intro | quiz | done
  const [q, setQ] = useState(0)
  const [picked, setPicked] = useState(null)
  const [marks, setMarks] = useState(past?.marks ?? '')
  const [firstToday, setFirstToday] = useState(false)
  const [copied, setCopied] = useState(false)

  const score = [...marks].filter((m) => m === '1').length
  const item = quiz[q]

  function choose(k, e) {
    if (picked != null) return
    if (k === item.answer) burst(e?.currentTarget, 'r')
    setPicked(k)
    setMarks((m) => m + (k === item.answer ? '1' : '0'))
  }

  function next() {
    if (q + 1 < quiz.length) {
      setQ(q + 1)
      setPicked(null)
      return
    }
    const s = [...marks].filter((m) => m === '1').length
    save(day, { score: s, marks })
    setFirstToday(record('r', `${s}/${quiz.length}`))
    setPhase('done')
  }

  async function share() {
    const text = `Space Facts #${day}: ${score}/${quiz.length} 🪐\n${[...marks].map((m) => (m === '1' ? '🟩' : '🟥')).join('')}`
    try {
      await navigator.clipboard.writeText(text)
      setCopied(true)
    } catch {
      /* no clipboard */
    }
  }

  return (
    <div className="sf-page">
      <div className="sf-card">
        <div className="sf-top">
          <button className="sf-back" onClick={onHome}>← Home</button>
          <span className="sf-day">#{day}</span>
        </div>
        <div className="sf-title">
          <Sprite name="spaceFacts" size={34} />
          <h1>Space Facts</h1>
        </div>

        {phase === 'intro' && (
          <>
            <p className="sf-fresh">
              <b>New every day</b> · today’s set #{day} · next set in {untilNext()}
            </p>
            <p className="sf-lede">
              {quiz.length} questions about space, the same for everyone today. Every answer, right or wrong, comes with a
              fact worth knowing.
            </p>
            <button className="sf-go" data-burst="r" onClick={() => setPhase('quiz')}><span className="td-star">▶ </span>Start</button>
          </>
        )}

        {phase === 'quiz' && (
          <div className="sf-quiz">
            <div className="sf-dots" aria-label={`Question ${q + 1} of ${quiz.length}`}>
              {quiz.map((_, i) => (
                <i key={i} className={i < marks.length ? (marks[i] === '1' ? 'right' : 'wrong') : i === q ? 'now' : ''} />
              ))}
            </div>
            <h2>{item.q}</h2>
            <div className="sf-options">
              {item.options.map((o, k) => (
                <button
                  key={o}
                  className={picked == null ? '' : k === item.answer ? 'right' : k === picked ? 'wrong' : 'dim'}
                  onClick={(e) => choose(k, e)}
                  disabled={picked != null}
                >
                  {o}
                </button>
              ))}
            </div>
            {picked != null && (
              <div className="sf-fact" role="status">
                <b>{picked === item.answer ? 'Right!' : `It's ${item.options[item.answer]}.`}</b>
                <p>{item.fact}</p>
                <button className="sf-go" onClick={next} autoFocus>
                  {q + 1 < quiz.length ? 'Next →' : 'See my score'}
                </button>
              </div>
            )}
          </div>
        )}

        {phase === 'done' && (
          <div className="sf-done">
            <p className="sf-score">
              {score}<span>/{quiz.length}</span>
            </p>
            <p className="sf-row">{[...marks].map((m) => (m === '1' ? '🟩' : '🟥')).join('')}</p>
            <p className="sf-fresh">
              <b>New questions every day</b> · next set in {untilNext()}
            </p>
            <DailyBoard
              game="r"
              store="r"
              day={String(day)}
              score={score}
              post={firstToday}
              name={loadName()}
              format={(n) => `${n}/${quiz.length}`}
            />
            <button data-burst="r" className="sf-go" onClick={share}>{copied ? 'Copied!' : 'Share'}</button>
            <details className="sf-recap">
              <summary>Today's facts</summary>
              <ol>
                {quiz.map((x) => (
                  <li key={x.q}>
                    <b>{x.options[x.answer]}</b> · {x.fact}
                  </li>
                ))}
              </ol>
            </details>
          </div>
        )}
      </div>
    </div>
  )
}
