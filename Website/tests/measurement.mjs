import assert from 'node:assert/strict'
import {readFile} from 'node:fs/promises'
import test from 'node:test'
const script=await readFile(new URL('../public/measurement.js', import.meta.url),'utf8')
const {attribution}=await import('data:text/javascript;base64,'+Buffer.from(script).toString('base64'))
const home='https://skydiveios.com/'
test('campaigns and referring sites do not carry email, query or path data',()=>{
 const fields=attribution(home+'waitlist?email=test@example.com&utm_source=x&utm_medium=social&utm_campaign=waitlist&utm_content=name#private','https://t.co/private?a=123')
 assert.deepEqual(fields,{page_location:home+'waitlist',page_referrer:'https://t.co/',campaign_source:'x',campaign_medium:'social',campaign_name:'waitlist'})
 assert.deepEqual(attribution(home+'?utm_source=abc%40example.com','https://news.ycombinator.com/item?id=123'),{page_location:home,page_referrer:'https://news.ycombinator.com/'})
})
test('maps X, preserves direct and internal visits, ignores non-web referrers',()=>{
 assert.equal(attribution(home,'https://t.co/abc').campaign_source,'x')
 for (const ref of ['','https://mobile-dive.web.app/','https://skydiveios.com/','file:///secret.html','not a URL']) assert.deepEqual(attribution(home,ref),{page_location:home,page_referrer:''})
})
test('signal only follows a confirmed write and never carries form data',async()=>{
 const waitlist=await readFile(new URL('../public/waitlist.js',import.meta.url),'utf8')
 assert(waitlist.indexOf('await join(address, news.checked')<waitlist.indexOf("window.dispatchEvent(new Event('md:joined'))"))
 assert(!script.includes('form.elements'))
})
