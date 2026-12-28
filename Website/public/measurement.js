// Website only. Keep the waitlist payload and any address identifiers out of this module.
const stream = 'G-5D5F67H04H'
const sites = ['skydiveios.com','www.skydiveios.com','mobile-dive.web.app','mobile-dive.firebaseapp.com']
const preference = 'md.metrics.v1'
const joined = 'md.joined.v1'
const lifetime = 180 * 86400

// Never forward query strings, fragments, referrer paths or arbitrary campaign data.
export function attribution(href, referrer) {
  const url = new URL(href)
  const page = url.pathname === '/waitlist' ? '/waitlist' : url.pathname === '/privacy' ? '/privacy' : '/'
  const fields = {page_location: url.origin + page, page_referrer: ''}
  try {
    const ref = new URL(referrer)
    if (['https:', 'http:'].includes(ref.protocol) && !sites.includes(ref.hostname)) {
      fields.page_referrer = ref.origin + '/'
    }
  } catch {}
  for (const key of ['source', 'medium', 'campaign']) {
    const tag = url.searchParams.get('utm_' + key)
    if (tag && /^[a-z][a-z0-9_-]{0,39}$/i.test(tag)) fields['campaign_' + (key === 'campaign' ? 'name' : key)] = tag
  }
  if (!fields.campaign_source && /^https?:\/\/(www\.)?(t\.co|twitter\.com|x\.com)\/$/.test(fields.page_referrer)) {
    fields.campaign_source = 'x'
    fields.campaign_medium ||= 'social'
  }
  return fields
}

function setup() {
  const edit = document.getElementById('analytics-choice')
  const privacySignal = navigator.globalPrivacyControl || navigator.doNotTrack === '1'
  const read = key => { try { return localStorage.getItem(key) } catch { return null } }
  const save = (key, value) => { try { localStorage.setItem(key, value) } catch {} }
  const disable = 'ga-disable-' + stream
  const optedOut = () => privacySignal || read(preference) === 'off'
  function clear() {
    window[disable] = true
    for (const key of ['_ga','_ga_' + stream.slice(2)]) {
      document.cookie = key + '=;Max-Age=0;Path=/;Secure;SameSite=Lax'
    }
    try { localStorage.removeItem(joined) } catch {}
  }
  if (edit) {
    edit.disabled = !!privacySignal
    edit.hidden = false
    edit.textContent = privacySignal ? 'Analytics off by browser request' : optedOut() ? 'Allow analytics cookies' : 'Turn off analytics'
    edit.addEventListener('click', () => {
      const choice = optedOut() ? 'yes' : 'off'
      save(preference,choice)
      if (choice === 'off') clear()
      if (read(preference) === choice) location.reload()
      else edit.textContent = 'Browser storage unavailable'
    })
  }
  window.addEventListener('storage', e => { if (e.key === preference && optedOut()) clear() })
  if (optedOut()) return clear()
  window.dataLayer = window.dataLayer || []
  function gtag() { window.dataLayer.push(arguments) }
  gtag('consent','default',{ad_storage:'denied',ad_user_data:'denied',ad_personalization:'denied'})
  if (read(preference) !== 'yes') {
    gtag('consent','default',{analytics_storage:'denied',region:[
      'AT','BE','BG','HR','CY','CZ','DK','EE','FI','FR','DE','GR','HU','IS','IE','IT','LV','LI',
      'LT','LU','MT','NL','NO','PL','PT','RO','SK','SI','ES','SE','GB','CH'
    ]})
  }
  const fields = attribution(location.href,document.referrer)
  // Firebase's web stream can initialize on 'js' before the per-stream config.
  // Apply URL sanitization and turn off automatic pageviews before that first hit.
  const options = {
    ...fields, send_page_view:false,
    allow_google_signals:false,allow_ad_personalization_signals:false,
    cookie_expires:lifetime,cookie_update:false,cookie_domain:'none',
    cookie_flags:'SameSite=Lax;Secure'
  }
  gtag('set', options)
  gtag('js',new Date())
  gtag('config',stream,{...options})
  function emit(name) {
    if (!optedOut()) gtag('event',name,{...fields,send_to:stream})
  }
  emit('page_view')
  const script = document.createElement('script')
  script.async = true
  script.src = 'https://www.googletagmanager.com/gtag/js?id=' + stream
  document.head.append(script)
  document.addEventListener('click', event => {
    if (event.target.closest?.('a[href="/waitlist"]')) emit('waitlist_click')
  })
  let counted = false
  window.addEventListener('md:joined', () => {
    if (counted || optedOut() || Number(read(joined)) > Date.now()) return
    counted = true
    try {
      if (document.cookie.split('; ').some(c => c.startsWith('_ga='))) save(joined, String(Date.now() + lifetime * 1000))
    } catch {}
    emit('waitlist_join')
  })
}
if (typeof window !== 'undefined' && location.protocol === 'https:' && sites.includes(location.hostname)) setup()
