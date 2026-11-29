import { useEffect, useRef, useState } from 'react'
import { fetchLeaderboard, reportName, submitScore } from './leaderboard.js'
import { streak } from './dailyStore.js'

// "Who else played today": the day's top scores, your rank and how many
// played, shown when a daily round is over. Mirrors `LeaderboardPanel` +
// `StreakLine` in ios/.../Leaderboard.swift.
//   game: board letter (wh, f, r); store: dailyStore letter for the streak
//   day: puzzle key; score/bonus: your round, posted only when `post`
export default function DailyBoard({ game, store, day, score, bonus = 0, post, name, format = String }) {
  const [data, setData] = useState(null)
  const [failed, setFailed] = useState(false)
  const [hidden, setHidden] = useState(() => loadReported())
  const first = useRef(true)

  // Post (first round today) or just fetch; re-post a moment after the name changes.
  useEffect(() => {
    let alive = true
    const go = async () => {
      try {
        const d = post
          ? await submitScore({ game, day, score, bonus, name: (name || '').trim() })
          : await fetchLeaderboard(day, game)
        if (alive) setData(d)
      } catch {
        if (alive) setFailed(true)
      }
    }
    const t = setTimeout(go, first.current ? 0 : 1200)
    first.current = false
    return () => {
      alive = false
      clearTimeout(t)
    }
  }, [game, day, post, post ? name : null]) // eslint-disable-line react-hooks/exhaustive-deps

  const run = streak(store)
  const rows = (data?.entries || []).filter((e) => !hidden.includes(e.id)).slice(0, 10)

  function report(e) {
    if (!confirm(`Report the name "${e.name}"?`)) return
    const next = [...hidden, e.id]
    setHidden(next)
    try {
      localStorage.setItem('sw-reported-names', JSON.stringify(next))
    } catch {
      /* ignore */
    }
    reportName({ game, day, id: e.id }).catch(() => {})
  }

  return (
    <>
      {run > 0 && <p className="streak-line">🔥 {run === 1 ? 'Day 1 of a new streak' : `${run} days in a row`}</p>}
      {failed && !data && <p className="lb-note">Couldn't load the leaderboard.</p>}
      {data?.configured && (
        <div className="lb">
          <div className="lb-head">
            🏆 Today's top{data.count ? <span className="lb-count"> · {data.count} played</span> : null}
          </div>
          {rows.length === 0 ? (
            <p className="lb-note">No scores yet today. You're first!</p>
          ) : (
            <ol className="lb-list">
              {rows.map((e) => (
                <li key={e.id} className={`${e.you ? 'you' : ''} ${e.rank <= 3 ? 'top' : ''}`}>
                  <span className="lb-rank">{e.rank}</span>
                  <span className="lb-name">{e.you ? `${e.name} (you)` : e.name}</span>
                  <span className="lb-score">{format(e.score, e.bonus)}</span>
                  {!e.you && (
                    <button className="lb-report" title="Report this name" onClick={() => report(e)}>⚑</button>
                  )}
                </li>
              ))}
            </ol>
          )}
          {data.rank && (
            <p className="lb-note">{data.rank === 1 ? "You're #1 today!" : `You're #${data.rank} of ${data.count}`}</p>
          )}
          <p className="lb-note small">Your first round of the day counts.</p>
        </div>
      )}
    </>
  )
}

function loadReported() {
  try {
    return JSON.parse(localStorage.getItem('sw-reported-names') || '[]')
  } catch {
    return []
  }
}
