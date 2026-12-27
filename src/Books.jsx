import { useCallback, useEffect, useRef, useState } from 'react'
import './books.css'
import {
  clubAction,
  clubLink,
  fetchClub,
  fetchPart,
  fetchShelf,
  localAction,
  localClub,
  myClub,
} from './books.js'
import { record } from './dailyStore.js'

const FONT_SIZES = [16, 18, 20, 23]

function loadFont() {
  try {
    const i = Number(localStorage.getItem('sw-book-font'))
    return Number.isInteger(i) && i >= 0 && i < FONT_SIZES.length ? i : 1
  } catch {
    return 1
  }
}

// A cover: the book's color, title and author, set like an old paperback.
function Cover({ book, small = false, onClick }) {
  const El = onClick ? 'button' : 'div'
  return (
    <El className={`bk-cover ${small ? 'small' : ''}`} style={{ '--c': book.color }} onClick={onClick}>
      <span className="bk-cover-band" />
      <span className="bk-cover-title">{book.title}</span>
      <span className="bk-cover-author">{book.author}</span>
    </El>
  )
}

const yearText = (y) => (y < 0 ? `${-y} BC` : y < 1000 ? `${y} AD` : String(y))

// Book Club: a shelf of great free books, and a commitment to read one short
// part (~7 minutes) a day, alone or with friends. A club is shared by link;
// everyone in it reads the same book at their own pace, and the club keeps a
// streak for every day someone read.
export default function Books({ room: startRoom, name, setName, onHome }) {
  const [room] = useState(() => startRoom || myClub())
  const [shelf, setShelf] = useState(null)
  const [shelfError, setShelfError] = useState('')
  const [club, setClub] = useState(null)
  const [view, setView] = useState({ screen: 'shelf' })
  const [part, setPart] = useState(null)
  const [partError, setPartError] = useState('')
  const [lengths, setLengths] = useState({})
  const [done, setDone] = useState(null) // { part, streak } after marking a part read
  const [busy, setBusy] = useState(false)
  const [toast, setToast] = useState('')
  const [font, setFont] = useState(loadFont)
  const local = club?.configured === false
  const nameRef = useRef(name)
  nameRef.current = name
  const topRef = useRef(null)

  const say = (msg, ms = 3500) => {
    setToast(msg)
    setTimeout(() => setToast(''), ms)
  }

  const loadClub = useCallback(
    () =>
      fetchClub(room, nameRef.current)
        .then((c) => setClub(c.configured === false ? localClub(room, nameRef.current) : c))
        .catch(() => setClub((c) => (c && c.configured !== false ? c : localClub(room, nameRef.current)))),
    [room],
  )

  useEffect(() => {
    fetchShelf()
      .then((d) => setShelf(d.books))
      .catch(() => setShelfError("Couldn't load the shelf. Check your connection and try again."))
    loadClub()
  }, [loadClub])

  // Keep the members list fresh while the shelf is up.
  useEffect(() => {
    if (view.screen !== 'shelf' || local) return
    const t = setInterval(() => !document.hidden && loadClub(), 20000)
    return () => clearInterval(t)
  }, [view.screen, local, loadClub])

  const act = async (action, data) => {
    if (local) {
      const c = localAction(room, action, data, nameRef.current)
      setClub(c)
      return c
    }
    const c = await clubAction(room, action, data, nameRef.current || '')
    setClub(c)
    return c
  }

  const bookById = (id) => shelf?.find((b) => b.id === Number(id))
  const current = club?.book ? bookById(club.book) : null

  // Open a part in the reader.
  const openPart = useCallback((id, n) => {
    setDone(null)
    setPart(null)
    setPartError('')
    setView({ screen: 'read', id, part: n })
    fetchPart(id, n)
      .then((p) => {
        setPart(p)
        setLengths((l) => ({ ...l, [id]: p.parts }))
      })
      .catch((e) => setPartError(e.message || "Couldn't load this part."))
    topRef.current?.scrollTo?.({ top: 0 })
    window.scrollTo?.(0, 0)
  }, [])

  // Learn a book's length (its part count) for the detail page and the club card.
  const lengthId = view.screen === 'book' ? view.id : view.screen === 'shelf' ? club?.book : null
  useEffect(() => {
    if (!lengthId || lengths[lengthId]) return
    fetchPart(lengthId, 1)
      .then((p) => setLengths((l) => ({ ...l, [lengthId]: p.parts })))
      .catch(() => {})
  }, [lengthId, lengths])

  const nextPart = (id) => {
    const read = club?.book === Number(id) ? club.you.part : 0
    const total = lengths[id]
    return total ? Math.min(read + 1, total) : read + 1
  }

  const commit = async (book) => {
    if (club?.book && club.book !== book.id) {
      const from = bookById(club.book)?.title || 'the current book'
      if (!window.confirm(`Switch the club from ${from} to ${book.title}? Everyone's place in ${from} is kept.`)) return
    }
    setBusy(true)
    try {
      await act('book', { book: book.id })
      openPart(book.id, nextPart(book.id) || 1)
    } catch (e) {
      say(e.message)
    } finally {
      setBusy(false)
    }
  }

  const markRead = async () => {
    if (!part) return
    setBusy(true)
    try {
      if (club?.book !== part.book.id) await act('book', { book: part.book.id })
      const c = await act('read', { part: part.part })
      record('b', `part ${part.part}`)
      setDone({ part: part.part, streak: c.you.streak, finished: part.part >= part.parts })
    } catch (e) {
      say(e.message || "Couldn't save. Try again.")
    } finally {
      setBusy(false)
    }
  }

  const share = async () => {
    const url = clubLink(room)
    history.replaceState(null, '', `#club=${room}`)
    const text = current ? `Read ${current.title} with me: one short part a day.` : 'Start a book club with me: one short part a day.'
    try {
      if (navigator.share && /Mobi|Android|iPhone/i.test(navigator.userAgent)) {
        await navigator.share({ title: 'Book Club', text, url })
        return
      }
      await navigator.clipboard.writeText(`${text} ${url}`)
      say('Invite link copied. Friends who open it join this club.')
    } catch {
      say(url, 8000)
    }
  }

  const setFontSize = (i) => {
    setFont(i)
    try {
      localStorage.setItem('sw-book-font', String(i))
    } catch {
      /* storage blocked */
    }
  }

  // --- Screens ----------------------------------------------------------------

  if (view.screen === 'read') {
    const book = bookById(view.id) || part?.book
    const total = part?.parts || lengths[view.id]
    const readUpTo = club?.book === Number(view.id) ? club.you.part : 0
    const already = view.part <= readUpTo
    return (
      <div className="bk-page bk-reading" ref={topRef}>
        <header className="bk-readbar">
          <button className="bk-back" onClick={() => setView({ screen: 'shelf' })} aria-label="Back to the shelf">←</button>
          <div className="bk-readtitle">
            <b>{book?.title || 'Loading…'}</b>
            <span>
              Part {view.part}
              {total ? ` of ${total}` : ''}
              {part ? ` · ${part.minutes} min` : ''}
            </span>
          </div>
          <div className="bk-font">
            <button onClick={() => setFontSize(Math.max(0, font - 1))} disabled={font === 0} aria-label="Smaller text">A−</button>
            <button onClick={() => setFontSize(Math.min(FONT_SIZES.length - 1, font + 1))} disabled={font === FONT_SIZES.length - 1} aria-label="Bigger text">A+</button>
          </div>
        </header>
        {total ? <div className="bk-progress"><span style={{ width: `${(view.part / total) * 100}%` }} /></div> : null}

        <article className="bk-paper" style={{ fontSize: FONT_SIZES[font] }}>
          {partError && (
            <p className="bk-error">
              {partError} <button onClick={() => openPart(view.id, view.part)}>Retry</button>
            </p>
          )}
          {!part && !partError && <p className="bk-loading">Opening the book…</p>}
          {part && !part.blocks[0]?.h && part.chapter && <p className="bk-continued">{part.chapter}, continued</p>}
          {part?.blocks.map((b, i) =>
            b.h ? (
              <h2 key={i} className="bk-h">{b.h}</h2>
            ) : (
              <p key={i} className={b.p.includes('\n') ? 'bk-verse' : ''}>{b.p}</p>
            ),
          )}
        </article>

        {part && (
          <footer className="bk-end">
            {done ? (
              <div className="bk-done">
                <div className="bk-done-flame">🔥</div>
                <p className="bk-done-big">{done.finished ? `You finished ${book.title}!` : `Part ${done.part} done`}</p>
                <p>
                  {done.streak} day streak{done.streak === 1 ? '. Come back tomorrow for day 2' : ''}
                  {!done.finished && done.streak !== 1 ? '. See you tomorrow' : ''}
                </p>
                <div className="bk-row">
                  {!done.finished && (
                    <button className="bk-btn ghost" onClick={() => openPart(view.id, done.part + 1)}>Keep reading</button>
                  )}
                  <button data-burst="b" className="bk-btn" onClick={share}>Invite friends</button>
                  <button className="bk-btn ghost" onClick={() => setView({ screen: 'shelf' })}>Shelf</button>
                </div>
              </div>
            ) : (
              <>
                <button className="bk-btn big" data-burst="b" onClick={markRead} disabled={busy}>
                  {already ? `✓ Read · mark part ${view.part} again` : `✓ I read part ${view.part}`}
                </button>
                <p className="bk-dim">Finishing one part a day keeps your streak.</p>
              </>
            )}
            <div className="bk-nav">
              <button disabled={view.part <= 1} onClick={() => openPart(view.id, view.part - 1)}>← Part {view.part - 1}</button>
              <button disabled={!!total && view.part >= total} onClick={() => openPart(view.id, view.part + 1)}>Part {view.part + 1} →</button>
            </div>
          </footer>
        )}
        {toast && <p className="bk-toast">{toast}</p>}
      </div>
    )
  }

  if (view.screen === 'book') {
    const book = bookById(view.id)
    if (!book) return null
    const isCurrent = club?.book === book.id
    const total = lengths[book.id]
    return (
      <div className="bk-page">
        <header className="bk-bar">
          <button className="bk-back" onClick={() => setView({ screen: 'shelf' })} aria-label="Back to the shelf">←</button>
          <span className="bk-bar-title">BOOK CLUB</span>
        </header>
        <section className="bk-detail">
          <Cover book={book} />
          <h1>{book.title}</h1>
          <p className="bk-by">{book.author} · {yearText(book.year)}</p>
          <p className="bk-blurb">{book.blurb}</p>
          <p className="bk-length">
            {total ? `${total} parts · about 7 minutes each · ${Math.round(total / 30) > 1 ? `about ${Math.round(total / 30)} months` : 'about a month'} at a part a day` : 'Measuring…'}
          </p>
          {isCurrent ? (
            <button className="bk-btn big" onClick={() => openPart(book.id, nextPart(book.id))}>
              Continue · part {nextPart(book.id)}
            </button>
          ) : (
            <button className="bk-btn big" data-burst="b" onClick={() => commit(book)} disabled={busy}>
              {club?.book ? 'Switch the club to this book' : 'Commit: one part a day'}
            </button>
          )}
          <button className="bk-link" onClick={() => openPart(book.id, 1)}>Just peek at part 1</button>
          <p className="bk-dim">Free and public domain, from Project Gutenberg.</p>
        </section>
        {toast && <p className="bk-toast">{toast}</p>}
      </div>
    )
  }

  // The shelf.
  const you = club?.you
  const others = (club?.members || []).filter((m) => m.reader !== you?.reader)
  return (
    <div className="bk-page">
      <header className="bk-bar">
        <button className="bk-back" onClick={onHome} aria-label="Back to modes">←</button>
        <span className="bk-bar-title">📚 BOOK CLUB</span>
        <button data-burst="b" className="bk-share" onClick={share} disabled={local}>Invite</button>
      </header>

      {current ? (
        <section className="bk-club">
          <Cover book={current} small onClick={() => setView({ screen: 'book', id: current.id })} />
          <div className="bk-club-body">
            <p className="bk-dim">{others.length ? `Your club is reading` : 'You committed to'}</p>
            <h2>{current.title}</h2>
            <p className="bk-club-place">
              {you.part
                ? lengths[current.id]
                  ? `You've read ${you.part} of ${lengths[current.id]} parts`
                  : `You've read ${you.part} part${you.part === 1 ? '' : 's'}`
                : 'One short part a day'}
            </p>
            <div className="bk-streaks">
              <span className={you.today ? 'lit' : ''}>🔥 <b>{you.streak}</b> your streak</span>
              {!local && others.length > 0 && <span>👥 <b>{club.streak}</b> club streak</span>}
            </div>
            <button className="bk-btn big" onClick={() => openPart(current.id, nextPart(current.id))}>
              {you.today ? `✓ Done today · read part ${nextPart(current.id)}` : `Read today's part (${nextPart(current.id)})`}
            </button>
          </div>
        </section>
      ) : (
        <section className="bk-intro">
          <h2>Great books, 7 minutes a day</h2>
          <p>
            Pick a book and commit to one short part a day. Invite friends and read it together: everyone sees each
            other's place and the club keeps a streak.
          </p>
        </section>
      )}

      {club && (others.length > 0 || current) && (
        <section className="bk-members">
          <h3>{others.length ? `${others.length + 1} reading` : 'Just you so far'}</h3>
          <ul>
            {[you, ...others].map((m) => (
              <li key={m.reader} className={m.reader === you.reader ? 'you' : ''}>
                <span className="bk-m-name">{m.reader === you.reader ? `${name || 'You'} (you)` : m.name || 'Someone'}</span>
                <span className="bk-m-part">{m.part ? `part ${m.part}` : 'not started'}</span>
                <span className="bk-m-streak">{m.streak ? `🔥${m.streak}` : ''}</span>
                <span className="bk-m-today">{m.today ? '✓' : ''}</span>
              </li>
            ))}
          </ul>
          {!others.length && !local && (
            <button data-burst="b" className="bk-link" onClick={share}>Invite a friend to read along →</button>
          )}
          {!name && (
            <label className="bk-name">
              Your name
              <input value={name || ''} maxLength={20} placeholder="so the club knows who's reading" onChange={(e) => setName(e.target.value)} />
            </label>
          )}
        </section>
      )}

      <section className="bk-shelf">
        <h3>The shelf</h3>
        {shelfError && <p className="bk-error">{shelfError}</p>}
        {!shelf && !shelfError && <p className="bk-loading">Dusting the shelf…</p>}
        <div className="bk-grid">
          {shelf?.map((b) => (
            <div key={b.id} className="bk-item">
              <Cover book={b} onClick={() => setView({ screen: 'book', id: b.id })} />
              {club?.book === b.id && <span className="bk-badge">Reading</span>}
            </div>
          ))}
        </div>
        <p className="bk-dim bk-foot">
          Every book here is free and public domain, from Project Gutenberg.
          {local ? ' Offline: your place is saved in this browser.' : ''}
        </p>
      </section>
      {toast && <p className="bk-toast">{toast}</p>}
    </div>
  )
}
