-- What the page shows and asks for.
local core, fail = JC.core, JC.fail

local function atDesk(src)
    local ped = GetPlayerPed(src)
    return ped and ped ~= 0 and #(GetEntityCoords(ped) - Config.Desk.coords) <= Config.Desk.distance + 2.0 or false
end
local function admin(src) return IsPlayerAceAllowed(src, Config.Ace) end

local names = {}
for job in pairs(Config.Jobs) do names[#names + 1] = job end
table.sort(names)

local function view(src)
    local who = JC.online[src]
    if not JC.ready or not who then return fail('err_generic') end
    local now = os.time()
    local points, level = JC.reputation(src)
    local out = { ok = true, desk = atDesk(src), admin = admin(src), points = points, level = level, today = Score.day(now), nextReport = JC.number('next_report', now),
        jobs = {}, mine = {}, holidays = {}, meet = JC.reviewable(who), holiday = Config.Holiday, maxText = Config.Reviews.MaxText }
    for _, job in ipairs(names) do
        local waiting = 0
        for _ in pairs(JC.apps[job]) do waiting = waiting + 1 end
        local row = JC.staff[job][who.cid]
        out.jobs[#out.jobs + 1] = { id = job, label = JC.label(job), rank = JC.rank(job, 0), staff = JC.count(job), slots = JC.slots(job), waiting = waiting, level = Config.Jobs[job].level,
            open = JC.open(job), held = row ~= nil, applied = JC.apps[job][who.cid] ~= nil, funding = out.admin and JC.funding(job) or nil }
        if row then
            local list = JC.standings(job, now)
            for place, p in ipairs(list) do
                if p.cid == who.cid then
                    out.mine[#out.mine + 1] = { id = job, label = JC.label(job), rank = JC.rank(job, p.grade), next = p.grade < Config.Jobs[job].maxGrade and JC.rank(job, p.grade + 1) or nil,
                        minutes = p.minutes, target = p.target, units = p.units, work = math.floor(p.work * 100 + 0.5), rating = p.rating, reviews = p.revN, excess = p.excess,
                        score = p.score, place = place, of = #list, fresh = p.fresh }
                end
            end
        end
    end
    for _, h in ipairs(JC.holidays[who.cid] or {}) do
        if h.start + h.days > out.today - 28 then
            local _, excess = Score.holiday(JC.holidays[who.cid], h.start, h.start + h.days - 1, Config.Holiday.Allowance)
            out.holidays[#out.holidays + 1] = { id = h.id, start = h.start, days = h.days, excess = excess }
        end
    end
    if out.admin then out.maxFunding, out.treasury = Config.Funding.MaxPercent, Economy.Active() and Economy.Treasury() or nil end
    return out
end

Callback.register('open', view)

local function register(name, fn)
    Callback.register(name, function(src, ...)
        local who = JC.online[src]
        if not JC.ready or not who then return fail('err_generic') end
        local now = GetGameTimer()
        if who.askedAt and now - who.askedAt < 300 then return fail('err_busy') end
        who.askedAt = now
        local res = fn(src, ...)
        return res.ok and view(src) or res
    end)
end

register('apply', function(src, job)
    if not atDesk(src) then return fail('err_desk') end
    return JC.apply(src, job)
end)
register('withdraw', JC.withdraw)
register('book', JC.book)
register('cancel', JC.cancel)
register('review', JC.review)

Callback.register('report', function(src)
    local who = JC.online[src]
    if not who then return fail('err_generic') end
    local reviews = MySQL.query.await('SELECT job, stars, comment, created FROM rsg_jobcentre_reviews WHERE citizenid = ? ORDER BY id DESC LIMIT 10', { who.cid }) or {}
    for _, r in ipairs(reviews) do r.job = JC.label(r.job) end
    local last, jobs = JC.lastReport, {}
    for _, job in ipairs(names) do
        local rows = {}
        for i, r in ipairs(last and last.jobs[job] or {}) do
            local me = r.cid == who.cid
            rows[i] = { name = r.name, rank = JC.rank(job, r.grade), score = r.score, minutes = r.minutes, outcome = r.outcome, me = me,
                rating = me and r.rating or nil, reviews = me and r.reviews or nil, excess = me and r.excess or nil }
        end
        if #rows > 0 then jobs[#jobs + 1] = { id = job, label = JC.label(job), rows = rows } end
    end
    return { ok = true, at = last and last.at or nil, jobs = jobs, reviews = reviews }
end)

local function staffOnly(name, fn)
    register(name, function(src, ...)
        if not admin(src) then
            JC.flag(src, 'staff action without permission')
            return fail('err_generic')
        end
        return fn(src, ...)
    end)
end

staffOnly('funding', function(src, job, percent)
    if type(job) ~= 'string' or not Config.Jobs[job] or math.type(percent) ~= 'integer' or percent < 0 or percent > Config.Funding.MaxPercent then return fail('err_generic') end
    JC.set('funding_' .. job, percent)
    JC.refreshSlots(job)
    JC.audit(src, 'jobcentre:funding', JC.label(job), ('%d%%, %d positions'):format(percent, JC.slots(job)))
    return { ok = true }
end)

staffOnly('toggle', function(src, job)
    if type(job) ~= 'string' or not Config.Jobs[job] then return fail('err_generic') end
    local open = not JC.open(job)
    JC.set('open_' .. job, open and 1 or 0)
    JC.audit(src, 'jobcentre:hiring', JC.label(job), open and 'open' or 'closed')
    return { ok = true }
end)

staffOnly('runReport', function(src)
    if not JC.runManual(GetPlayerName(src)) then return fail('err_report') end
    JC.audit(src, 'jobcentre:report', 'all jobs', 'run by hand')
    return { ok = true }
end)

exports('GetPositions', function(job)
    if not Config.Jobs[job] then return nil end
    return { staff = JC.count(job), slots = JC.slots(job), open = JC.open(job) }
end)
