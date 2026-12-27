import { useCallback, useEffect, useState } from 'react'
import './caption.css'
import { getClientId } from './leaderboard.js'
import { dayNumber } from './today.js'
import { record } from './dailyStore.js'

const MAX = 80
const endpoint = () => `${import.meta.env.BASE_URL}api/captions`
const clean = (t) => t.split(/\s+/).filter(Boolean).join(' ').slice(0, MAX)

async function call(method, body) {
  const res =
    method === 'GET'
      ? await fetch(`${endpoint()}?${new URLSearchParams(body)}`)
      : await fetch(endpoint(), {
          method: 'POST',
          headers: { 'content-type': 'application/json' },
          body: JSON.stringify(body),
        })
  let data = null
  try {
    data = await res.json()
  } catch {
    /* not JSON */
  }
  if (!res.ok || !data) throw new Error(data?.message || data?.error || "Couldn't reach the caption board.")
  return data
}

const loadMuted = () => {
  try {
    return JSON.parse(localStorage.getItem('sw-muted')) || []
  } catch {
    return []
  }
}

// A friend's caption from a shared link: #ct=<caption>&cn=<name>&cd=<day>.
export function readCaptionFromUrl() {
  const q = new URLSearchParams(location.hash.slice(1))
  const text = q.get('ct')
  return text ? { text: clean(text), name: (q.get('cn') || '').slice(0, 20), day: Number(q.get('cd')) || null } : null
}

// Today's picture with a caption in classic meme lettering along the bottom.
function MemeFrame({ meme, caption }) {
  return (
    <figure className="cap-frame">
      {meme ? (
        <img src={meme.url} alt={meme.name} width={meme.width} height={meme.height} loading="eager" decoding="async" />
      ) : (
        <div className="cap-placeholder">Loading today's painting…</div>
      )}
      {caption && <figcaption>{caption}</figcaption>}
    </figure>
  )
}

// Caption the Art: today's public-domain portrait, the same for everyone.
// Write a caption; once yours is in, everyone else's show up and you get one
// vote (never your own). Share yours as a link. Mirrors CaptionView.swift.
export default function Caption({ name, setName, onHome, friend }) {
  const day = friend?.day && Math.abs(friend.day - dayNumber()) <= 1 ? friend.day : dayNumber()
  const [board, setBoard] = useState(null)
  const [loading, setLoading] = useState(true)
  const [text, setText] = useState('')
  const [busy, setBusy] = useState(false)
  const [problem, setProblem] = useState('')
  const [muted, setMuted] = useState(loadMuted)
  const [shareMsg, setShareMsg] = useState('')
  const draft = clean(text)
  const submitted = board?.submitted === true
  const mine = board?.captions?.find((c) => c.mine)
  const offline = !loading && (!board || board.configured === false)

  const load = useCallback(async () => {
    try {
      setBoard(await call('GET', { day, clientId: getClientId() }))
      setProblem('')
    } catch (e) {
      setProblem('')
      setBoard((b) => b)
    }
    setLoading(false)
  }, [day])

  useEffect(() => {
    load()
  }, [load])

  const submit = async () => {
    if (!draft || busy) return
    setBusy(true)
    try {
      setBoard(await call('POST', { action: 'submit', day, clientId: getClientId(), text: draft, name: (name || '').trim() }))
      record('c', 'captioned')
      setProblem('')
    } catch (e) {
      setProblem(e.message)
      try {
        const fresh = await call('GET', { day, clientId: getClientId() })
        if (fresh.submitted) setBoard(fresh)
      } catch {
        /* keep the error */
      }
    } finally {
      setBusy(false)
    }
  }

  const vote = async (id) => {
    setBusy(true)
    try {
      setBoard(await call('POST', { action: 'vote', day, clientId: getClientId(), id }))
      setProblem('')
    } catch (e) {
      setProblem(e.message)
    } finally {
      setBusy(false)
    }
  }

  const report = async (entry) => {
    if (!window.confirm("Report this caption? Captions from this person will be hidden for you, and we'll review it.")) return
    const next = [...muted, entry.author]
    setMuted(next)
    try {
      localStorage.setItem('sw-muted', JSON.stringify(next))
    } catch {
      /* storage blocked */
    }
    try {
      setBoard(await call('POST', { action: 'report', day, clientId: getClientId(), id: entry.id }))
    } catch {
      /* hidden locally anyway */
    }
  }

  const share = async (caption) => {
    const q = new URLSearchParams({ ct: caption, cd: String(day) })
    if (name?.trim()) q.set('cn', name.trim())
    const url = `${location.origin}${import.meta.env.BASE_URL}#${q}`
    const msg = `I captioned today's painting on Sammy Word: "${caption}". Your turn.`
    if (offline) record('c', 'captioned')
    try {
      if (navigator.share && /Mobi|Android|iPhone/i.test(navigator.userAgent)) {
        await navigator.share({ title: 'Caption the Art', text: msg, url })
        return
      }
      await navigator.clipboard.writeText(`${msg} ${url}`)
      setShareMsg('Link copied. Send it to a friend.')
    } catch {
      setShareMsg(url)
    }
  }

  const hint = loading
    ? "Loading today's captions…"
    : offline
      ? 'The caption board is offline. You can still share yours as a link.'
      : board?.count
        ? `${board.count} ${board.count === 1 ? 'caption' : 'captions'} so far. Submit yours to see them.`
        : "Be the first to caption today's painting."

  const list = (board?.captions || []).filter((c) => c.mine || !muted.includes(c.author))

  return (
    <div className="cap">
      <header className="cap-bar">
        <button className="cap-back" onClick={onHome} aria-label="Back to the games">←</button>
        <span className="cap-title">🖼️ CAPTION THE ART</span>
        <span className="cap-day">ART #{day}</span>
      </header>

      {friend && (
        <>
          <p className="cap-label">{friend.name || 'A friend'} captioned it:</p>
          <MemeFrame meme={board?.meme} caption={friend.text} />
        </>
      )}

      {submitted && mine ? (
        <>
          <MemeFrame meme={board?.meme} caption={mine.text} />
          <button data-burst="c" className="cap-btn" onClick={() => share(mine.text)}>Share my caption</button>
          {shareMsg && <p className="cap-ok">{shareMsg}</p>}
          <section className="cap-list">
            <div className="cap-list-head">
              <span>TODAY'S CAPTIONS</span>
              <span>{list.length}</span>
            </div>
            <p className="cap-hint">
              {board.votedFor ? 'Thanks for voting. Refresh to see new ones.' : 'Vote for the best one. One vote, and not your own.'}
            </p>
            {list.length === 1 && <p className="cap-hint">Nobody else has captioned it yet. Check back later.</p>}
            {list.map((c) => (
              <div key={c.id} className={`cap-row ${board.votedFor === c.id ? 'voted' : ''}`}>
                <div className="cap-row-text">
                  <b>{c.text}</b>
                  <span className={c.mine ? 'you' : ''}>{c.mine ? `You${c.name ? ` · ${c.name}` : ''}` : c.name || 'Anonymous'}</span>
                </div>
                <div className="cap-row-votes">
                  <b>{c.votes}</b>
                  {c.mine ? (
                    <small>YOURS</small>
                  ) : board.votedFor === c.id ? (
                    <small className="ok">✓ VOTED</small>
                  ) : !board.votedFor ? (
                    <button className="cap-vote" data-burst="c" onClick={() => vote(c.id)} disabled={busy}>VOTE</button>
                  ) : null}
                </div>
                {!c.mine && (
                  <button className="cap-flag" onClick={() => report(c)} aria-label="Report caption">⚑</button>
                )}
              </div>
            ))}
            <button className="cap-link" onClick={load}>Refresh</button>
          </section>
        </>
      ) : (
        <>
          <MemeFrame meme={board?.meme} caption={draft || null} />
          <div className="cap-compose">
            <textarea
              rows={2}
              value={text}
              maxLength={MAX}
              placeholder="Write a caption"
              onChange={(e) => setText(e.target.value.slice(0, MAX))}
            />
            <div className="cap-meta">
              <span>{hint}</span>
              <span>{text.length}/{MAX}</span>
            </div>
            <label className="cap-name">
              Name (optional)
              <input value={name || ''} maxLength={20} onChange={(e) => setName(e.target.value)} />
            </label>
            <p className="cap-rules">
              Be kind. No hate, harassment, threats or sexual content. Slurs and sexual terms are filtered, and reported
              captions are hidden and reviewed. Submitting means you agree to these rules.{' '}
              <a href="https://www.samarei.com/sammyword/support" target="_blank" rel="noreferrer">Report a problem or contact us</a>
            </p>
            {offline ? (
              <button data-burst="c" className="cap-btn" disabled={!draft} onClick={() => share(draft)}>Share my caption</button>
            ) : (
              <button className="cap-btn" data-burst="c" disabled={!draft || busy || loading} onClick={submit}>
                {busy ? 'Submitting…' : 'Submit'}
              </button>
            )}
            {shareMsg && <p className="cap-ok">{shareMsg}</p>}
          </div>
        </>
      )}
      {problem && <p className="cap-problem">{problem}</p>}
    </div>
  )
}
