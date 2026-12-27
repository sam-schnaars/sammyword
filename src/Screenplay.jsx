import { useCallback, useEffect, useLayoutEffect, useRef, useState } from 'react'
import './screenplay.css'
import {
  KINDS,
  KIND_ORDER,
  MAX_TEXT,
  MAX_TITLE,
  autoKind,
  colorFor,
  cycleKind,
  dayNumber,
  fetchScript,
  loadLocal,
  myRoom,
  newLineId,
  saveLocal,
  shareLink,
  toPlainText,
  writeScript,
} from './screenplay.js'
import { getClientId } from './leaderboard.js'
import { record, streak as gameStreak } from './dailyStore.js'

const POLL_MS = 2500
const SAVE_MS = 450

// The short hash the server tags this browser's lines with (sha256 of
// "sp|<clientId>", first 10 hex), so "you" can be told apart.
async function authorHash() {
  try {
    const bytes = new TextEncoder().encode(`sp|${getClientId()}`)
    const digest = await crypto.subtle.digest('SHA-256', bytes)
    return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, '0')).join('').slice(0, 10)
  } catch {
    return null
  }
}

const initials = (n) => (n || '?').trim().slice(0, 1).toUpperCase() || '?'

// Screenplay: a shared screenplay written together, Google-Docs style. Each
// line is a screenplay element (scene heading, action, character, dialogue…)
// formatted on a paper page. Everyone with the link edits the same script live;
// a colored bar shows who wrote each line and name tags show where others are
// typing. Any day someone adds a line keeps the script's streak going.
export default function Screenplay({ room: startRoom, name, setName, onHome }) {
  const [room, setRoom] = useState(() => startRoom || myRoom())
  const [doc, setDoc] = useState({ title: '', lines: [] })
  const [info, setInfo] = useState({ here: [] })
  const [mode, setMode] = useState('loading') // 'loading' | 'live' | 'offline'
  const [status, setStatus] = useState({ kind: 'saved' })
  const [focusId, setFocusId] = useState(null)
  const [me, setMe] = useState(null)
  const [shareMsg, setShareMsg] = useState('')

  const docRef = useRef(doc)
  docRef.current = doc
  const vRef = useRef(null)
  const modeRef = useRef(mode)
  modeRef.current = mode
  const focusRef = useRef(null)
  const nameRef = useRef(name)
  nameRef.current = name
  const meRef = useRef(null)
  const queue = useRef(Promise.resolve())
  const inFlight = useRef(0)
  const timers = useRef(new Map()) // line id (or 'title') → pending save
  const inputs = useRef(new Map())
  const pendingFocus = useRef(null) // { id, at: 'start' | 'end' }

  useEffect(() => {
    authorHash().then((a) => {
      meRef.current = a
      setMe(a)
    })
  }, [])

  const idle = () => inFlight.current === 0 && timers.current.size === 0

  // Take the server's view, unless we have edits it hasn't seen yet.
  const apply = useCallback((data) => {
    if (data.configured === false) {
      setMode('offline')
      setInfo({ here: [], prompt: data.prompt })
      return
    }
    setMode('live')
    setInfo({
      here: data.here || [],
      prompt: data.prompt,
      streak: data.streak,
      best: data.best,
      writersToday: data.writersToday,
      youToday: data.youToday,
    })
    if (data.lines && idle()) {
      vRef.current = data.v
      setDoc({ title: data.title || '', lines: data.lines })
    }
  }, [])

  // Load the room, then poll it.
  useEffect(() => {
    let alive = true
    vRef.current = null
    setMode('loading')
    fetchScript({ room, name: nameRef.current || '' })
      .then((d) => alive && apply(d))
      .catch(() => {
        if (!alive) return
        setMode('offline')
        setDoc(loadLocal(room))
      })
    return () => {
      alive = false
    }
  }, [room, apply])

  useEffect(() => {
    if (mode !== 'live') return
    const t = setInterval(() => {
      if (document.hidden) return
      fetchScript({ room, name: nameRef.current || '', focus: focusRef.current, since: vRef.current })
        .then(apply)
        .catch(() => {})
    }, POLL_MS)
    return () => clearInterval(t)
  }, [mode, room, apply])

  // Offline: keep the script in this browser.
  useEffect(() => {
    if (mode === 'offline') saveLocal(room, doc)
  }, [mode, room, doc])

  // Today counts toward the personal Screenplay streak once you've written.
  const countToday = useCallback(() => {
    const today = dayNumber()
    const mine = docRef.current.lines.filter(
      (l) => l.text && l.day === today && (!meRef.current || l.author === meRef.current || l.author === 'me'),
    ).length
    if (mine > 0) record('s', `${mine} line${mine === 1 ? '' : 's'}`)
  }, [])

  // Writes go out one at a time, in order.
  const send = useCallback(
    (action, payload, contentful = false) => {
      if (modeRef.current !== 'live') {
        if (contentful) countToday()
        return
      }
      inFlight.current++
      setStatus({ kind: 'saving' })
      queue.current = queue.current
        .then(() => writeScript(room, action, { ...payload, name: nameRef.current || '' }))
        .then((data) => {
          inFlight.current--
          setStatus({ kind: 'saved' })
          apply(data)
          if (contentful) countToday()
        })
        .catch((err) => {
          inFlight.current--
          setStatus({ kind: 'error', message: err.message || "Couldn't save" })
        })
    },
    [room, apply, countToday],
  )

  const lineById = (id) => docRef.current.lines.find((l) => l.id === id)

  const saveLine = useCallback(
    (id) => {
      clearTimeout(timers.current.get(id))
      timers.current.delete(id)
      const l = lineById(id)
      if (l) send('edit', { id, kind: l.kind, text: l.text }, Boolean(l.text))
    },
    [send],
  )

  const schedule = (id, fn, ms = SAVE_MS) => {
    clearTimeout(timers.current.get(id))
    timers.current.set(
      id,
      setTimeout(() => {
        timers.current.delete(id)
        fn()
      }, ms),
    )
  }

  const patchLine = (id, patch) => {
    const lines = docRef.current.lines.map((l) => (l.id === id ? { ...l, ...patch } : l))
    docRef.current = { ...docRef.current, lines }
    setDoc(docRef.current)
  }

  const onText = (id, raw) => {
    const text = raw.replace(/\s*\n\s*/g, ' ').slice(0, MAX_TEXT)
    const l = lineById(id)
    patchLine(id, { text, kind: autoKind(l.kind, text), author: meRef.current || 'me', name: nameRef.current || l.name })
    schedule(id, () => saveLine(id))
  }

  const setKind = (id, kind) => {
    patchLine(id, { kind })
    saveLine(id)
  }

  const insertAfter = (afterId, kind) => {
    const line = { id: newLineId(), kind, text: '', name: nameRef.current || '', author: meRef.current || 'me', day: dayNumber() }
    const lines = [...docRef.current.lines]
    const i = afterId ? lines.findIndex((l) => l.id === afterId) : -1
    lines.splice(i + 1, 0, line)
    docRef.current = { ...docRef.current, lines }
    setDoc(docRef.current)
    if (afterId && timers.current.has(afterId)) saveLine(afterId)
    send('insert', { id: line.id, after: afterId, kind, text: '' })
    pendingFocus.current = { id: line.id, at: 'end' }
  }

  const removeLine = (id) => {
    const lines = docRef.current.lines
    const i = lines.findIndex((l) => l.id === id)
    clearTimeout(timers.current.get(id))
    timers.current.delete(id)
    docRef.current = { ...docRef.current, lines: lines.filter((l) => l.id !== id) }
    setDoc(docRef.current)
    send('delete', { id })
    if (i > 0) pendingFocus.current = { id: lines[i - 1].id, at: 'end' }
  }

  const focusLine = (id, at = 'end') => {
    const el = inputs.current.get(id)
    if (!el) return
    el.focus()
    const p = at === 'start' ? 0 : el.value.length
    el.setSelectionRange(p, p)
  }

  useEffect(() => {
    const f = pendingFocus.current
    if (f && inputs.current.get(f.id)) {
      pendingFocus.current = null
      focusLine(f.id, f.at)
    }
  })

  const onKeyDown = (e, line, index) => {
    const el = e.currentTarget
    const lines = docRef.current.lines
    if (e.key === 'Enter' && !e.shiftKey) {
      e.preventDefault()
      if (!line.text.trim()) {
        if (line.kind !== 'a') setKind(line.id, 'a')
        return
      }
      insertAfter(line.id, KINDS[line.kind].next)
    } else if (e.key === 'Tab') {
      e.preventDefault()
      setKind(line.id, cycleKind(line.kind, e.shiftKey))
    } else if (e.key === 'Backspace' && line.text === '') {
      e.preventDefault()
      removeLine(line.id)
    } else if (e.key === 'ArrowUp' && el.selectionStart === 0 && index > 0) {
      e.preventDefault()
      focusLine(lines[index - 1].id, 'end')
    } else if (e.key === 'ArrowDown' && el.selectionEnd === el.value.length && index < lines.length - 1) {
      e.preventDefault()
      focusLine(lines[index + 1].id, 'start')
    }
  }

  const onTitle = (raw) => {
    const title = raw.slice(0, MAX_TITLE)
    docRef.current = { ...docRef.current, title }
    setDoc(docRef.current)
    schedule('title', () => send('title', { title: docRef.current.title }), 700)
  }

  const share = async () => {
    const url = shareLink(room)
    history.replaceState(null, '', `#s=${room}`)
    try {
      if (navigator.share && /Mobi|Android|iPhone/i.test(navigator.userAgent)) {
        await navigator.share({ title: doc.title || 'Our screenplay', text: 'Write this screenplay with me', url })
        return
      }
      await navigator.clipboard.writeText(url)
      setShareMsg('Link copied. Anyone with it can write.')
    } catch {
      setShareMsg(url)
    }
    setTimeout(() => setShareMsg(''), 4000)
  }

  const copyText = async () => {
    try {
      await navigator.clipboard.writeText(toPlainText(doc.title, doc.lines))
      setShareMsg('Script copied as text.')
    } catch {
      setShareMsg("Couldn't copy.")
    }
    setTimeout(() => setShareMsg(''), 3000)
  }

  const newScript = () => {
    if (!window.confirm('Start a new, empty script? This one stays at its link.')) return
    const fresh = Array.from(crypto.getRandomValues(new Uint8Array(20)), (b) => 'abcdefghijkmnpqrstuvwxyz23456789'[b % 32]).join('')
    try {
      localStorage.setItem('sw-script-room', fresh)
    } catch {
      /* storage blocked */
    }
    history.replaceState(null, '', `#s=${fresh}`)
    setDoc({ title: '', lines: [] })
    setRoom(fresh)
  }

  const focused = focusId ? lineById(focusId) : null
  const others = info.here || []
  const typingAt = new Map()
  for (const p of others) if (p.focus) typingAt.set(p.focus, [...(typingAt.get(p.focus) || []), p])
  const mineToday = gameStreak('s')
  const pages = Math.max(1, Math.ceil(doc.lines.length / 55))

  return (
    <div className="sp-page">
      <header className="sp-bar">
        <button className="sp-back" onClick={onHome} aria-label="Back to modes">←</button>
        <span className="sp-logo" aria-hidden>🎬</span>
        <div className="sp-titles">
          <input
            className="sp-title"
            value={doc.title}
            placeholder="Untitled screenplay"
            maxLength={MAX_TITLE}
            onChange={(e) => onTitle(e.target.value)}
            onBlur={() => timers.current.has('title') && send('title', { title: docRef.current.title })}
            aria-label="Script title"
          />
          <span className={`sp-status ${status.kind}`}>
            {mode === 'loading'
              ? 'Opening…'
              : mode === 'offline'
                ? 'Offline · saved in this browser'
                : status.kind === 'saving'
                  ? 'Saving…'
                  : status.kind === 'error'
                    ? status.message
                    : 'All changes saved'}
          </span>
        </div>
        <div className="sp-people">
          {others.slice(0, 4).map((p) => (
            <span key={p.author} className="sp-avatar" style={{ background: colorFor(p.author) }} title={`${p.name || 'Someone'} is here`}>
              {initials(p.name)}
            </span>
          ))}
          {me && (
            <span className="sp-avatar you" style={{ background: colorFor(me) }} title="You">
              {initials(name)}
            </span>
          )}
        </div>
        <button data-burst="s" className="sp-share" onClick={share} disabled={mode !== 'live'}>
          Share
        </button>
      </header>

      <div className="sp-tools" role="toolbar" aria-label="Element type">
        {KIND_ORDER.map((k) => (
          <button
            key={k}
            className={`sp-kind ${focused?.kind === k ? 'on' : ''}`}
            disabled={!focused}
            onMouseDown={(e) => e.preventDefault()}
            onClick={() => focused && setKind(focused.id, k)}
            title={`${KINDS[k].label} (Tab cycles)`}
          >
            {KINDS[k].short}
          </button>
        ))}
      </div>

      <div className="sp-scroll">
        <section className="sp-day">
          <div className="sp-streak">
            <span className="sp-flame">🔥</span>
            <span>
              <b>{mode === 'live' ? info.streak || 0 : mineToday}</b> day streak
              {mode === 'live' && info.best > 1 && <span className="sp-dim"> · best {info.best}</span>}
            </span>
            <span className="sp-dim sp-today">
              {mode === 'live'
                ? info.youToday
                  ? `✓ You wrote today${info.writersToday > 1 ? ` · ${info.writersToday} writers` : ''}`
                  : info.writersToday > 0
                    ? `${info.writersToday} wrote today · add a line`
                    : 'Add a line today to keep it going'
                : 'Days in a row you wrote'}
            </span>
          </div>
          {info.prompt && (
            <p className="sp-prompt">
              <span className="sp-dim">Day {dayNumber()} prompt · </span>
              {info.prompt}
            </p>
          )}
          {!name && (
            <label className="sp-name">
              Your name
              <input value={name || ''} maxLength={20} placeholder="so friends see who wrote what" onChange={(e) => setName(e.target.value)} />
            </label>
          )}
        </section>

        <article className="sp-paper" style={{ minHeight: `${pages * 11 * 0.75}in` }}>
          {doc.title && <p className="sp-cover">{doc.title}</p>}
          {doc.lines.length === 0 && mode !== 'loading' && (
            <button className="sp-start" data-burst="s" onClick={() => insertAfter(null, 's')}>
              + Start with a scene heading
              <span>INT. SOMEWHERE - NIGHT</span>
            </button>
          )}
          {doc.lines.map((l, i) => {
            const by = typingAt.get(l.id)
            const mine = me && l.author === me
            return (
              <div key={l.id} className={`sp-line k-${l.kind} ${focusId === l.id ? 'focus' : ''}`}>
                <span
                  className="sp-gutter"
                  style={{ background: l.author === 'me' ? colorFor(me) : colorFor(l.author) }}
                  title={`${mine || l.author === 'me' ? 'You' : l.name || 'Someone'} · day ${l.day}`}
                />
                <LineInput
                  line={l}
                  register={(el) => (el ? inputs.current.set(l.id, el) : inputs.current.delete(l.id))}
                  onChange={(v) => onText(l.id, v)}
                  onKeyDown={(e) => onKeyDown(e, l, i)}
                  onFocus={() => {
                    setFocusId(l.id)
                    focusRef.current = l.id
                  }}
                  onBlur={() => {
                    if (timers.current.has(l.id)) saveLine(l.id)
                  }}
                />
                {by && (
                  <span className="sp-cursors">
                    {by.map((p) => (
                      <span key={p.author} style={{ background: colorFor(p.author) }}>
                        {p.name || 'Someone'}
                      </span>
                    ))}
                  </span>
                )}
              </div>
            )
          })}
          {doc.lines.length > 0 && (
            <button className="sp-add" data-burst="s" onClick={() => insertAfter(doc.lines.at(-1).id, KINDS[doc.lines.at(-1).kind].next)}>
              + line
            </button>
          )}
        </article>

        <footer className="sp-foot">
          <p className="sp-help">
            <b>Enter</b> new line · <b>Tab</b> change element · type <b>INT.</b>/<b>EXT.</b> for a scene heading
          </p>
          <div className="sp-foot-row">
            <button onClick={copyText} disabled={!doc.lines.length}>Copy as text</button>
            <button onClick={newScript}>New script</button>
          </div>
          {shareMsg && <p className="sp-toast">{shareMsg}</p>}
          <p className="sp-dim sp-rules">
            Anyone with the link can read and edit this script. Be kind: slurs and sexual terms are filtered.
          </p>
        </footer>
      </div>
    </div>
  )
}

// One auto-growing line of the script.
function LineInput({ line, register, onChange, onKeyDown, onFocus, onBlur }) {
  const ref = useRef(null)
  useLayoutEffect(() => {
    const el = ref.current
    if (!el) return
    el.style.height = 'auto'
    el.style.height = `${el.scrollHeight}px`
  }, [line.text, line.kind])
  return (
    <textarea
      ref={(el) => {
        ref.current = el
        register(el)
      }}
      className="sp-input"
      rows={1}
      value={line.text}
      placeholder={KINDS[line.kind].placeholder}
      maxLength={MAX_TEXT + 2}
      spellCheck
      onChange={(e) => onChange(e.target.value)}
      onKeyDown={onKeyDown}
      onFocus={onFocus}
      onBlur={onBlur}
    />
  )
}
