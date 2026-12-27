// Pixel bursts: a handful of small 8x8 pixel icons pop out of whatever you
// just did (a word in Word Hunt, a right answer, the invite you sent), picked
// at random from that game's set in `bursts.json` (shared byte-for-byte with
// iOS, see Bursts.swift). Restrained: 5 or so icons, under a second, then gone.
// Buttons opt in with data-burst="<game key>"; code calls burst() directly.
import DATA from './bursts.json' with { type: 'json' }

const urls = new Map()
function iconUrl(icon) {
  if (urls.has(icon.name)) return urls.get(icon.name)
  // Vector squares stay crisp at any size and through the scale animation.
  let rects = ''
  icon.rows.forEach((row, y) =>
    [...row].forEach((ch, x) => {
      if (ch !== '.') rects += `<rect x="${x}" y="${y}" width="1.02" height="1.02" fill="${DATA.palette[ch]}"/>`
    }),
  )
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 8 8" shape-rendering="crispEdges">${rects}</svg>`
  const url = `data:image/svg+xml,${encodeURIComponent(svg)}`
  urls.set(icon.name, url)
  return url
}

// The game's own icons, then a few that fit anywhere.
export function pool(game) {
  const own = DATA.icons.filter((i) => i.games.includes(game))
  const any = DATA.icons.filter((i) => i.games.includes('*') && !i.games.includes(game))
  return own.length ? [...own, ...own, ...any] : any // own icons twice as likely
}

export function pick(game, n, rand = Math.random) {
  const p = pool(game)
  const out = []
  for (let tries = 0; out.length < n && tries < 50; tries++) {
    const icon = p[Math.floor(rand() * p.length)]
    if (!out.includes(icon)) out.push(icon)
  }
  return out
}

let layer
function getLayer() {
  if (layer?.isConnected) return layer
  layer = document.createElement('div')
  layer.className = 'burst-layer'
  layer.setAttribute('aria-hidden', 'true')
  document.body.appendChild(layer)
  return layer
}

// `from` is an element, a pointer event or { x, y } in viewport pixels.
export function burst(from, game, { count = 5, size = 24, spread = 1 } = {}) {
  if (typeof document === 'undefined' || !from) return
  let x, y
  if (from instanceof Element) {
    const r = from.getBoundingClientRect()
    x = r.left + r.width / 2
    y = r.top + r.height / 2
  } else if (from.clientX != null) {
    x = from.clientX
    y = from.clientY
  } else ({ x, y } = from)
  try { navigator.vibrate?.(8) } catch {}
  const reduce = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches
  const host = getLayer()
  const icons = pick(game, reduce ? 1 : count)
  icons.forEach((icon, i) => {
    const img = document.createElement('img')
    img.src = iconUrl(icon)
    img.className = 'burst-px'
    img.style.width = img.style.height = `${size}px`
    img.style.left = `${x - size / 2}px`
    img.style.top = `${y - size / 2}px`
    host.appendChild(img)
    if (reduce) {
      img.animate([{ opacity: 0, transform: 'scale(.6)' }, { opacity: 1, transform: 'scale(1)', offset: 0.3 }, { opacity: 0 }], { duration: 650 }).onfinish = () => img.remove()
      return
    }
    // Fan out upward, a little gravity on the way down.
    const a = (-90 + (i - (icons.length - 1) / 2) * (110 / Math.max(icons.length - 1, 1)) + (Math.random() - 0.5) * 18) * (Math.PI / 180)
    const d = (46 + Math.random() * 34) * spread
    const dx = Math.cos(a) * d
    const dy = Math.sin(a) * d
    const rot = (Math.random() - 0.5) * 50
    const dur = 720 + Math.random() * 260
    img.animate(
      [
        { transform: 'translate(0,0) scale(.3)', opacity: 0 },
        { transform: `translate(${dx * 0.6}px,${dy * 0.6}px) scale(1.1) rotate(${rot * 0.4}deg)`, opacity: 1, offset: 0.25 },
        { transform: `translate(${dx * 0.92}px,${dy * 0.92 + 10}px) scale(1) rotate(${rot * 0.8}deg)`, opacity: 1, offset: 0.65 },
        { transform: `translate(${dx}px,${dy + 26}px) scale(.9) rotate(${rot}deg)`, opacity: 0 },
      ],
      { duration: dur, easing: 'cubic-bezier(.2,.7,.35,1)', delay: i * 22, fill: 'both' },
    ).onfinish = () => img.remove()
  })
}

// Any button with data-burst="<game>" bursts when clicked.
export function installBursts() {
  document.addEventListener(
    'click',
    (e) => {
      const el = e.target.closest?.('[data-burst]')
      if (el && !el.disabled) burst(el, el.dataset.burst, { count: 4 })
    },
    true,
  )
}
