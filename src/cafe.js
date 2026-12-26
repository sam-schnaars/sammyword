// Random Cafe: let chance pick the coffee spot, then pick when and where to
// meet and send it to friends. Mirrors ios/SammyWordMessages/RandomCafe.swift.
// Cafes come from api/cafes.js (OpenStreetMap) on both platforms.
import { fromB64Url, toB64Url } from './share.js'

const API = `${import.meta.env.BASE_URL}api/cafes`

export async function cafesNear({ lat, lng, q }) {
  const url = q ? `${API}?q=${encodeURIComponent(q)}` : `${API}?lat=${lat.toFixed(4)}&lng=${lng.toFixed(4)}`
  const r = await fetch(url)
  const body = await r.json().catch(() => ({}))
  if (!r.ok) throw new Error(body.error || "Couldn't load cafes right now.")
  return body
}

/** The browser's location, once the player says yes. */
export function locate() {
  return new Promise((resolve, reject) => {
    if (!navigator.geolocation) return reject(new Error('This browser can’t share a location. Type a place instead.'))
    navigator.geolocation.getCurrentPosition(
      (p) => resolve({ lat: p.coords.latitude, lng: p.coords.longitude }),
      (e) =>
        reject(
          new Error(
            e.code === 1
              ? 'Location is off for this site. Type a neighborhood instead, or allow location and try again.'
              : 'Couldn’t get your location. Type a neighborhood instead.',
          ),
        ),
      { enableHighAccuracy: false, timeout: 10000, maximumAge: 300000 },
    )
  })
}

/** A random cafe, avoiding the ones already shown when possible. */
export function pick(cafes, shown = new Set()) {
  const fresh = cafes.filter((c) => !shown.has(c.id))
  const pool = fresh.length ? fresh : cafes
  return pool[Math.floor(Math.random() * pool.length)]
}

// Where to meet: the same choices as iOS.
export const SPOTS = ['Inside', 'Out front', 'At the counter', 'Grab a table outside']

/** Today, tomorrow, then the next five days, as { label, date (midnight) }. */
export function dayChoices(now = new Date()) {
  return Array.from({ length: 7 }, (_, i) => {
    const d = new Date(now.getFullYear(), now.getMonth(), now.getDate() + i)
    const label = i === 0 ? 'Today' : i === 1 ? 'Tomorrow' : d.toLocaleDateString('en-US', { weekday: 'short', month: 'short', day: 'numeric' })
    return { label, date: d }
  })
}

/** The next half hour, at least 30 minutes out, as "HH:MM". */
export function defaultTime(now = new Date()) {
  const m = now.getHours() * 60 + now.getMinutes() + 30
  const r = Math.ceil(m / 30) * 30
  const h = Math.floor(r / 60) % 24
  return `${String(h).padStart(2, '0')}:${String(r % 60).padStart(2, '0')}`
}

export function at(date, hhmm) {
  const [h, m] = hhmm.split(':').map(Number)
  return new Date(date.getFullYear(), date.getMonth(), date.getDate(), h, m)
}

/** "Sat, Dec 27 · 3:30 PM", or "Today · 3:30 PM". */
export function whenText(t, now = new Date()) {
  const d = new Date(t)
  const time = d.toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit' })
  const day0 = new Date(now.getFullYear(), now.getMonth(), now.getDate())
  const diff = Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()) - day0) / 86400000)
  const day = diff === 0 ? 'Today' : diff === 1 ? 'Tomorrow' : d.toLocaleDateString('en-US', { weekday: 'short', month: 'short', day: 'numeric' })
  return `${day} · ${time}`
}

export const distText = (m) => (m < 1000 ? `${Math.round(m / 10) * 10} m away` : `${(m / 1000).toFixed(1)} km away`)

export function mapsUrl(c) {
  const apple = /iPhone|iPad|Macintosh/.test(navigator.userAgent)
  return apple
    ? `https://maps.apple.com/?ll=${c.lat},${c.lng}&q=${encodeURIComponent(c.name)}`
    : `https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(`${c.name} ${c.lat},${c.lng}`)}`
}

// Invite links: #meet=<base64url JSON>, the same fields as the iOS bubble
// (mc name, ma address, mla/mlo position, mt time in epoch seconds, mw spot).
export function encodeInvite({ cafe, time, spot, name }) {
  return toB64Url(JSON.stringify({ mc: cafe.name, ma: cafe.address || '', mla: cafe.lat, mlo: cafe.lng, mt: Math.round(time / 1000), mw: spot, n: name || '' }))
}

export function decodeInvite(s) {
  try {
    const p = JSON.parse(fromB64Url(s))
    if (!p.mc || !Number.isFinite(p.mla) || !Number.isFinite(p.mlo) || !Number.isFinite(p.mt)) return null
    return {
      cafe: { name: String(p.mc).slice(0, 80), address: String(p.ma || '').slice(0, 120), lat: p.mla, lng: p.mlo },
      time: p.mt * 1000,
      spot: String(p.mw || 'Inside').slice(0, 60),
      name: String(p.n || '').slice(0, 24),
    }
  } catch {
    return null
  }
}

export function readInviteFromUrl() {
  const m = location.hash.match(/[#&]meet=([^&]+)/)
  return m ? decodeInvite(m[1]) : null
}

export const inviteUrl = (data) => `${location.origin}${location.pathname}#meet=${encodeInvite(data)}`

export function inviteText({ cafe, time, spot, name }) {
  return `${name || 'I'} picked a random cafe ☕ ${cafe.name}, ${whenText(time)}. Meet: ${spot.toLowerCase()}. You in?`
}
