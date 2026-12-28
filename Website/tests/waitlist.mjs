import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import test from 'node:test'
const source = await readFile(new URL('../public/waitlist.js', import.meta.url), 'utf8')
async function load(origin) {
  globalThis.location = { origin }
  return import('data:text/javascript;base64,' + Buffer.from(source).toString('base64') + '#' + encodeURIComponent(origin))
}
test('only production hosts submit', async t => {
  t.mock.method(globalThis, 'fetch', () => assert.fail('unexpected network request'))
  for (const origin of ['http://127.0.0.1:5000', 'https://skydiveios.com.example.org', 'https://fork.example.org']) {
    const { join } = await load(origin)
    await assert.rejects(join('preview@example.com', true), /disabled in preview/)
  }
})
test('one address, one entry, separate list and explicit news flag', async t => {
  const {join} = await load('https://skydiveios.com')
  const send = t.mock.method(globalThis, 'fetch', async () => ({ ok: true, json: async () => ({writeResults:[{updateTime:'mock'}]}) }))
  for (const bad of ['x', 'foo@bar', 'a..b@example.com']) await assert.rejects(join(bad,true))
  await assert.rejects(join('signup@example.com'))
  for (const news of [true, false]) await join('signup@example.com', news)
  assert.equal(send.mock.callCount(), 2)
  const docs = send.mock.calls.map(c => JSON.parse(c.arguments[1].body).writes[0].update)
  assert.match(docs[0].name, /\/betaWaitlist\/[a-f0-9]{64}$/)
  assert.equal(docs[0].name, docs[1].name)
  assert.deepEqual(docs.map(d => d.fields.allowPallavNews.booleanValue), [true,false])
})
test('no false confirmation when the server fails', async t => {
  const {join} = await load('https://mobile-dive.web.app')
  const send = t.mock.method(globalThis, 'fetch', async () => ({ok:false,status:503}))
  await assert.rejects(join('signup@example.com', true))
  assert.equal(send.mock.callCount(),1)
})
