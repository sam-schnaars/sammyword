import { Component, useEffect, useMemo, useRef, useState, lazy, Suspense } from 'react'
import { burst } from './burst.js'
import './cafe.css'
import Sprite from './Sprite.jsx'
const CafeMap = lazy(() => import('./CafeMap.jsx'))

// If the map can't load (offline, a stale chunk after a deploy), the picker
// carries on without it.
class MapGuard extends Component {
  state = { failed: false }
  static getDerivedStateFromError() { return { failed: true } }
  render() { return this.state.failed ? <div className="cm cm-off" /> : this.props.children }
}
import TimePicker from './TimePicker.jsx'
import { loadName } from './share.js'
import {
  at, cafesNear, dayChoices, defaultTime, distText, inviteText, inviteUrl, locate, mapsUrl, pick,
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
  const [reel, setReel] = useState(null) // the cafe the spin is passing over
  const [here, setHere] = useState(null)
  const shown = useRef(new Set())
  const days = useMemo(() => dayChoices(), [])
  const [day, setDay] = useState(0)
  const [time, setTime] = useState(() => defaultTime())
  const [spot, setSpot] = useState('')
  const [shareMsg, setShareMsg] = useState('')

  async function find(how) {
    setProblem(null)
    setPhase('loading')
    try {
      const where = how === 'here' ? await locate() : { q: place.trim() }
      setHere(how === 'here' ? where : null)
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
    setCafe(null)
    let i = 0
    let last = null
    const steps = 12
    const tick = () => {
      if (i >= steps) {
        setReel(null)
        setCafe(choice)
        setPhase('plan')
        // Coffee pops out of the pin once the map has landed on it.
        setTimeout(() => burst(document.querySelector('.cm-head') || document.querySelector('.cm'), 'a', { count: 6 }), 1250)
        return
      }
      // Hop to a different cafe each step, slowing down like a wheel.
      let next
      do next = cafes[Math.floor(Math.random() * cafes.length)]
      while (next === last && cafes.length > 1)
      last = next
      setReel(next)
      i++
      setTimeout(tick, 90 + i * i * 3)
    }
    tick()
  }

  const where = spot.trim().slice(0, 60)
  const when = at(days[day].date, time).getTime()
  const data = cafe && { cafe, time: when, spot: where, name: loadName() }

  async function send(e) {
    burst(e?.currentTarget, 'a', { count: 7 })
    navigator.vibrate?.(18) // a tap where the browser supports it (Android); iOS gets it in the app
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

  const mapBlock = (
    <div className="cafe-mapwrap">
      <MapGuard><Suspense fallback={<div className="cm" />}><CafeMap center={found.center} cafes={found.cafes} focus={reel} picked={phase === 'spin' ? null : cafe} here={here} /></Suspense></MapGuard>
      {phase === 'spin' && reel && (
        <div className="cafe-hopping" aria-live="off">
          <span>picking…</span> {reel.name}
        </div>
      )}
    </div>
  )

  if (phase === 'spin') return mapBlock

  return (
    <>
      {mapBlock}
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
          {phase === 'plan' && <button className="cafe-btn" data-burst="a" onClick={() => spin(found.cafes)}>↻ Reroll</button>}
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
          <TimePicker value={time} onChange={setTime} />

          <p className="cafe-label">WHERE TO MEET <span className="cafe-opt">(optional)</span></p>
          <input className="cafe-custom" value={spot} onChange={(e) => setSpot(e.target.value)} maxLength={60}
            placeholder="e.g. out front, by the big window" aria-label="Where to meet (optional)" />

          <div className="cafe-summary">
            <b>{whenText(when)}</b>
            {where && <span>Meet: {where}</span>}
          </div>
          <button className="cafe-send" onClick={send}>Send the invite</button>
        </>
      )}

      {phase === 'sent' && (
        <>
          <div className="cafe-summary">
            <b>{whenText(when)}</b>
            {where && <span>Meet: {where}</span>}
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
          {invite.spot && <span>Meet: {invite.spot}</span>}
        </div>
        {past && <p className="cafe-sub">This one already happened.</p>}
        <div className="cafe-row">
          <a className="cafe-btn" href={mapsUrl(invite.cafe)} target="_blank" rel="noreferrer">Open in Maps</a>
          {!past && <button className="cafe-btn" data-burst="a" onClick={imIn}>I’m in</button>}
        </div>
        {msg && <p className="cafe-ok">{msg}</p>}
      </div>
      <button className="cafe-go" onClick={() => { history.replaceState(null, '', location.pathname); location.reload() }}>
        Pick my own random cafe
      </button>
    </>
  )
}
