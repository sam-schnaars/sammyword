import { useEffect, useMemo, useRef, useState } from 'react'
import './cafe.css'
import Sprite from './Sprite.jsx'
import { loadName } from './share.js'
import {
  SPOTS, at, cafesNear, dayChoices, defaultTime, distText, inviteText, inviteUrl, locate, mapsUrl, pick,
  readInviteFromUrl, whenText,
} from './cafe.js'

const reduceMotion = () => window.matchMedia?.('(prefers-reduced-motion: reduce)').matches

// Random Cafe: chance picks a cafe near you; you pick when and where to meet,
// then send it. Opening an invite link shows the plan instead.
export default function Cafe({ onHome }) {
  const [invite] = useState(() => readInviteFromUrl())
  return (
    <div className="cafe-page">
      <div className="cafe-card">
        <div className="cafe-top">
          <button className="cafe-back" onClick={onHome}>← Home</button>
        </div>
        <div className="cafe-title">
          <Sprite name="randomCafe" size={34} />
          <h1>Random Cafe</h1>
        </div>
        {invite ? <Invite invite={invite} /> : <Planner />}
      </div>
    </div>
  )
}

function Planner() {
  const [phase, setPhase] = useState('ask') // ask | loading | spin | plan | sent
  const [problem, setProblem] = useState(null)
  const [place, setPlace] = useState('')
  const [found, setFound] = useState(null) // { center, cafes }
  const [cafe, setCafe] = useState(null)
  const [reel, setReel] = useState('')
  const shown = useRef(new Set())
  const days = useMemo(() => dayChoices(), [])
  const [day, setDay] = useState(0)
  const [time, setTime] = useState(() => defaultTime())
  const [spot, setSpot] = useState(SPOTS[0])
  const [custom, setCustom] = useState('')
  const [shareMsg, setShareMsg] = useState('')

  async function find(how) {
    setProblem(null)
    setPhase('loading')
    try {
      const where = how === 'here' ? await locate() : { q: place.trim() }
      const res = await cafesNear(where)
      if (!res.cafes.length) throw new Error('No cafes found nearby. Try a busier spot or another neighborhood.')
      setFound(res)
      spin(res.cafes)
    } catch (e) {
      setProblem(e.message)
      setPhase('ask')
    }
  }

  function spin(cafes) {
    const choice = pick(cafes, shown.current)
    shown.current.add(choice.id)
    if (reduceMotion() || cafes.length < 2) {
      setCafe(choice)
      setPhase('plan')
      return
    }
    setPhase('spin')
    let i = 0
    const steps = 14
    const tick = () => {
      if (i >= steps) {
        setReel('')
        setCafe(choice)
        setPhase('plan')
        return
      }
      setReel(cafes[Math.floor(Math.random() * cafes.length)].name)
      i++
      setTimeout(tick, 45 + i * i * 2.2)
    }
    tick()
  }

  const where = spot === 'custom' ? custom.trim() || 'Inside' : spot
  const when = at(days[day].date, time).getTime()
  const data = cafe && { cafe, time: when, spot: where, name: loadName() }

  async function send() {
    const url = inviteUrl(data)
    const text = inviteText(data)
    try {
      if (navigator.share) {
        await navigator.share({ title: 'Random Cafe', text, url })
      } else {
        await navigator.clipboard.writeText(`${text}\n${url}`)
        setShareMsg('Invite copied. Paste it to your friends.')
      }
      setPhase('sent')
    } catch {
      /* cancelled */
    }
  }

  if (phase === 'ask' || phase === 'loading')
    return (
      <>
        <p className="cafe-lede">Let chance pick the coffee spot. Then choose when and where to meet, and send it to your friends.</p>
        <p className="cafe-privacy">
          Random Cafe uses your location to find cafes near you. It’s rounded to about 100 m and never stored.
        </p>
        <button className="cafe-go" onClick={() => find('here')} disabled={phase === 'loading'}>
          {phase === 'loading' ? 'Finding cafes…' : 'Use my location'}
        </button>
        <form className="cafe-place" onSubmit={(e) => { e.preventDefault(); if (place.trim()) find('place') }}>
          <input value={place} onChange={(e) => setPlace(e.target.value)} placeholder="or type a neighborhood, city…"
            aria-label="A place to search near" maxLength={100} />
          <button type="submit" className="cafe-btn" disabled={!place.trim() || phase === 'loading'}>Search</button>
        </form>
        {problem && <p className="cafe-problem">{problem}</p>}
      </>
    )

  if (phase === 'spin')
    return (
      <div className="cafe-reel" aria-live="off">
        <span>{reel}</span>
      </div>
    )

  return (
    <>
      <div className="cafe-pick">
        <p className="cafe-label">YOUR RANDOM CAFE</p>
        <h2>{cafe.name}</h2>
        <p className="cafe-sub">
          {[cafe.address, distText(cafe.dist)].filter(Boolean).join(' · ')}
          {found.center.label ? ` from ${found.center.label}` : ''}
        </p>
        {cafe.hours && <p className="cafe-sub">Hours: {cafe.hours}</p>}
        <div className="cafe-row">
          <a className="cafe-btn" href={mapsUrl(cafe)} target="_blank" rel="noreferrer">Open in Maps</a>
          {phase === 'plan' && <button className="cafe-btn" onClick={() => spin(found.cafes)}>↻ Reroll</button>}
        </div>
      </div>

      {phase === 'plan' && (
        <>
          <p className="cafe-label">WHEN</p>
          <div className="cafe-chips">
            {days.map((d, i) => (
              <button key={d.label} className={i === day ? 'on' : ''} onClick={() => setDay(i)} aria-pressed={i === day}>{d.label}</button>
            ))}
          </div>
          <input className="cafe-time" type="time" value={time} step={300} onChange={(e) => e.target.value && setTime(e.target.value)} aria-label="Time" />

          <p className="cafe-label">WHERE TO MEET</p>
          <div className="cafe-chips">
            {SPOTS.map((s) => (
              <button key={s} className={spot === s ? 'on' : ''} onClick={() => setSpot(s)} aria-pressed={spot === s}>{s}</button>
            ))}
            <button className={spot === 'custom' ? 'on' : ''} onClick={() => setSpot('custom')} aria-pressed={spot === 'custom'}>Somewhere else…</button>
          </div>
          {spot === 'custom' && (
            <input className="cafe-custom" value={custom} onChange={(e) => setCustom(e.target.value)} maxLength={60}
              placeholder="e.g. by the big window" aria-label="Where to meet" autoFocus />
          )}

          <div className="cafe-summary">
            <b>{whenText(when)}</b>
            <span>Meet: {where.toLowerCase()}</span>
          </div>
          <button className="cafe-go" onClick={send}>Send the invite</button>
        </>
      )}

      {phase === 'sent' && (
        <>
          <div className="cafe-summary">
            <b>{whenText(when)}</b>
            <span>Meet: {where.toLowerCase()}</span>
          </div>
          {shareMsg && <p className="cafe-ok">{shareMsg}</p>}
          <button className="cafe-btn" onClick={() => { setShareMsg(''); setPhase('plan') }}>Change the plan</button>
        </>
      )}
    </>
  )
}

function Invite({ invite }) {
  const [msg, setMsg] = useState('')
  const past = invite.time < Date.now() - 2 * 3600 * 1000
  useEffect(() => { document.title = `${invite.cafe.name} · Random Cafe` }, [invite])

  async function imIn() {
    const who = loadName()
    const text = `${who ? `${who} is` : 'I’m'} in ☕ See you at ${invite.cafe.name}, ${whenText(invite.time)}.`
    try {
      if (navigator.share) await navigator.share({ text })
      else {
        await navigator.clipboard.writeText(text)
        setMsg('Copied. Send it back to them.')
      }
    } catch {
      /* cancelled */
    }
  }

  return (
    <>
      <p className="cafe-lede">{invite.name || 'A friend'} picked a random cafe.</p>
      <div className="cafe-pick">
        <p className="cafe-label">THE PLAN</p>
        <h2>{invite.cafe.name}</h2>
        {invite.cafe.address && <p className="cafe-sub">{invite.cafe.address}</p>}
        <div className="cafe-summary">
          <b>{whenText(invite.time)}</b>
          <span>Meet: {invite.spot.toLowerCase()}</span>
        </div>
        {past && <p className="cafe-sub">This one already happened.</p>}
        <div className="cafe-row">
          <a className="cafe-btn" href={mapsUrl(invite.cafe)} target="_blank" rel="noreferrer">Open in Maps</a>
          {!past && <button className="cafe-btn" onClick={imIn}>I’m in</button>}
        </div>
        {msg && <p className="cafe-ok">{msg}</p>}
      </div>
      <button className="cafe-go" onClick={() => { history.replaceState(null, '', location.pathname); location.reload() }}>
        Pick my own random cafe
      </button>
    </>
  )
}
