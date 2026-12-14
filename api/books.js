// Book Club: great free books, one short part a day, read together. One
// Vercel function for the shelf, the text and the club:
//
//   GET  /api/books                         → { books: [...] }  the shelf
//   GET  /api/books?book=ID&part=N          → { book, part, parts, chapter, words, minutes, blocks }
//        Part N (1-based) of a Project Gutenberg book, split by api/_books.js.
//        Public domain, so it's cached hard at the CDN.
//   GET  /api/books?club=R&clientId=X&day=N[&name=]
//        → { configured, book, since, streak, best, readToday, you, members }
//   POST { club, clientId, day, name?, action, ... }   → same as the club GET
//        book  { book }   start (or switch) the club's book
//        read  { part }   finished part N of the club's book today
//        merge { from }   fold another club in (two phones whose chat tokens converged)
//
// A club is a "room" token, like Screenplay: the iMessage app uses the chat's
// friend-streak token, the web makes one and shares it as #club=<room>.
// Commitment = one part a day. Your streak: days in a row you finished a
// part; the club's streak: days in a row anyone did. Writes take today ±1
// (Sammy Word day number, day 1 = 2026-11-18). Club data expires 400 days
// after the last write. Without Redis the club answers { configured: false }
// and the apps keep progress on the device; the shelf and text still work.
import { Redis } from '@upstash/redis'
import { createHash } from 'node:crypto'
import { isBlocked, serverDay, tidy } from './captions.js'
import { BOOKS, PART_WORDS, bookById, splitParts } from './_books.js'

export const CLUB_LIMITS = { name: 20, writesPerMinuteIp: 60, members: 50, ttlSeconds: 60 * 60 * 24 * 400 }
const ROOM_RE = /^[A-Za-z0-9]{12,40}$/
const ID_RE = /^[A-Za-z0-9-]{8,64}$/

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

const clientIp = (req) =>
  String(req.headers?.['x-forwarded-for'] || '').split(',')[0].trim() || req.socket?.remoteAddress || 'unknown'

function safeJSON(s) {
  if (s && typeof s === 'object') return s
  try {
    return JSON.parse(s)
  } catch {
    return null
  }
}

export const readerOf = (clientId) => createHash('sha256').update(`bk|${clientId}`).digest('hex').slice(0, 10)

// The shelf as the apps see it.
export const shelf = () =>
  BOOKS.map(({ id, title, author, year, blurb, color }) => ({ id, title, author, year, blurb, color }))

// --- Text -------------------------------------------------------------------

// The plain-text edition from gutenberg.org (two URL forms, in case one moves).
async function fetchGutenberg(id, fetchImpl) {
  const urls = [
    `https://www.gutenberg.org/cache/epub/${id}/pg${id}.txt`,
    `https://www.gutenberg.org/ebooks/${id}.txt.utf-8`,
  ]
  let lastErr
  for (const url of urls) {
    try {
      const res = await fetchImpl(url, { headers: { 'user-agent': 'SammyWord Book Club (sammyword.vercel.app)' } })
      if (res.ok) {
        const text = await res.text()
        if (text.length > 5000) return text
      }
      lastErr = new Error(`${url} → ${res.status}`)
    } catch (e) {
      lastErr = e
    }
  }
  throw lastErr || new Error('book unavailable')
}

// Split books stay in memory while the function is warm.
const partsCache = new Map()
async function partsFor(book, fetchImpl) {
  if (!partsCache.has(book.id)) {
    const promise = fetchGutenberg(book.id, fetchImpl).then((raw) => splitParts(raw, book))
    partsCache.set(book.id, promise)
    promise.catch(() => partsCache.delete(book.id))
    while (partsCache.size > 6) partsCache.delete(partsCache.keys().next().value)
  }
  return partsCache.get(book.id)
}

export function createHandler(redis, { now = () => Date.now(), fetchImpl = globalThis.fetch } = {}) {
  const keys = (room) => ({
    club: `bc:${room}`, // hash { book, since }
    members: `bc:${room}:m`, // hash reader → JSON { name, parts: { [bookId]: n }, last, run, best }
    streak: `bc:${room}:s`, // hash { last, run, best }  days in a row anyone read
  })

  async function clubState(room, day, reader) {
    const k = keys(room)
    const [club, members, s] = await Promise.all([redis.hgetall(k.club), redis.hgetall(k.members), redis.hgetall(k.streak)])
    const book = club?.book ? Number(club.book) : null
    const list = Object.entries(members || {}).map(([r, v]) => {
      const m = safeJSON(v) || {}
      const last = Number(m.last || 0)
      return {
        reader: r,
        name: m.name || '',
        part: book ? Number(m.parts?.[book] || 0) : 0,
        streak: last >= day - 1 ? Number(m.run || 0) : 0,
        best: Number(m.best || 0),
        today: last === day,
      }
    })
    const you = list.find((m) => m.reader === reader) || { reader, name: '', part: 0, streak: 0, best: 0, today: false }
    const last = Number(s?.last || 0)
    return {
      configured: true,
      book,
      since: club?.since ? Number(club.since) : null,
      streak: last >= day - 1 ? Number(s?.run || 0) : 0,
      best: Number(s?.best || 0),
      readToday: list.filter((m) => m.today).length,
      you,
      members: list
        .filter((m) => m.part > 0 || m.today || m.reader === reader)
        .sort((a, b) => b.part - a.part || b.streak - a.streak),
    }
  }

  const bump = (prev, day) => {
    const last = Number(prev.last || 0)
    if (day <= last) return prev
    const run = last === day - 1 ? Number(prev.run || 0) + 1 : 1
    return { ...prev, last: day, run, best: Math.max(run, Number(prev.best || 0)) }
  }

  async function touch(room) {
    const k = keys(room)
    await Promise.all([k.club, k.members, k.streak].map((key) => redis.expire(key, CLUB_LIMITS.ttlSeconds)))
  }

  return async function handler(req, res) {
    const isPost = req.method === 'POST'
    if (!isPost && req.method !== 'GET') return res.status(405).json({ error: 'method not allowed' })
    const body = typeof req.body === 'string' ? safeJSON(req.body) || {} : req.body || {}
    const src = isPost ? body : req.query || {}

    // The shelf.
    if (!isPost && src.club == null && src.book == null) {
      res.setHeader?.('Cache-Control', 'public, s-maxage=3600, stale-while-revalidate=86400')
      return res.status(200).json({ books: shelf(), partWords: PART_WORDS })
    }

    // A part of a book.
    if (!isPost && src.book != null) {
      const book = bookById(src.book)
      const n = Number(src.part || 1)
      if (!book) return res.status(404).json({ error: 'no such book' })
      if (!Number.isInteger(n) || n < 1) return res.status(400).json({ error: 'bad part' })
      let parts
      try {
        parts = await partsFor(book, fetchImpl)
      } catch (err) {
        return res.status(502).json({ error: 'book unavailable', message: "Couldn't fetch this book right now. Try again soon." })
      }
      if (n > parts.length) return res.status(404).json({ error: 'no such part', parts: parts.length })
      const p = parts[n - 1]
      res.setHeader?.('Cache-Control', 'public, s-maxage=2592000, stale-while-revalidate=86400')
      return res.status(200).json({
        book: { id: book.id, title: book.title, author: book.author },
        part: n,
        parts: parts.length,
        chapter: p.chapter,
        words: p.words,
        minutes: Math.max(1, Math.round(p.words / 220)),
        blocks: p.blocks,
      })
    }

    // The club.
    const room = tidy(src.club, 40)
    const clientId = tidy(src.clientId, 64)
    const day = Number(src.day)
    if (!ROOM_RE.test(room)) return res.status(400).json({ error: 'bad club' })
    if (!ID_RE.test(clientId)) return res.status(400).json({ error: 'bad clientId' })
    if (!Number.isInteger(day) || Math.abs(day - serverDay(now())) > 1) return res.status(400).json({ error: 'bad day' })
    if (!redis) return res.status(200).json({ configured: false })

    const reader = readerOf(clientId)
    const name = tidy(src.name, CLUB_LIMITS.name)
    if (name && isBlocked(name)) return res.status(400).json({ error: 'blocked', message: 'Pick a different name.' })
    const k = keys(room)

    try {
      if (isPost) {
        const ipKey = `rl:bk:${clientIp(req)}:${Math.floor(now() / 60000)}`
        const n = await redis.incr(ipKey)
        if (n === 1) await redis.expire(ipKey, 120)
        if (n > CLUB_LIMITS.writesPerMinuteIp) return res.status(429).json({ error: 'slow down' })

        const me = safeJSON(await redis.hget(k.members, reader)) || { parts: {} }
        if (name) me.name = name
        me.parts = me.parts || {}
        const action = String(body.action || '')

        if (action === 'book') {
          const book = bookById(body.book)
          if (!book) return res.status(400).json({ error: 'no such book' })
          await redis.hset(k.club, { book: book.id, since: day })
        } else if (action === 'read') {
          const club = await redis.hgetall(k.club)
          const book = club?.book ? Number(club.book) : null
          const part = Number(body.part)
          if (!book) return res.status(400).json({ error: 'pick a book first' })
          if (!Number.isInteger(part) || part < 1 || part > 5000) return res.status(400).json({ error: 'bad part' })
          me.parts[book] = Math.max(Number(me.parts[book] || 0), part)
          Object.assign(me, bump(me, day))
          await redis.hset(k.streak, bump((await redis.hgetall(k.streak)) || {}, day))
        } else if (action === 'merge') {
          const from = tidy(body.from, 40)
          if (!ROOM_RE.test(from) || from === room) return res.status(400).json({ error: 'bad from' })
          const f = keys(from)
          const [fc, fm, fs] = await Promise.all([redis.hgetall(f.club), redis.hgetall(f.members), redis.hgetall(f.streak)])
          const [c, m, s] = await Promise.all([redis.hgetall(k.club), redis.hgetall(k.members), redis.hgetall(k.streak)])
          if (!c?.book && fc?.book) await redis.hset(k.club, { book: fc.book, since: fc.since || day })
          for (const [r, v] of Object.entries(fm || {})) {
            const theirs = safeJSON(v) || {}
            const ours = safeJSON(m?.[r])
            if (!ours) {
              await redis.hset(k.members, { [r]: JSON.stringify(theirs) })
              continue
            }
            for (const [b, p] of Object.entries(theirs.parts || {})) ours.parts[b] = Math.max(Number(ours.parts?.[b] || 0), Number(p))
            if (Number(theirs.last || 0) > Number(ours.last || 0)) Object.assign(ours, { last: theirs.last, run: theirs.run })
            ours.best = Math.max(Number(ours.best || 0), Number(theirs.best || 0))
            await redis.hset(k.members, { [r]: JSON.stringify(ours) })
          }
          if (Number(fs?.last || 0) > Number(s?.last || 0)) await redis.hset(k.streak, { last: fs.last, run: fs.run || 0 })
          if (Number(fs?.best || 0) > Number(s?.best || 0)) await redis.hset(k.streak, { best: fs.best })
          await touch(room)
          return res.status(200).json(await clubState(room, day, reader))
        } else {
          return res.status(400).json({ error: 'bad action' })
        }

        const count = Object.keys((await redis.hgetall(k.members)) || {}).length
        const isNew = (await redis.hget(k.members, reader)) == null
        if (isNew && count >= CLUB_LIMITS.members) return res.status(400).json({ error: 'club is full' })
        await redis.hset(k.members, { [reader]: JSON.stringify(me) })
        await touch(room)
      } else if (name) {
        // Keep the name others see up to date when just looking.
        const me = safeJSON(await redis.hget(k.members, reader))
        if (me && me.name !== name) await redis.hset(k.members, { [reader]: JSON.stringify({ ...me, name }) })
      }
      return res.status(200).json(await clubState(room, day, reader))
    } catch (err) {
      return res.status(500).json({ error: 'books error', detail: String(err?.message || err) })
    }
  }
}

const { url, token } = findRedisCreds()
export default createHandler(url && token ? new Redis({ url, token }) : null)
