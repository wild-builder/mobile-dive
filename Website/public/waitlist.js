const base = 'projects/mobile-dive/databases/(default)/documents'
const domain = /^[a-z0-9!#$%&'*+/=?^_`{|}~.-]{1,64}@[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)*\.[a-z]{2,63}$/
export function validEmail(email) {
  return email.length <= 254 && domain.test(email) && !/^\.|\.\.|\.@/.test(email)
}
export async function entry(email, news) {
  const hash = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(email))
  const key = Array.from(new Uint8Array(hash), byte => byte.toString(16).padStart(2, '0')).join('')
  return {
    update: { name: base + '/betaWaitlist/' + key, fields: { email: { stringValue: email }, allowPallavNews: { booleanValue: news } } },
    updateTransforms: [{ fieldPath: 'lastRequestedAt', setToServerValue: 'REQUEST_TIME' }]
  }
}
// Keep local previews and forks from submitting to the production waitlist.
// This protects contributors from mistakes. Firestore rules control access.
export const waitlistLive = ['https://skydiveios.com', 'https://www.skydiveios.com', 'https://mobile-dive.web.app', 'https://mobile-dive.firebaseapp.com']
  .includes(globalThis.location?.origin)

export async function join(email, news, signal) {
  if (!waitlistLive) throw new Error('Waitlist disabled in preview')
  if (!validEmail(email) || typeof news !== 'boolean') throw new Error('Invalid entry')
  const write = await entry(email, news)
  function commit(write) {
    return fetch('https://firestore.googleapis.com/v1/' + base + ':commit', {
      method: 'POST', credentials: 'omit', referrerPolicy: 'no-referrer', signal,
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ writes: [write] })
    })
  }
  let res = await commit(write)
  // A repeat signup must never opt a previously opted-out address back in.
  // If the rule refused the checkbox, refresh only an existing entry's timestamp.
  if (news && res.status === 403) {
    res = await commit({ ...write, currentDocument: { exists: true }, updateMask: { fieldPaths: ['email'] } })
  }
  if (!res.ok || !(await res.json()).writeResults?.[0]?.updateTime) throw new Error('Signup not saved')
}

function setup(form) {
  const { email, news } = form.elements
  const submit = form.querySelector('button')
  const label = submit.querySelector('span')
  const feedback = document.getElementById('feedback')
  submit.disabled = false
  email.addEventListener('input', () => {
    email.removeAttribute('aria-invalid')
    feedback.textContent = ''
  })
  form.addEventListener('submit', async event => {
    event.preventDefault()
    if (submit.disabled) return
    const address = email.value.trim().toLowerCase()
    if (!validEmail(address)) {
      feedback.textContent = 'Enter a valid email address.'
      email.setAttribute('aria-invalid', 'true')
      email.focus()
      return
    }
    feedback.textContent = ''
    submit.disabled = news.disabled = email.readOnly = true
    label.textContent = 'Joining…'
    const controller = new AbortController()
    const timer = setTimeout(() => controller.abort(), 12000)
    try {
      await join(address, news.checked, controller.signal)
      form.reset()
      document.getElementById('entry').hidden = true
      const success = document.getElementById('success')
      success.hidden = false
      success.querySelector('h1').focus()
      window.dispatchEvent(new Event('md:joined'))
    } catch {
      feedback.textContent = !waitlistLive ? 'Preview only. No email was saved.'
        : navigator.onLine ? 'Couldn’t confirm your signup. Please try again.'
        : 'You’re offline. Reconnect and try again.'
    } finally {
      clearTimeout(timer)
      submit.disabled = news.disabled = email.readOnly = false
      label.textContent = 'Join waitlist'
    }
  })
}
if (typeof document !== 'undefined') setup(document.getElementById('signup'))
