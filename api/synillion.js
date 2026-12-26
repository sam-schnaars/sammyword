// Synillion lives on samarei.com (api/synillion.ts in sam-schnaars/samarei).
// On samarei.com/mobile the web app calls it directly (same origin). Anywhere
// else (sammyword.vercel.app, local dev) it comes through here, since samarei
// sends no CORS headers.
//
//   GET  ?reveal=N            -> passed through
//   POST { round, slot, guess } -> passed through
//
// Listed answers are checked in the browser from hashes, so POST (the judge,
// for guesses that aren't on the list) is rare. Judging through this proxy
// shares samarei's per-visitor limit (60 a day) among everyone using it, so
// a 429 tells the player to finish on samarei.com.
export const UPSTREAM = 'https://www.samarei.com/api/synillion'

export function createHandler(opts = {}) {
  const fetchImpl = opts.fetchImpl || fetch
  const upstream = opts.upstream || UPSTREAM
  return async function handler(req, res) {
    try {
      let url = upstream
      const init = { method: req.method === 'POST' ? 'POST' : 'GET', headers: {} }
      if (init.method === 'GET') {
        const reveal = req.query?.reveal ?? new URL(req.url, 'http://x').searchParams.get('reveal')
        if (reveal != null) {
          if (!/^\d{1,2}$/.test(String(reveal))) return res.status(400).json({ error: 'bad reveal' })
          url += `?reveal=${reveal}`
        }
      } else {
        const b = typeof req.body === 'string' ? JSON.parse(req.body || '{}') : req.body || {}
        const body = { round: Number(b.round), slot: Number(b.slot), guess: String(b.guess ?? '').slice(0, 40) }
        if (!Number.isInteger(body.round) || !Number.isInteger(body.slot) || !body.guess) return res.status(400).json({ error: 'bad guess' })
        init.headers['content-type'] = 'application/json'
        init.body = JSON.stringify(body)
      }
      const up = await fetchImpl(url, init)
      const text = await up.text()
      res.setHeader('cache-control', 'no-store')
      res.setHeader('content-type', 'application/json')
      return res.status(up.status).send(text)
    } catch (err) {
      return res.status(502).json({ error: "couldn't reach Synillion", detail: String(err?.message || err) })
    }
  }
}

export default createHandler()
