// Checks for api/scripts.js against an in-memory Redis stand-in. Run: node scripts/test-scripts.mjs
import assert from 'node:assert/strict'
import { createHandler, authorOf } from '../api/scripts.js'
import { PROMPTS } from '../api/_scriptPrompts.js'

class FakeRedis {
  m = new Map()
  s(k) { if (!this.m.has(k)) this.m.set(k, new Set()); return this.m.get(k) }
  h(k) { if (!this.m.has(k)) this.m.set(k, new Map()); return this.m.get(k) }
  async get(k) { return this.m.get(k) ?? null }
  async set(k, v, opts = {}) { if (opts.nx && this.m.has(k)) return null; this.m.set(k, v); return 'OK' }
  async del(k) { return this.m.delete(k) ? 1 : 0 }
  async incr(k) { const v = (this.m.get(k) || 0) + 1; this.m.set(k, v); return v }
  async expire() { return 1 }
  async sadd(k, v) { this.s(k).add(v); return 1 }
  async scard(k) { return this.m.get(k)?.size || 0 }
  async sismember(k, v) { return this.m.get(k)?.has?.(v) ? 1 : 0 }
  async hgetall(k) { const h = this.m.get(k); return h && h.size ? Object.fromEntries(h) : null }
  async hset(k, obj) { for (const [f, v] of Object.entries(obj)) this.h(k).set(f, String(v)); return 1 }
}

const DAY_MS = 86400000
let now = Date.UTC(2026, 11, 13, 18) // Sammy Word day 26
let day = 26
const redis = new FakeRedis()
const handler = createHandler(redis, { now: () => now })
const ROOM = 'room0000000000000001'
const A = 'phone-aaaa-0001'
const B = 'phone-bbbb-0002'

async function call(method, data) {
  let status, json
  const res = { status(s) { status = s; return this }, json(j) { json = j; return this } }
  await handler(method === 'GET' ? { method, query: data, headers: {} } : { method, body: data, headers: {} }, res)
  return { status, json }
}
const post = (who, data) => call('POST', { room: ROOM, clientId: who, day, ...data })
const look = (who, extra = {}) => call('GET', { room: ROOM, clientId: who, day, ...extra })

// Empty room.
let r = await look(A)
assert.equal(r.status, 200)
assert.deepEqual(r.json.lines, [])
assert.equal(r.json.streak, 0)
assert.equal(r.json.prompt, PROMPTS[25])

// A writes a scene heading and an action line; the streak starts.
r = await post(A, { action: 'insert', id: 'line-0001', after: null, kind: 's', text: 'INT. KITCHEN - NIGHT', name: 'Sam' })
assert.equal(r.json.lines.length, 1)
assert.equal(r.json.streak, 1)
assert.equal(r.json.youToday, true)
r = await post(A, { action: 'insert', id: 'line-0002', after: 'line-0001', kind: 'a', text: 'The fridge hums.', name: 'Sam' })
assert.deepEqual(r.json.lines.map((l) => l.id), ['line-0001', 'line-0002'])
assert.equal(r.json.lines[0].author, authorOf(A))
assert.ok(!JSON.stringify(r.json).includes(A), 'client ids never leak')

// A retried insert doesn't duplicate.
r = await post(A, { action: 'insert', id: 'line-0002', after: 'line-0001', kind: 'a', text: 'The fridge hums.' })
assert.equal(r.json.lines.length, 2)

// B inserts between them, edits A's line (anyone can), and sees A as here.
await look(A, { name: 'Sam', focus: 'line-0002' })
r = await post(B, { action: 'insert', id: 'line-0003', after: 'line-0001', kind: 'c', text: 'Alex', name: 'Alex' })
assert.deepEqual(r.json.lines.map((l) => l.id), ['line-0001', 'line-0003', 'line-0002'])
assert.equal(r.json.writersToday, 2)
assert.deepEqual(r.json.here, [{ author: authorOf(A), name: 'Sam', focus: 'line-0002' }])
r = await post(B, { action: 'edit', id: 'line-0002', text: 'The fridge hums. Loudly.', name: 'Alex' })
assert.equal(r.json.lines[2].text, 'The fridge hums. Loudly.')
assert.equal(r.json.lines[2].name, 'Alex')
r = await post(B, { action: 'edit', id: 'line-0003', kind: 'd' })
assert.equal(r.json.lines[1].kind, 'd')
assert.equal(r.json.lines[1].text, 'Alex')

// Unchanged version → no lines sent.
const v = r.json.v
r = await look(A, { since: v })
assert.equal(r.json.same, true)
assert.equal(r.json.lines, undefined)

// Delete and title.
r = await post(A, { action: 'delete', id: 'line-0003' })
assert.equal(r.json.lines.length, 2)
r = await post(A, { action: 'title', title: 'Fridge Noir' })
assert.equal(r.json.title, 'Fridge Noir')

// Streak: next day continues, skipping a day resets; an empty line doesn't count.
now += DAY_MS; day++
assert.equal((await look(A)).json.streak, 1)
r = await post(B, { action: 'insert', id: 'line-0004', after: 'line-0002', kind: 'a', text: '' })
assert.equal(r.json.streak, 1)
r = await post(B, { action: 'edit', id: 'line-0004', text: 'A knock.' })
assert.equal(r.json.streak, 2)
assert.equal(r.json.best, 2)
now += 2 * DAY_MS; day += 2
assert.equal((await look(A)).json.streak, 0)
r = await post(A, { action: 'insert', id: 'line-0005', after: 'line-0004', kind: 't', text: 'CUT TO:' })
assert.equal(r.json.streak, 1)
assert.equal(r.json.best, 2)

// Merge: a second phone's separate script folds into this one.
const OTHER = 'room0000000000000002'
await call('POST', { room: OTHER, clientId: B, day, action: 'insert', id: 'line-0099', after: null, kind: 'a', text: 'Elsewhere.' })
r = await post(A, { action: 'merge', from: OTHER })
assert.equal(r.json.lines.at(-1).id, 'line-0099')
r = await post(A, { action: 'merge', from: OTHER })
assert.equal(r.json.lines.filter((l) => l.id === 'line-0099').length, 1)

// Validation.
assert.equal((await post(A, { action: 'insert', id: 'line-0100', text: 'kys' })).json.error, 'blocked')
assert.equal((await post(A, { action: 'insert', id: 'x' })).status, 400)
assert.equal((await post(A, { action: 'nope' })).status, 400)
assert.equal((await call('POST', { room: 'x', clientId: A, day, action: 'title', title: 'x' })).status, 400)
assert.equal((await call('GET', { room: ROOM, clientId: A, day: 3 })).status, 400)

// No Redis: the apps fall back to a local script, still get the prompt.
const off = createHandler(null, { now: () => now })
let out
await off({ method: 'GET', query: { room: ROOM, clientId: A, day }, headers: {} }, { status() { return this }, json(j) { out = j; return this } })
assert.equal(out.configured, false)
assert.ok(out.prompt)

console.log('scripts: all checks passed')
