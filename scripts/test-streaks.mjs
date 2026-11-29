// Checks for api/streaks.js against an in-memory Redis stand-in. Run: node scripts/test-streaks.mjs
import assert from 'node:assert/strict'
import { createHandler } from '../api/streaks.js'

class FakeRedis {
  m = new Map()
  s(k) { if (!this.m.has(k)) this.m.set(k, new Set()); return this.m.get(k) }
  h(k) { if (!this.m.has(k)) this.m.set(k, new Map()); return this.m.get(k) }
  async incr(k) { const v = (this.m.get(k) || 0) + 1; this.m.set(k, v); return v }
  async expire() { return 1 }
  async sadd(k, v) { this.s(k).add(v); return 1 }
  async scard(k) { return this.m.get(k)?.size || 0 }
  async sismember(k, v) { return this.m.get(k)?.has?.(v) ? 1 : 0 }
  async hgetall(k) { const h = this.m.get(k); return h && h.size ? Object.fromEntries(h) : null }
  async hset(k, obj) { for (const [f, v] of Object.entries(obj)) this.h(k).set(f, String(v)); return 1 }
}

const DAY_MS = 86400000
let now = Date.UTC(2026, 10, 29, 18) // Sammy Word day 12
const redis = new FakeRedis()
const handler = createHandler(redis, { now: () => now })
const PAIR = 'chat0000000000000001'
const A = 'phone-aaaa-0001'
const B = 'phone-bbbb-0002'

async function call(method, data) {
  let status, json
  const res = { status(s) { status = s; return this }, json(j) { json = j; return this } }
  await handler(method === 'GET' ? { method, query: data, headers: {} } : { method, body: data, headers: {} }, res)
  return { status, json }
}
const play = (who, day) => call('POST', { pair: PAIR, clientId: who, day })
const look = (who, day) => call('GET', { pair: PAIR, clientId: who, day })

// One person alone doesn't count.
let r = await play(A, 12)
assert.equal(r.json.streak, 0)
assert.equal(r.json.today, 1)
assert.equal(r.json.you, true)
assert.equal((await look(B, 12)).json.you, false)
// Both played: 1.
r = await play(B, 12)
assert.equal(r.json.streak, 1)
// Playing twice the same day changes nothing.
r = await play(B, 12)
assert.equal(r.json.streak, 1)

// Next day: still alive before anyone plays, 2 once both have.
now += DAY_MS
assert.equal((await look(A, 13)).json.streak, 1)
await play(A, 13)
r = await play(B, 13)
assert.equal(r.json.streak, 2)
assert.equal(r.json.best, 2)

// Skip a day: it's gone, and restarts at 1.
now += 2 * DAY_MS
assert.equal((await look(A, 15)).json.streak, 0)
await play(A, 15)
r = await play(B, 15)
assert.equal(r.json.streak, 1)
assert.equal(r.json.best, 2)

// Only today ±1 is accepted, and tokens must look random.
assert.equal((await play(A, 3)).status, 400)
assert.equal((await call('POST', { pair: 'x', clientId: A, day: 15 })).status, 400)
assert.equal((await call('POST', { pair: PAIR, clientId: 'x', day: 15 })).status, 400)

console.log('streaks: all checks passed')
