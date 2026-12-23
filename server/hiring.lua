-- Applications: the applicant with the best reputation gets the free position.
local core, fail = JC.core, JC.fail
local fired = {} -- ['citizenid:job'] = when they were dismissed
JC.apps = {}     -- [job][citizenid] = { cid, at }
for job in pairs(Config.Jobs) do JC.apps[job] = {} end

function JC.loadApps()
    MySQL.query.await('DELETE FROM rsg_jobcentre_applications WHERE created < ?', { os.time() - Config.Hiring.KeepDays * 86400 })
    for _, r in ipairs(MySQL.query.await('SELECT citizenid, job, created FROM rsg_jobcentre_applications') or {}) do
        if JC.apps[r.job] then JC.apps[r.job][r.citizenid] = { cid = r.citizenid, at = r.created } end
    end
    for _, r in ipairs(MySQL.query.await("SELECT citizenid, job, MAX(created) AS latest FROM rsg_jobcentre_reports WHERE outcome = 'fired' AND created > ? GROUP BY citizenid, job",
        { os.time() - Config.Hiring.FiredDays * 86400 }) or {}) do
        fired[r.citizenid .. ':' .. r.job] = tonumber(r.latest)
    end
end

function JC.markFired(cid, job) fired[cid .. ':' .. job] = os.time() end

function JC.dropApp(job, cid)
    JC.apps[job][cid] = nil
    MySQL.update('DELETE FROM rsg_jobcentre_applications WHERE citizenid = ? AND job = ?', { cid, job })
end

-- Points and level of an online player. Without rsg-reputation everybody is at 0.
function JC.reputation(src)
    if GetResourceState('rsg-reputation') ~= 'started' then return 0, 0 end
    local ok, points, level = pcall(function()
        local r = exports['rsg-reputation']
        return r:Get(src, Config.Hiring.Track), r:GetLevel(src, Config.Hiring.Track)
    end)
    return ok and tonumber(points) or 0, ok and tonumber(level) or 0
end

-- Why this player cannot get the job, or nil. Used when they apply and again when they are chosen.
local function refusal(src, who, job)
    local def = Config.Jobs[job]
    if core:HasJob(src, job) then return 'err_held' end
    if core:JobLimitReached(src, job) then return 'err_limit' end
    local _, level = JC.reputation(src)
    if level < def.level then return 'err_reputation', def.level end
    local at = fired[who.cid .. ':' .. job]
    local wait = at and at + Config.Hiring.FiredDays * 86400 - os.time() or 0
    if wait > 0 then return 'err_fired', math.ceil(wait / 86400) end
    if who.license ~= '' then
        for _, row in pairs(JC.staff[job]) do if row.license == who.license then return 'err_character' end end
    end
end

function JC.apply(src, job)
    local who = JC.online[src]
    if not JC.ready or not who or type(job) ~= 'string' or not Config.Jobs[job] or core:IsDead(src) ~= false then return fail('err_generic') end
    if not JC.open(job) then return fail('err_closed') end
    if JC.apps[job][who.cid] then return fail('err_applied') end
    local err, arg = refusal(src, who, job)
    if err then return fail(err, arg) end
    local mine = 0
    for _, list in pairs(JC.apps) do if list[who.cid] then mine = mine + 1 end end
    if mine >= Config.Hiring.MaxApplications then return fail('err_applications', Config.Hiring.MaxApplications) end
    local now = os.time()
    JC.apps[job][who.cid] = { cid = who.cid, at = now }
    MySQL.update('INSERT INTO rsg_jobcentre_applications (citizenid, job, created) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE created = VALUES(created)', { who.cid, job, now })
    JC.log(Config.LogApply, 'apply', { src = src, title = 'Applied for a job', level = 'info', fields = { { name = 'Job', value = JC.label(job) } } })
    if JC.count(job) < JC.slots(job) then JC.notify(src, 'applied', 'success', JC.label(job), Config.Hiring.DecideMinutes)
    else JC.notify(src, 'applied_full', 'info', JC.label(job)) end
    return { ok = true }
end

function JC.withdraw(src, job)
    local who = JC.online[src]
    if not who or type(job) ~= 'string' or not JC.apps[job] or not JC.apps[job][who.cid] then return fail('err_generic') end
    JC.dropApp(job, who.cid)
    return { ok = true }
end

-- For the jobs (rsg-core shared/employment.lua). The job has checked where the player stands. True: dealt with.
exports('Apply', function(src, job)
    src = tonumber(src)
    if not JC.ready or not src or not Config.Jobs[job] then return false end
    local res = JC.apply(src, job)
    if not res.ok then JC.notify(src, res.err, 'warn', table.unpack(res.args or {})) end
    return true
end)

local function hire(src, who, job)
    JC.addRow(job, who, 0)
    local now = core:GetJob(src)
    local busy = type(now) == 'table' and now.name ~= 'unemployed'
    local ok
    if busy then ok = core:AddJob(src, job, 0) else ok = core:SetJob(src, job, 0) end
    if not ok then JC.dropRow(job, who.cid) return false end
    JC.notify(src, busy and 'hired_switch' or 'hired', 'success', JC.rank(job, 0), JC.label(job))
    JC.log(Config.LogHire, 'hire', { src = src, title = 'Hired through the job centre', level = 'info', fields = {
        { name = 'Job', value = JC.label(job) }, { name = 'Positions', value = ('%d/%d'):format(JC.count(job), JC.slots(job)) } } })
    return true
end

-- Fills the free positions of one job. Only people who are online can be hired; the others keep their place on the list.
function JC.fill(job)
    if not JC.open(job) then return end
    local now, list, due = os.time(), {}, false
    for cid, app in pairs(JC.apps[job]) do
        local src = JC.srcOf[cid]
        if now - app.at > Config.Hiring.KeepDays * 86400 then
            JC.dropApp(job, cid)
        elseif src then
            list[#list + 1] = { src = src, who = JC.online[src], at = app.at, points = (JC.reputation(src)) }
            if now - app.at >= Config.Hiring.DecideMinutes * 60 then due = true end
        end
    end
    if not due then return end
    table.sort(list, function(a, b)
        if a.points ~= b.points then return a.points > b.points end
        if a.at ~= b.at then return a.at < b.at end
        return a.who.cid < b.who.cid
    end)
    for _, a in ipairs(list) do
        if JC.count(job) >= JC.slots(job) then break end
        local err, arg = refusal(a.src, a.who, job)
        JC.dropApp(job, a.who.cid)
        if err then
            JC.notify(a.src, 'refused', 'warn', JC.label(job))
            JC.notify(a.src, err, 'warn', arg)
        else
            hire(a.src, a.who, job)
        end
    end
end

CreateThread(function()
    while true do
        Wait(30000)
        if JC.ready then for job in pairs(Config.Jobs) do JC.fill(job) end end
    end
end)
