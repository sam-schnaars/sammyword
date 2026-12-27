// Random Cafe: cafes near a spot, from OpenStreetMap (Overpass), for web and
// iOS alike.
//
//   GET ?lat=37.76&lng=-122.42   cafes within ~1.5 km (wider if few)
//   GET ?q=Mission District, SF  the same, around a typed place (Nominatim)
//
// -> { center: { lat, lng, label? }, cafes: [{ id, name, lat, lng, address, hours, dist }] }
//
// Coordinates are rounded to 3 decimals (~100 m) before anything leaves this
// server, nothing is stored, and responses are cached by the CDN for an hour.
// Public Overpass servers, tried in order; any one of them is often busy.
export const OVERPASS = [
  'https://overpass-api.de/api/interpreter',
  'https://overpass.private.coffee/api/interpreter',
  'https://maps.mail.ru/osm/tools/overpass/api/interpreter',
  'https://overpass.kumi.systems/api/interpreter',
]
export const NOMINATIM = 'https://nominatim.openstreetmap.org/search'
const UA = 'SammyWord/1.2 (https://sammyword.vercel.app; random cafe)'
const MAX = 60

const round3 = (n) => Math.round(n * 1000) / 1000

export function distance(a, b) {
  const R = 6371000
  const rad = (d) => (d * Math.PI) / 180
  const dLat = rad(b.lat - a.lat)
  const dLng = rad(b.lng - a.lng)
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(dLng / 2) ** 2
  return Math.round(2 * R * Math.asin(Math.sqrt(h)))
}

export function toCafes(elements, center) {
  const seen = new Set()
  const out = []
  for (const el of elements || []) {
    const t = el.tags || {}
    const name = (t.name || '').trim()
    const lat = el.lat ?? el.center?.lat
    const lng = el.lon ?? el.center?.lon
    if (!name || lat == null || lng == null) continue
    const key = `${name.toLowerCase()}|${round3(lat)}|${round3(lng)}`
    if (seen.has(key)) continue
    seen.add(key)
    const street = [t['addr:housenumber'], t['addr:street']].filter(Boolean).join(' ')
    out.push({
      id: `${el.type?.[0] ?? 'n'}${el.id}`,
      name: name.slice(0, 80),
      lat,
      lng,
      address: street.slice(0, 120),
      hours: (t.opening_hours || '').slice(0, 120),
      dist: distance(center, { lat, lng }),
    })
  }
  return out.sort((a, b) => a.dist - b.dist).slice(0, MAX)
}

export function createHandler(opts = {}) {
  const fetchImpl = opts.fetchImpl || fetch

  async function overpass(center, radius) {
    const q = `[out:json][timeout:10];(node["amenity"="cafe"](around:${radius},${center.lat},${center.lng});way["amenity"="cafe"](around:${radius},${center.lat},${center.lng}););out center tags ${MAX * 2};`
    let lastErr
    for (const url of opts.overpass || OVERPASS) {
      try {
        const r = await fetchImpl(url, {
          method: 'POST',
          headers: { 'content-type': 'application/x-www-form-urlencoded', 'user-agent': UA },
          body: `data=${encodeURIComponent(q)}`,
          signal: AbortSignal.timeout?.(7000),
        })
        if (!r.ok) throw new Error(`overpass ${r.status}`)
        return (await r.json()).elements
      } catch (err) {
        lastErr = err
      }
    }
    throw lastErr
  }

  return async function handler(req, res) {
    const query = req.query || Object.fromEntries(new URL(req.url, 'http://x').searchParams)
    try {
      let center
      if (query.q) {
        const place = String(query.q).slice(0, 100)
        const r = await fetchImpl(`${NOMINATIM}?format=json&limit=1&q=${encodeURIComponent(place)}`, {
          headers: { 'user-agent': UA, 'accept-language': 'en' },
        })
        const hit = (await r.json())?.[0]
        if (!hit) return res.status(404).json({ error: `Couldn't find “${place}”. Try a neighborhood and city.` })
        center = { lat: round3(Number(hit.lat)), lng: round3(Number(hit.lon)), label: String(hit.display_name || place).split(',').slice(0, 2).join(',') }
      } else {
        const lat = Number(query.lat)
        const lng = Number(query.lng)
        if (!Number.isFinite(lat) || !Number.isFinite(lng) || Math.abs(lat) > 90 || Math.abs(lng) > 180) {
          return res.status(400).json({ error: 'bad location' })
        }
        center = { lat: round3(lat), lng: round3(lng) }
      }
      let cafes = toCafes(await overpass(center, 1500), center)
      if (cafes.length < 5) cafes = toCafes(await overpass(center, 5000), center)
      res.setHeader('cache-control', 'public, s-maxage=3600, stale-while-revalidate=86400')
      return res.status(200).json({ center, cafes })
    } catch (err) {
      return res.status(502).json({ error: "Couldn't load cafes right now. Try again in a minute.", detail: String(err?.message || err) })
    }
  }
}

export default createHandler()
