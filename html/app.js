// The job centre page. It only shows what the server sends and asks for changes.
const app = document.getElementById('app')
const S = { labels: {}, lang: 'en', data: null, tab: 'jobs', report: null, ahead: 1, days: 1, reviews: {}, funding: {}, sure: false, busy: false }

function h(tag, props, ...kids) {
  const el = document.createElement(tag)
  for (const [k, v] of Object.entries(props || {})) {
    if (v === undefined || v === null || v === false) continue
    if (k === 'class') el.className = v
    else if (k.startsWith('on')) el.addEventListener(k.slice(2), v)
    else if (k.includes('-')) el.setAttribute(k, v)
    else el[k] = v
  }
  for (const kid of kids.flat(Infinity)) if (kid !== null && kid !== undefined && kid !== false) el.append(kid)
  return el
}

const NS = 'http://www.w3.org/2000/svg'
const PATHS = { bag: 'M4 8h16v11H4zM9 8V5h6v3M4 13h16', close: 'M6 6l12 12M18 6L6 18', star: 'M12 3l2.7 5.8 6.3.8-4.6 4.4 1.2 6.3L12 17.2l-5.6 3.1 1.2-6.3L3 9.6l6.3-.8z' }
function icon(name) {
  const svg = document.createElementNS(NS, 'svg')
  svg.setAttribute('viewBox', '0 0 24 24')
  svg.setAttribute('aria-hidden', 'true')
  const path = document.createElementNS(NS, 'path')
  path.setAttribute('d', PATHS[name])
  svg.append(path)
  return svg
}

const list = (x) => (Array.isArray(x) ? x : []) // an empty Lua table can arrive as an object
const t = (key, ...args) => args.reduce((text, a) => text.replace('%s', () => a), S.labels[key] ?? key)
const locale = () => { try { return Intl.getCanonicalLocales(S.lang)[0] } catch { return 'en' } }
const dayText = (day) => new Date(day * 86400000).toLocaleDateString(locale(), { timeZone: 'UTC', weekday: 'short', day: 'numeric', month: 'short' })
const timeText = (s) => new Date(s * 1000).toLocaleString(locale(), { weekday: 'short', day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' })
const money = (n) => '$' + Number(n || 0).toLocaleString('en-US')
const bar = (part) => { const i = h('i'); i.style.width = Math.max(0, Math.min(100, part * 100)) + '%'; return h('div', { class: 'bar' }, i) }

async function post(name, data = {}) {
  try {
    const res = await fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', body: JSON.stringify(data) })
    return (await res.json()) || { ok: false, err: 'err_generic' }
  } catch {
    return { ok: false, err: 'err_generic' }
  }
}

function toast(text, good) {
  app.querySelector('.toast')?.remove()
  const el = h('div', { class: good ? 'toast good' : 'toast', role: 'alert' }, text)
  app.append(el)
  setTimeout(() => el.remove(), 4000)
}

// One request at a time. A change answers with the whole page again.
async function act(name, data) {
  if (S.busy) return false
  S.busy = true
  draw()
  const res = await post(name, data)
  S.busy = false
  if (res.ok) S.data = res
  draw()
  toast(res.ok ? t('ui_done') : t(res.err || 'err_generic', ...list(res.args)), res.ok)
  return res.ok
}

const button = (cls, text, onclick, disabled) => h('button', { class: ('btn ' + cls).trim(), onclick, disabled: disabled || S.busy }, text)
const typing = { onfocus: () => post('typing', { on: true }), onblur: () => post('typing', { on: false }) }

function stepper(cls, text, value, min, max, step, set) {
  const move = (by) => () => { set(Math.max(min, Math.min(max, value + by))); draw() }
  return h('div', { class: ('step ' + cls).trim() },
    h('button', { title: t('ui_less'), 'aria-label': t('ui_less'), disabled: value <= min, onclick: move(-step) }, '−'), h('b', {}, text),
    h('button', { title: t('ui_more'), 'aria-label': t('ui_more'), disabled: value >= max, onclick: move(step) }, '+'))
}

function jobsPage(d) {
  return [h('p', { class: 'help' }, t('ui_jobs_help'), d.desk ? null : ' ' + t('ui_away')), list(d.jobs).map((j) => {
    const free = Math.max(0, j.slots - j.staff)
    const chip = !j.open ? h('span', { class: 'chip bad' }, t('ui_not_hiring')) : free > 0 ? h('span', { class: 'chip good' }, t('ui_free', free)) : h('span', { class: 'chip' }, t('ui_full'))
    const action = j.held ? h('span', { class: 'chip' }, t('ui_your_job'))
      : j.applied ? button('', t('ui_withdraw'), () => act('withdraw', { job: j.id }))
        : button('go', t(free > 0 ? 'ui_apply' : 'ui_join_list'), () => act('apply', { job: j.id }), !j.open || !d.desk || d.level < j.level)
    return h('div', { class: 'row' },
      h('div', { class: 'name' }, j.label, h('small', {}, t('ui_start_rank', j.rank), j.level > 0 ? ' · ' + t('ui_level_needed', j.level) : null)),
      h('div', { class: 'places' }, t('ui_positions', j.staff, j.slots), bar(j.slots ? j.staff / j.slots : 0), j.waiting ? h('span', { class: 'muted' }, t('ui_waiting', j.waiting)) : null),
      chip, action)
  })]
}

function minePage(d) {
  if (!list(d.mine).length) return h('p', { class: 'help' }, t('ui_no_work'))
  const line = (label, part, value) => h('div', { class: 'line' }, h('span', {}, label), bar(part), h('span', {}, value))
  return [h('p', { class: 'help' }, t('ui_score_help')), d.mine.map((m) => h('div', { class: 'card' },
    h('div', { class: 'top' },
      h('div', { class: 'name' }, `${m.label}: ${m.rank}`, h('small', {}, m.fresh ? t('ui_new') : m.next ? t('ui_next_rank', m.next) : t('ui_top_rank'))),
      h('div', { class: 'score', 'aria-label': `${t('ui_score')} ${m.score}` }, `${m.score}/100`, h('small', {}, t('ui_place', m.place, m.of)))),
    line(t('ui_time'), m.target ? m.minutes / m.target : 1, t('ui_time_value', m.minutes, m.target)),
    line(t('ui_work'), m.work / 100, t('ui_work_value', m.units, m.work)),
    line(t('ui_rating'), (m.rating - 1) / 4, t('ui_rating_value', m.rating.toFixed(1), m.reviews)),
    m.excess ? line(t('ui_excess'), 0, t('ui_excess_value', m.excess, m.excess * d.holiday.ExcessPoints)) : null))]
}

function holidaysPage(d) {
  const H = d.holiday
  return [h('p', { class: 'help' }, t('ui_holiday_help', H.Notice, H.Allowance, H.ExcessPoints)),
    h('div', { class: 'form' },
      h('div', { class: 'field' }, h('div', { class: 'label' }, t('ui_first_day')), stepper('', dayText(d.today + S.ahead), S.ahead, H.Notice, H.MaxAhead, 1, (v) => { S.ahead = v })),
      h('div', { class: 'field' }, h('div', { class: 'label' }, t('ui_length')), stepper('short', t('ui_days', S.days), S.days, 1, H.MaxDays, 1, (v) => { S.days = v })),
      button('go', t('ui_book'), () => act('book', { ahead: S.ahead, days: S.days }), !list(d.mine).length)),
    h('h2', {}, t('ui_booked')),
    list(d.holidays).length ? d.holidays.map((v) => {
      const last = v.start + v.days - 1
      const begun = d.today >= v.start
      return h('div', { class: 'row' }, h('div', { class: 'name' }, `${dayText(v.start)} – ${dayText(last)}`, h('small', {}, t('ui_days', v.days))),
        v.excess ? h('span', { class: 'chip bad' }, t('ui_over', v.excess)) : null,
        d.today < last || !begun ? button('', t(begun ? 'ui_end_today' : 'ui_cancel'), () => act('cancel', { id: v.id })) : null)
    }) : h('p', { class: 'help' }, t('ui_no_holidays'))]
}

const still = (n) => h('div', { class: 'stars', role: 'img', 'aria-label': t('ui_stars', n) }, `${'★'.repeat(n)}${'☆'.repeat(5 - n)}`)

function reviewsPage(d) {
  const about = list(S.report?.reviews)
  return [h('p', { class: 'help' }, t('ui_review_help')),
    list(d.meet).length ? d.meet.map((m) => {
      const r = S.reviews[m.id] ||= { stars: 0, text: '' }
      const input = h('input', { type: 'text', maxLength: d.maxText, placeholder: t('ui_comment'), 'aria-label': t('ui_comment'), value: r.text, oninput: () => { r.text = input.value }, ...typing })
      return h('div', { class: 'card' },
        h('div', { class: 'top' }, h('div', { class: 'name' }, m.name, h('small', {}, m.job)),
          h('div', { class: 'stars' }, [1, 2, 3, 4, 5].map((n) => h('button', { class: n <= r.stars ? 'on' : null, title: t('ui_stars', n), 'aria-label': t('ui_stars', n), 'aria-pressed': String(n === r.stars), onclick: () => { r.stars = n; draw() } }, icon('star'))))),
        h('div', { class: 'write' }, input, button('go', t('ui_send'), () => act('review', { id: m.id, stars: r.stars, text: r.text }), !r.stars)))
    }) : h('p', { class: 'help' }, t('ui_nobody')),
    h('h2', {}, t('ui_about_you')),
    about.length ? about.map((r) => h('div', { class: 'row' }, h('div', { class: 'name' }, r.comment || t('ui_stars', r.stars), h('small', {}, `${r.job} · ${timeText(r.created)}`)), still(r.stars)))
      : h('p', { class: 'help' }, t('ui_no_reviews'))]
}

const OUTCOMES = { fired: 'bad', cut: 'bad', promoted: 'good up' }
function reportPage() {
  if (!S.report) return null
  if (!S.report.at) return h('p', { class: 'help' }, t('ui_no_report'))
  return [h('p', { class: 'help' }, t('ui_report_of', timeText(S.report.at))), list(S.report.jobs).map((j) => [h('h2', {}, j.label), j.rows.map((r) =>
    h('div', { class: r.me ? 'row me' : 'row' },
      h('div', { class: 'name' }, r.name, h('small', {}, [r.rank, t('ui_minutes', r.minutes), r.me ? t('ui_rating_value', r.rating.toFixed(1), r.reviews) : null, r.me && r.excess ? t('ui_over', r.excess) : null].filter(Boolean).join(' · '))),
      h('b', { title: t('ui_score') }, `${r.score}/100`), h('span', { class: ('chip ' + (OUTCOMES[r.outcome] || '')).trim() }, t('ui_out_' + r.outcome))))])]
}

function staffPage(d) {
  return [h('p', { class: 'help' }, t('ui_staff_help'), d.treasury !== undefined && d.treasury !== null ? ' ' + t('ui_treasury', money(d.treasury)) : null),
    list(d.jobs).map((j) => {
      const now = S.funding[j.id] ?? j.funding
      return h('div', { class: 'row' }, h('div', { class: 'name' }, j.label, h('small', {}, t('ui_positions', j.staff, j.slots))),
        h('span', { class: 'muted' }, t('ui_funding')), stepper('short', now + '%', now, 0, d.maxFunding || 300, 10, (v) => { S.funding[j.id] = v }),
        button('go', t('ui_save'), async () => { if (await act('funding', { job: j.id, percent: now })) { delete S.funding[j.id]; draw() } }, now === j.funding),
        button('', t(j.open ? 'ui_close_hiring' : 'ui_open_hiring'), () => act('toggle', { job: j.id })))
    }),
    button('stop', t(S.sure ? 'ui_run_sure' : 'ui_run'), () => {
      if (!S.sure) { S.sure = true; return draw() }
      S.sure = false
      act('runReport')
    })]
}

async function show(tab) {
  S.tab = tab
  S.sure = false
  draw()
  if (tab !== 'reviews' && tab !== 'report') return
  const res = await post('report')
  if (res.ok) S.report = res
  if (S.tab === tab) draw()
}

function draw() {
  const d = S.data
  if (!d) return
  const pages = { jobs: jobsPage, mine: minePage, holidays: holidaysPage, reviews: reviewsPage, report: reportPage, staff: staffPage }
  const scroll = app.dataset.tab === S.tab ? app.querySelector('.view')?.scrollTop || 0 : 0
  const message = app.querySelector('.toast')
  app.dataset.tab = S.tab
  app.replaceChildren(
    h('div', { class: 'head' }, h('div', { class: 'logo' }, icon('bag')), h('h1', {}, t('title')),
      h('div', { class: 'info' }, h('div', {}, t('ui_reputation', d.level, d.points)), h('div', {}, t('ui_next_report', timeText(d.nextReport)))),
      h('button', { class: 'x', title: t('ui_close'), 'aria-label': t('ui_close'), onclick: () => post('close') }, icon('close'))),
    h('div', { class: 'tabs' }, Object.keys(pages).filter((id) => id !== 'staff' || d.admin).map((id) =>
      h('button', { class: S.tab === id ? 'tab on' : 'tab', 'aria-current': S.tab === id ? 'page' : null, onclick: () => show(id) }, t('ui_tab_' + id)))),
    h('div', { class: 'view' }, [pages[S.tab](d)].flat(Infinity)))
  if (message) app.append(message)
  app.querySelector('.view').scrollTop = scroll
}

window.addEventListener('message', ({ data }) => {
  if (data.action === 'close') app.hidden = true
  if (data.action === 'open') {
    Object.assign(S, { labels: data.labels, lang: data.lang || 'en', data: data.data, tab: 'jobs', report: null, ahead: data.data.holiday.Notice, days: 1, reviews: {}, funding: {}, sure: false, busy: false })
    draw()
    app.hidden = false
  }
})
window.addEventListener('keydown', (e) => { if (e.key === 'Escape' && !app.hidden) post('close') })
