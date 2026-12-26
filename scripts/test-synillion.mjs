// node scripts/test-synillion.mjs — the Synillion pass-through and the
// Space Facts daily picks.
import assert from 'node:assert/strict'
import { createHandler } from '../api/synillion.js'

const calls = []
const fetchImpl = async (url, init) => {
  calls.push({ url, init })
  if (init.method === 'POST') return { status: 429, text: async () => '{"ok":false,"error":"that\'s all the judging for today"}' }
  return { status: 200, text: async () => JSON.stringify({ day: '2026-12-20', url }) }
}
const h = createHandler({ fetchImpl, upstream: 'https://up/api/synillion' })
const res = () => {
  const r = { code: 0, body: '', headers: {} }
  r.status = (c) => ((r.code = c), r)
  r.json = (j) => ((r.body = JSON.stringify(j)), r)
  r.send = (t) => ((r.body = t), r)
  r.setHeader = (k, v) => (r.headers[k] = v)
  return r
}

let r = res()
await h({ method: 'GET', query: {} }, r)
assert.equal(r.code, 200)
assert.equal(JSON.parse(r.body).url, 'https://up/api/synillion')

r = res()
await h({ method: 'GET', query: { reveal: '2' } }, r)
assert.equal(JSON.parse(r.body).url, 'https://up/api/synillion?reveal=2')

r = res()
await h({ method: 'GET', query: { reveal: '2&x=1' } }, r)
assert.equal(r.code, 400)

r = res()
await h({ method: 'POST', body: { round: 0, slot: 1, guess: 'radiant', extra: 'dropped' } }, r)
assert.equal(r.code, 429)
assert.deepEqual(JSON.parse(calls.at(-1).init.body), { round: 0, slot: 1, guess: 'radiant' })

r = res()
await h({ method: 'POST', body: { round: 'x', slot: 1, guess: 'a' } }, r)
assert.equal(r.code, 400)

// Space Facts: 8 a day, the right answer is among the choices, and the bank
// goes all the way round before anything repeats.
const store = {}
globalThis.localStorage = { getItem: (k) => store[k] ?? null, setItem: (k, v) => (store[k] = v) }
const { readFileSync } = await import('node:fs')
const bank = JSON.parse(readFileSync(new URL('../src/spacefacts.json', import.meta.url)))
const iosBank = readFileSync(new URL('../ios/SammyWordMessages/Resources/spacefacts.json', import.meta.url), 'utf8')
assert.equal(readFileSync(new URL('../src/spacefacts.json', import.meta.url), 'utf8'), iosBank, 'spacefacts.json copies differ')
const { quizFor } = await import('../src/spacefacts.js')
const seen = new Set()
const days = Math.floor(bank.questions.length / bank.perDay)
for (let d = 1; d <= days; d++) {
  const quiz = quizFor(d)
  assert.equal(quiz.length, 8)
  for (const q of quiz) {
    const src = bank.questions.find((x) => x.q === q.q)
    assert.equal(q.options[q.answer], src.options[0])
    assert.ok(!seen.has(q.q), `repeat on day ${d}`)
    seen.add(q.q)
  }
}
assert.deepEqual(quizFor(40), quizFor(40))
console.log('synillion + space facts ok')
