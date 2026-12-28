// Only for an isolated demo Firestore emulator. No production connection.
import assert from 'node:assert/strict'
import {readFile} from 'node:fs/promises'
const server='http://127.0.0.1:8080/v1/'
const db='projects/demo-mobile-dive/databases/(default)/documents'
const src=(await readFile(new URL('../public/waitlist.js',import.meta.url),'utf8'))
  .replace('projects/mobile-dive/', 'projects/demo-mobile-dive/')
  .replace('https://firestore.googleapis.com/v1/',server)
globalThis.location={origin:'https://skydiveios.com'}
const {join,entry}=await import('data:text/javascript;base64,'+Buffer.from(src).toString('base64'))
const addr='test-'+crypto.randomUUID()+'@example.com'
const doc=await entry(addr,true)
const url=server+doc.update.name
const write=async d=>fetch(server+db+':commit',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({writes:[d]})})
const read=async()=> (await (await fetch(url,{headers:{Authorization:'Bearer owner'}})).json()).fields.allowPallavNews.booleanValue
await join(addr,true)
assert.equal(await read(),true)
await join(addr,false)
assert.equal(await read(),false)
await join(addr,true)
assert.equal(await read(),false)
assert.equal((await fetch(url)).status,403)
assert.equal((await fetch(server+db+'/betaWaitlist')).status,403)
assert.equal((await fetch(url,{method:'DELETE'})).status,403)
for(const change of [
  w=>w.update.name+='x',
  w=>w.update.fields.email.stringValue='other@example.com',
  w=>w.update.fields.extra={stringValue:'test'},
  w=>delete w.update.fields.allowPallavNews,
  w=>w.update.fields.allowPallavNews={stringValue:'true'},
  w=>delete w.updateTransforms
]){
 const altered=await entry(addr,false)
 change(altered)
 assert.equal((await write(altered)).status,403)
}
const legacy=await entry(addr,false)
legacy.update.name=legacy.update.name.replace('/betaWaitlist/','/waitlist/')
assert.equal((await write(legacy)).status,403)
delete legacy.update.fields.allowPallavNews
assert.equal((await write(legacy)).status,200)
console.log('Passed signup, opt-out, duplicate, access controls and list isolation.')
