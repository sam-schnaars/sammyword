// Checks for api/books.js + api/_books.js with an in-memory Redis and a fake
// Gutenberg. Run: node scripts/test-books.mjs
import assert from 'node:assert/strict'
import { createHandler, readerOf } from '../api/books.js'
import { BOOKS, splitParts, isHeading, paragraphs } from '../api/_books.js'

class FakeRedis {
  m = new Map()
  h(k) { if (!this.m.has(k)) this.m.set(k, new Map()); return this.m.get(k) }
  async incr(k) { const v = (this.m.get(k) || 0) + 1; this.m.set(k, v); return v }
  async expire() { return 1 }
  async hgetall(k) { const h = this.m.get(k); return h && h.size ? Object.fromEntries(h) : null }
  async hget(k, f) { return this.m.get(k)?.get(f) ?? null }
  async hset(k, o) { for (const [f, v] of Object.entries(o)) this.h(k).set(f, String(v)); return 1 }
}

// A small fake book in Gutenberg's plain-text shape: header, a table of
// contents, three chapters (wrapped prose, _italics_, an illustration, a
// verse), THE END, then back matter and the footer.
const prose = (n, seed) =>
  Array.from({ length: n }, (_, i) => `${seed} word${i}`).join(' ').replace(/(.{1,68})(\s|$)/g, '$1\r\n')
const chapter = (num, paras) =>
  [`CHAPTER ${num}`, ...Array.from({ length: paras }, (_, i) => prose(120, `c${num}p${i}`))].join('\r\n\r\n')
const RAW = [
  'The Project Gutenberg eBook of Test Book',
  '*** START OF THE PROJECT GUTENBERG EBOOK TEST BOOK ***',
  'TEST BOOK',
  'by Somebody',
  'CONTENTS',
  'CHAPTER I',
  'CHAPTER II',
  'CHAPTER III',
  chapter('I', 14).replace('cIp0 word0', 'It was a _very_ dark night'),
  '[Illustration: a lamp]',
  '    Twinkle twinkle\r\n    little star',
  chapter('II', 3),
  chapter('III', 16),
  'THE END',
  'APPENDIX: notes nobody needs. '.repeat(30),
  '*** END OF THE PROJECT GUTENBERG EBOOK TEST BOOK ***',
  'Full license text…',
].join('\r\n\r\n')

// Parser.
assert.ok(isHeading('CHAPTER IV'))
assert.ok(isHeading('II. The Red-headed League'))
assert.ok(isHeading('THE SON OF THE BRAHMAN'))
assert.ok(!isHeading('I am not a heading.'))
assert.ok(!isHeading('"STOP!"'))
const paras = paragraphs(RAW)
assert.ok(paras.includes('Twinkle twinkle\nlittle star'), 'verse keeps its lines')
assert.ok(!paras.some((p) => p.includes('Illustration')), 'illustrations dropped')
assert.ok(!paras.some((p) => p.includes('license')), 'footer dropped')

const parts = splitParts(RAW)
assert.equal(parts[0].blocks[0].h, 'CHAPTER I', 'starts at chapter one, not the contents')
assert.ok(parts[0].blocks[1].p.startsWith('It was a very dark night'), 'italics unwrapped, lines joined')
assert.ok(parts.every((p) => p.words <= 2400), 'no part too long')
assert.ok(parts.slice(0, -1).every((p) => p.words >= 600), 'no part too short')
assert.ok(parts.some((p) => p.blocks[0].h === 'CHAPTER III'), 'a new chapter starts a part')
const all = parts.flatMap((p) => p.blocks)
assert.equal(all.at(-1).h, 'THE END')
assert.ok(!all.some((b) => (b.p || '').includes('APPENDIX')), 'back matter cut')
assert.deepEqual(parts.map((p) => p.n), parts.map((_, i) => i + 1))

// Handler.
const DAY_MS = 86400000
let now = Date.UTC(2026, 11, 14, 18) // Sammy Word day 27
let day = 27
let fetches = 0
const fakeFetch = async (url) => {
  fetches++
  if (url.includes('/84/')) return { ok: true, status: 200, text: async () => RAW }
  return { ok: false, status: 404, text: async () => '' }
}
const redis = new FakeRedis()
const handler = createHandler(redis, { now: () => now, fetchImpl: fakeFetch })
async function call(method, data) {
  let status, json
  const headers = {}
  const res = { setHeader(k, v) { headers[k] = v }, status(s) { status = s; return this }, json(j) { json = j; return this } }
  await handler(method === 'GET' ? { method, query: data, headers: {} } : { method, body: data, headers: {} }, res)
  return { status, json, headers }
}
const CLUB = 'club00000000000000001'
const A = 'phone-aaaa-0001'
const B = 'phone-bbbb-0002'
const post = (who, data) => call('POST', { club: CLUB, clientId: who, day, ...data })
const look = (who, extra = {}) => call('GET', { club: CLUB, clientId: who, day, ...extra })

let r = await call('GET', {})
assert.equal(r.json.books.length, BOOKS.length)
assert.ok(r.json.books.every((b) => b.id && b.title && b.author && b.blurb && b.color))
assert.equal(new Set(BOOKS.map((b) => b.id)).size, BOOKS.length, 'no duplicate books')

r = await call('GET', { book: 84, part: 1 })
assert.equal(r.status, 200)
assert.equal(r.json.parts, parts.length)
assert.equal(r.json.blocks[0].h, 'CHAPTER I')
assert.match(r.headers['Cache-Control'], /s-maxage/)
await call('GET', { book: 84, part: 2 })
assert.equal(fetches, 1, 'book fetched once while warm')
assert.equal((await call('GET', { book: 84, part: 999 })).status, 404)
assert.equal((await call('GET', { book: 123456, part: 1 })).status, 404)
assert.equal((await call('GET', { book: 1342, part: 1 })).status, 502)

// Club: empty, pick a book, read, streaks.
r = await look(A)
assert.equal(r.json.book, null)
assert.equal((await post(A, { action: 'read', part: 1 })).status, 400, 'needs a book first')
r = await post(A, { action: 'book', book: 84, name: 'Sam' })
assert.equal(r.json.book, 84)
assert.equal(r.json.since, day)
r = await post(A, { action: 'read', part: 1, name: 'Sam' })
assert.equal(r.json.you.part, 1)
assert.equal(r.json.you.streak, 1)
assert.equal(r.json.you.today, true)
assert.equal(r.json.streak, 1)
assert.equal(r.json.you.reader, readerOf(A))
assert.ok(!JSON.stringify(r.json).includes(A), 'client ids never leak')
r = await post(A, { action: 'read', part: 2 }) // reading ahead the same day
assert.equal(r.json.you.part, 2)
assert.equal(r.json.you.streak, 1)
r = await post(A, { action: 'read', part: 1 }) // re-reading doesn't go backwards
assert.equal(r.json.you.part, 2)

r = await post(B, { action: 'read', part: 1, name: 'Alex' })
assert.equal(r.json.readToday, 2)
assert.deepEqual(r.json.members.map((m) => [m.name, m.part]), [['Sam', 2], ['Alex', 1]])

now += DAY_MS; day++
r = await look(A)
assert.equal(r.json.you.streak, 1, 'yesterday still counts until you miss a day')
assert.equal(r.json.you.today, false)
r = await post(B, { action: 'read', part: 2 })
assert.equal(r.json.streak, 2, 'club streak: someone read each day')
assert.equal(r.json.members.find((m) => m.name === 'Alex').streak, 2)
now += 2 * DAY_MS; day += 2
r = await look(A)
assert.equal(r.json.streak, 0)
assert.equal(r.json.you.streak, 0)
r = await post(A, { action: 'read', part: 3 })
assert.equal(r.json.you.streak, 1)
assert.equal(r.json.you.best, 1)

// Switching books keeps progress per book.
r = await post(A, { action: 'book', book: 1342 })
assert.equal(r.json.you.part, 0)
r = await post(A, { action: 'book', book: 84 })
assert.equal(r.json.you.part, 3)

// Merge: another club folds in.
const OTHER = 'club00000000000000002'
await call('POST', { club: OTHER, clientId: 'phone-cccc-0003', day, action: 'book', book: 84, name: 'Jo' })
await call('POST', { club: OTHER, clientId: 'phone-cccc-0003', day, action: 'read', part: 5 })
r = await post(A, { action: 'merge', from: OTHER })
assert.equal(r.json.members[0].name, 'Jo')
assert.equal(r.json.members[0].part, 5)

// Validation, and no Redis.
assert.equal((await post(A, { action: 'book', book: 1 })).status, 400)
assert.equal((await post(A, { action: 'nope' })).status, 400)
assert.equal((await post(A, { action: 'read', part: 0 })).status, 400)
assert.equal((await call('GET', { club: 'x', clientId: A, day })).status, 400)
assert.equal((await call('GET', { club: CLUB, clientId: A, day: 3 })).status, 400)
const off = createHandler(null, { now: () => now, fetchImpl: fakeFetch })
let out
await off({ method: 'GET', query: { club: CLUB, clientId: A, day }, headers: {} }, { setHeader() {}, status() { return this }, json(j) { out = j; return this } })
assert.equal(out.configured, false)

console.log('books: all checks passed')
