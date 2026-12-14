// Screenplay: a shared, Google-Docs-style screenplay that a chat (or anyone
// with the link) writes together, a few lines a day, with a streak for every
// day somebody added to it. Same setup as captions.js / streaks.js: a Vercel
// function on the project's Upstash Redis; with no Redis it answers
// { configured: false } and the apps fall back to a local-only script.
//
// A script lives in a "room": a random token. The iOS app uses the chat's
// friend-streak token (`ps`), so everyone in a conversation lands in the same
// script; the web app makes one and shares it as a link (#s=<room>). No
// accounts: each device sends its random `clientId`, which is never returned
// (lines and presence carry a short hash of it instead, `author`).
//
//   GET  /api/scripts?room=R&clientId=X&day=N[&name=&focus=<line id>&since=<v>]
//        → { configured, v, title, lines?, same?, prompt, streak, best,
//            writersToday, youToday, here: [{ author, name, focus }] }
//        `lines` is left out (and `same: true` set) when `since` is already v.
//        Passing name/focus marks this device as here (presence, ~20 s).
//   POST { action, room, clientId, day, name?, ... }   → same answer
//        insert { id, after, kind, text }   new line after `after` (null = top)
//        edit   { id, kind?, text? }        anyone in the room can edit any line
//        delete { id }
//        title  { title }
//        merge  { from }                    append another room's lines (two phones
//                                           that started separate scripts converge)
//
// Line kinds: s scene heading, a action, c character, p parenthetical,
// d dialogue, t transition. Each line: { id, kind, text, name, author, day }.
//
// The streak: days in a row someone wrote (a non-empty insert or edit), alive
// while the last such day is today or yesterday. `day` is the Sammy Word day
// number (day 1 = 2026-11-18); writes are accepted for today ±1.
//
// Protection: 300-character lines, 60-character titles, 20-character names,
// 800 lines a script, the caption word filter (`isBlocked`), a per-IP write
// limit, and data expires 400 days after the last write.
import { Redis } from '@upstash/redis'
import { createHash, randomUUID } from 'node:crypto'
import { isBlocked, serverDay, tidy } from './captions.js'
import { promptFor } from './_scriptPrompts.js'

export const SCRIPT_LIMITS = {
  text: 300,
  title: 60,
  name: 20,
  lines: 800,
  writesPerMinuteIp: 120,
  hereSeconds: 20,
  ttlSeconds: 60 * 60 * 24 * 400,
}
export const KINDS = ['s', 'a', 'c', 'p', 'd', 't']

const ROOM_RE = /^[A-Za-z0-9]{12,40}$/
const ID_RE = /^[A-Za-z0-9-]{8,64}$/
const LINE_RE = /^[A-Za-z0-9-]{4,40}$/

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
  if (s && typeof s === 'object') return s // Upstash auto-parses JSON values
  try {
    return JSON.parse(s)
  } catch {
    return null
  }
}

export const authorOf = (clientId) => createHash('sha256').update(`sp|${clientId}`).digest('hex').slice(0, 10)
const sleep = (ms) => new Promise((r) => setTimeout(r, ms))

export function createHandler(redis, { now = () => Date.now() } = {}) {
  const keys = (room) => ({
    doc: `sp:${room}:doc`, // JSON { v, title, lines }
    meta: `sp:${room}:m`, // hash { last, run, best }
    who: `sp:${room}:who`, // hash author → JSON { name, focus, at }
    lock: `sp:${room}:lock`,
    wrote: (d) => `sp:${room}:d:${d}`, // set of authors who wrote on day d
  })

  async function loadDoc(room) {
    const d = safeJSON(await redis.get(keys(room).doc))
    return d && Array.isArray(d.lines) ? d : { v: 0, title: '', lines: [] }
  }

  // One writer at a time per room, so two phones typing at once don't drop
  // each other's lines.
  async function withLock(room, fn) {
    const k = keys(room).lock
    const token = randomUUID()
    for (let i = 0; i < 40; i++) {
      if (await redis.set(k, token, { nx: true, px: 3000 })) {
        try {
          return await fn()
        } finally {
          if ((await redis.get(k)) === token) await redis.del(k)
        }
      }
      await sleep(50)
    }
    throw new Error('busy')
  }

  async function saveDoc(room, doc) {
    doc.v = (doc.v || 0) + 1
    await redis.set(keys(room).doc, JSON.stringify(doc), { ex: SCRIPT_LIMITS.ttlSeconds })
  }

  // Count today toward the room's streak.
  async function wrote(room, day, author) {
    const k = keys(room)
    await redis.sadd(k.wrote(day), author)
    await redis.expire(k.wrote(day), 60 * 60 * 24 * 4)
    const m = (await redis.hgetall(k.meta)) || {}
    const last = Number(m.last || 0)
    if (day > last) {
      const run = last === day - 1 ? Number(m.run || 0) + 1 : 1
      await redis.hset(k.meta, { last: day, run, best: Math.max(run, Number(m.best || 0)) })
    }
    await redis.expire(k.meta, SCRIPT_LIMITS.ttlSeconds)
  }

  async function answer(room, day, author, since) {
    const k = keys(room)
    const [doc, m, who, writers, you] = await Promise.all([
      loadDoc(room),
      redis.hgetall(k.meta),
      redis.hgetall(k.who),
      redis.scard(k.wrote(day)),
      redis.sismember(k.wrote(day), author),
    ])
    const cutoff = now() - SCRIPT_LIMITS.hereSeconds * 1000
    const here = Object.entries(who || {})
      .map(([a, v]) => ({ author: a, ...(safeJSON(v) || {}) }))
      .filter((p) => p.author !== author && Number(p.at) > cutoff)
      .map((p) => ({ author: p.author, name: p.name || '', focus: p.focus || null }))
    const last = Number(m?.last || 0)
    const out = {
      configured: true,
      v: doc.v || 0,
      title: doc.title || '',
      prompt: promptFor(day),
      streak: last >= day - 1 ? Number(m?.run || 0) : 0,
      best: Number(m?.best || 0),
      writersToday: Number(writers) || 0,
      youToday: Boolean(you),
      here,
    }
    if (since != null && since !== '' && Number(since) === out.v) out.same = true
    else out.lines = doc.lines
    return out
  }

  return async function handler(req, res) {
    const body = typeof req.body === 'string' ? safeJSON(req.body) || {} : req.body || {}
    const isPost = req.method === 'POST'
    if (!isPost && req.method !== 'GET') return res.status(405).json({ error: 'method not allowed' })
    const src = isPost ? body : req.query || {}

    const room = tidy(src.room, 40)
    const clientId = tidy(src.clientId, 64)
    const day = Number(src.day)
    if (!ROOM_RE.test(room)) return res.status(400).json({ error: 'bad room' })
    if (!ID_RE.test(clientId)) return res.status(400).json({ error: 'bad clientId' })
    if (!Number.isInteger(day) || Math.abs(day - serverDay(now())) > 1) return res.status(400).json({ error: 'bad day' })
    if (!redis) return res.status(200).json({ configured: false, prompt: promptFor(day) })

    const author = authorOf(clientId)
    const name = tidy(src.name, SCRIPT_LIMITS.name)
    if (name && isBlocked(name)) return res.status(400).json({ error: 'blocked', message: 'Pick a different name.' })
    const k = keys(room)

    try {
      // Presence: anyone who reads or writes with a name/focus is "here".
      if (isPost || src.name != null || src.focus != null) {
        const focus = LINE_RE.test(String(src.focus || '')) ? String(src.focus) : null
        await redis.hset(k.who, { [author]: JSON.stringify({ name, focus, at: now() }) })
        await redis.expire(k.who, 60 * 60)
      }

      if (isPost) {
        const ipKey = `rl:sp:${clientIp(req)}:${Math.floor(now() / 60000)}`
        const n = await redis.incr(ipKey)
        if (n === 1) await redis.expire(ipKey, 120)
        if (n > SCRIPT_LIMITS.writesPerMinuteIp) return res.status(429).json({ error: 'slow down' })

        const action = String(body.action || '')
        const text = tidy(body.text, SCRIPT_LIMITS.text)
        if (text && isBlocked(text)) {
          return res.status(400).json({ error: 'blocked', message: "That line has a word we don't allow." })
        }
        const kind = KINDS.includes(body.kind) ? body.kind : null
        const id = String(body.id || '')

        let counts = false
        const problem = await withLock(room, async () => {
          const doc = await loadDoc(room)
          const at = (lineId) => doc.lines.findIndex((l) => l.id === lineId)
          if (action === 'insert') {
            if (!LINE_RE.test(id)) return 'bad id'
            if (at(id) >= 0) return null // a retry of an insert that already landed
            if (doc.lines.length >= SCRIPT_LIMITS.lines) return 'script is full'
            const after = body.after ? at(String(body.after)) : -1
            const line = { id, kind: kind || 'a', text, name, author, day }
            doc.lines.splice(after + 1, 0, line) // unknown `after` → top, like a deleted anchor
            counts = Boolean(text)
          } else if (action === 'edit') {
            const i = at(id)
            if (i < 0) return 'no such line'
            const line = doc.lines[i]
            if (kind) line.kind = kind
            if (body.text != null) {
              counts = Boolean(text) && text !== line.text
              line.text = text
              line.name = name || line.name
              line.author = author
            }
          } else if (action === 'delete') {
            const i = at(id)
            if (i >= 0) doc.lines.splice(i, 1)
          } else if (action === 'title') {
            const title = tidy(body.title, SCRIPT_LIMITS.title)
            if (title && isBlocked(title)) return 'blocked'
            doc.title = title
          } else if (action === 'merge') {
            const from = tidy(body.from, 40)
            if (!ROOM_RE.test(from) || from === room) return 'bad from'
            const other = await loadDoc(from)
            const have = new Set(doc.lines.map((l) => l.id))
            const extra = other.lines.filter((l) => !have.has(l.id))
            if (!extra.length && (doc.title || !other.title)) return null
            doc.lines.push(...extra.slice(0, Math.max(0, SCRIPT_LIMITS.lines - doc.lines.length)))
            if (!doc.title) doc.title = other.title || ''
            const om = (await redis.hgetall(keys(from).meta)) || {}
            const m = (await redis.hgetall(k.meta)) || {}
            if (Number(om.best || 0) > Number(m.best || 0)) await redis.hset(k.meta, { best: Number(om.best) })
            if (Number(om.last || 0) > Number(m.last || 0)) {
              await redis.hset(k.meta, { last: Number(om.last), run: Number(om.run || 0) })
            }
          } else {
            return 'bad action'
          }
          await saveDoc(room, doc)
          return null
        })
        if (problem === 'blocked') return res.status(400).json({ error: 'blocked', message: "That title has a word we don't allow." })
        if (problem) return res.status(400).json({ error: problem })
        if (counts) await wrote(room, day, author)
      }

      return res.status(200).json(await answer(room, day, author, isPost ? null : src.since))
    } catch (err) {
      if (String(err?.message) === 'busy') return res.status(503).json({ error: 'busy' })
      return res.status(500).json({ error: 'scripts error', detail: String(err?.message || err) })
    }
  }
}

const { url, token } = findRedisCreds()
export default createHandler(url && token ? new Redis({ url, token }) : null)
