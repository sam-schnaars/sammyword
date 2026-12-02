// Friend streaks: days in a row that two (or more) people in the same chat
// each finished a daily game. Same setup as captions.js / leaderboard.js.
//
// A chat is identified by a random `pair` token that the iOS app creates and
// passes along in its bubbles (`ps=`), so both phones end up using the same
// one. No accounts: each device sends its random `clientId`.
//
//   GET  /api/streaks?pair=P&clientId=X&day=N   → { configured, streak, best, today, you }
//   POST { pair, clientId, day }                 mark that this device played day N in this chat
//
// `day` is the Sammy Word day number (day 1 = 2026-11-18, the player's local
// calendar); writes are accepted for today ±1. A day counts once 2 different
// devices have played it. `streak` is the current run (alive while the last
// counted day is today or yesterday), `today` how many have played today and
// `you` whether this device has.
import { Redis } from '@upstash/redis'
import { serverDay, tidy } from './captions.js'

const TOKEN_RE = /^[A-Za-z0-9]{12,40}$/
const ID_RE = /^[A-Za-z0-9-]{8,64}$/
const YEAR = 60 * 60 * 24 * 400

function findRedisCreds() {
  const e = process.env
  let url = e.KV_REST_API_URL || e.UPSTASH_REDIS_REST_URL
  let token = e.KV_REST_API_TOKEN || e.UPSTASH_REDIS_REST_TOKEN
  if (!url || !token) {
    for (const [k, v] of Object.entries(e)) {
      if (!v) continue
      if (!url && /(REST_API_URL|REDIS_REST_URL)$/.test(k)) url = v
      if (!token && /(REST_API_TOKEN|REDIS_REST_TOKEN)$/.test(k)) token = v
    }
  }
  return { url, token }
}

function clientIp(req) {
  const fwd = String(req.headers?.['x-forwarded-for'] || '')
  return fwd.split(',')[0].trim() || req.socket?.remoteAddress || 'unknown'
}

function safeJSON(s) {
  try {
    return JSON.parse(s)
  } catch {
    return null
  }
}

export function createHandler(redis, { now = () => Date.now() } = {}) {
  return async function handler(req, res) {
    const body = typeof req.body === 'string' ? safeJSON(req.body) || {} : req.body || {}
    const isPost = req.method === 'POST'
    if (!isPost && req.method !== 'GET') return res.status(405).json({ error: 'method not allowed' })
    const src = isPost ? body : req.query || {}

    const pair = tidy(src.pair, 40)
    const clientId = tidy(src.clientId, 64)
    const day = Number(src.day)
    if (!TOKEN_RE.test(pair)) return res.status(400).json({ error: 'bad pair' })
    if (!ID_RE.test(clientId)) return res.status(400).json({ error: 'bad clientId' })
    if (!Number.isInteger(day) || Math.abs(day - serverDay(now())) > 1) return res.status(400).json({ error: 'bad day' })
    if (!redis) return res.status(200).json({ configured: false, streak: 0 })

    const meta = `ps:${pair}:m` // { last, run, best }
    const played = (d) => `ps:${pair}:d:${d}` // set of clientIds that played day d

    try {
      if (isPost) {
        const n = await redis.incr(`rl:ps:${clientIp(req)}:${Math.floor(now() / 60000)}`)
        if (n === 1) await redis.expire(`rl:ps:${clientIp(req)}:${Math.floor(now() / 60000)}`, 120)
        if (n > 30) return res.status(429).json({ error: 'slow down' })

        await redis.sadd(played(day), clientId)
        await redis.expire(played(day), 60 * 60 * 24 * 4)
        const count = await redis.scard(played(day))
        if (count >= 2) {
          const m = (await redis.hgetall(meta)) || {}
          const last = Number(m.last || 0)
          if (last !== day && day > last) {
            const run = last === day - 1 ? Number(m.run || 0) + 1 : 1
            const best = Math.max(run, Number(m.best || 0))
            await redis.hset(meta, { last: day, run, best })
          }
        }
        await redis.expire(meta, YEAR)
      }

      const [m, today, you] = await Promise.all([
        redis.hgetall(meta),
        redis.scard(played(day)),
        redis.sismember(played(day), clientId),
      ])
      const last = Number(m?.last || 0)
      const streak = last >= day - 1 ? Number(m?.run || 0) : 0
      return res.status(200).json({
        configured: true,
        streak,
        best: Number(m?.best || 0),
        today: Number(today) || 0,
        you: Boolean(you),
      })
    } catch (err) {
      return res.status(500).json({ error: 'streaks error', detail: String(err?.message || err) })
    }
  }
}

const { url, token } = findRedisCreds()
export default createHandler(url && token ? new Redis({ url, token }) : null)
