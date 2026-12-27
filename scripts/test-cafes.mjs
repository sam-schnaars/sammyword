// node scripts/test-cafes.mjs — the Random Cafe lookup, with fake OSM servers.
import assert from 'node:assert/strict'
import { createHandler, distance, toCafes } from '../api/cafes.js'

const els = [
  { type: 'node', id: 1, lat: 37.7601, lon: -122.4201, tags: { name: 'Near Beans', 'addr:housenumber': '1', 'addr:street': 'Valencia St' } },
  { type: 'way', id: 2, center: { lat: 37.765, lon: -122.42 }, tags: { name: 'Far Cup', opening_hours: 'Mo-Su 07:00-17:00' } },
  { type: 'node', id: 3, lat: 37.761, lon: -122.421, tags: {} },
  { type: 'node', id: 4, lat: 37.7601, lon: -122.4201, tags: { name: 'near beans' } },
]
const c = toCafes(els, { lat: 37.76, lng: -122.42 })
assert.deepEqual(c.map((x) => x.name), ['Near Beans', 'Far Cup'])
assert.equal(c[0].address, '1 Valencia St')
assert.equal(c[1].id, 'w2')
assert.ok(distance({ lat: 0, lng: 0 }, { lat: 0, lng: 1 }) > 111000)

const calls = []
const many = Array.from({ length: 8 }, (_, i) => ({ type: 'node', id: i, lat: 37.76 + i / 1000, lon: -122.42, tags: { name: `Cafe ${i}` } }))
const fetchImpl = async (url, init) => {
  calls.push({ url, body: init?.body })
  if (url.startsWith('https://nom')) return { ok: true, json: async () => (url.includes('nowhere') ? [] : [{ lat: '37.7599', lon: '-122.4148', display_name: 'Mission District, San Francisco, CA' }]) }
  if (url === 'https://down') return { ok: false, status: 504 }
  const small = decodeURIComponent(init.body).includes('around:1500')
  return { ok: true, json: async () => ({ elements: small ? els : many }) }
}
class FakeRedis { m = new Map(); async get(k) { return this.m.get(k) ?? null } async set(k, v) { this.m.set(k, v); return 'OK' } }
const redis = new FakeRedis()
const h = createHandler({ fetchImpl, redis, overpass: ['https://down', 'https://up'] })
const res = () => {
  const r = { code: 0, body: null, headers: {} }
  r.status = (n) => ((r.code = n), r)
  r.json = (j) => ((r.body = j), r)
  r.setHeader = (k, v) => (r.headers[k] = v)
  return r
}

let r = res()
await h({ query: { lat: '37.760412', lng: '-122.420377' } }, r)
assert.equal(r.code, 200)
assert.deepEqual(r.body.center, { lat: 37.76, lng: -122.42 })
assert.equal(r.body.cafes.length, 8, 'widens to 5 km when there are few cafes')
assert.ok(calls.some((x) => x.body?.includes(encodeURIComponent('37.76,-122.42'))), 'only rounded coordinates go out')
assert.ok(!calls.some((x) => x.body?.includes('760412')))

r = res()
await h({ query: { q: 'Mission District, SF' } }, r)
assert.equal(r.code, 200)
assert.equal(r.body.center.label, 'Mission District, San Francisco')

r = res()
await h({ query: { q: 'nowhere' } }, r)
assert.equal(r.code, 404)

r = res()
await h({ query: { lat: 'x', lng: '1' } }, r)
assert.equal(r.code, 400)
// A second search in the same square comes from the cache, even with Overpass down.
const before = calls.filter((x) => x.url === 'https://up').length
const h2 = createHandler({ fetchImpl: async (url, init) => (url.startsWith('https://nom') ? fetchImpl(url, init) : { ok: false, status: 504 }), redis, overpass: ['https://down'] })
r = res()
await h2({ query: { lat: '37.7612', lng: '-122.4199' } }, r)
assert.equal(r.code, 200)
assert.ok(r.body.cafes.length >= 1)
assert.equal(calls.filter((x) => x.url === 'https://up').length, before)
// All servers down and nothing cached: a clean error.
r = res()
await createHandler({ fetchImpl: async () => ({ ok: false, status: 504 }), redis: null, overpass: ['https://down'] })({ query: { lat: '10', lng: '10' } }, r)
assert.equal(r.code, 502)
console.log('cafes ok')
