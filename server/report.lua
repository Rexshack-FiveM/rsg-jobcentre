-- The weekly job report: one person dismissed, one promoted, and the number of positions follows the funding.
local core = JC.core
local lastManual = 0
JC.lastReport = nil -- { at, jobs = { [job] = { rows } } }

function JC.weekStart() return JC.number('week_start', os.time()) end

function JC.loadReport()
    local now = os.time()
    if not JC.settings.week_start then JC.set('week_start', now) end
    if not JC.settings.next_report then JC.set('next_report', Score.nextReport(now, Config.Report.Day, Config.Report.Hour)) end
    local at = tonumber(MySQL.scalar.await('SELECT MAX(created) FROM rsg_jobcentre_reports'))
    if not at then return end
    JC.lastReport = { at = at, jobs = {} }
    for _, r in ipairs(MySQL.query.await('SELECT job, citizenid, name, grade, minutes, units, reviews, rating, excess, score, outcome FROM rsg_jobcentre_reports WHERE created = ? ORDER BY id', { at }) or {}) do
        local list = JC.lastReport.jobs[r.job] or {}
        JC.lastReport.jobs[r.job] = list
        list[#list + 1] = { cid = r.citizenid, name = r.name, grade = r.grade, minutes = r.minutes, units = r.units, reviews = r.reviews, rating = tonumber(r.rating) or 3,
            excess = r.excess, score = r.score, outcome = r.outcome }
    end
end

-- How everybody in a job stands at this moment, best first.
function JC.standings(job, now)
    local today, from = Score.day(now), Score.day(JC.weekStart())
    local people = {}
    for cid, row in pairs(JC.staff[job]) do
        local first = math.max(from + 1, Score.day(row.hired))
        if first > today then first = today end
        local free, excess = Score.holiday(JC.holidays[cid], first, today, Config.Holiday.Allowance)
        people[#people + 1] = { cid = cid, row = row, name = row.name, grade = row.grade, minutes = row.minutes, units = row.units, revSum = row.revSum, revN = row.revN,
            hired = row.hired, free = free, excess = excess, days = today - first + 1, fresh = now - row.hired < Config.Report.NewDays * 86400 }
    end
    return Score.evaluate(people)
end

function JC.runReport(by)
    if not JC.ready then return false end
    local now = os.time()
    JC.set('next_report', Score.nextReport(now, Config.Report.Day, Config.Report.Hour)) -- first, so a crash cannot run the same week twice
    JC.refreshSlots()
    local report = { at = now, jobs = {} }
    for job, def in pairs(Config.Jobs) do
        local slots, before = JC.slots(job), JC.count(job)
        local people = Score.decide(JC.standings(job, now), def, slots)
        local list, lines = {}, {}
        for _, p in ipairs(people) do
            list[#list + 1] = { cid = p.cid, name = p.name, grade = p.grade, minutes = p.minutes, units = p.units, reviews = p.revN, rating = p.rating, excess = p.excess, score = p.score, outcome = p.outcome }
            MySQL.insert('INSERT INTO rsg_jobcentre_reports (created, job, citizenid, name, grade, minutes, units, reviews, rating, excess, score, outcome) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                { now, job, p.cid, p.name, p.grade, p.minutes, p.units, p.revN, p.rating, p.excess, p.score, p.outcome })
            local row, src = p.row, JC.srcOf[p.cid]
            row.minutes, row.units, row.revSum, row.revN = 0, 0, 0, 0
            if p.outcome == 'fired' or p.outcome == 'cut' then
                if p.outcome == 'fired' then JC.markFired(p.cid, job) end
                JC.dismiss(row, p.outcome)
            else
                if p.outcome == 'promoted' then
                    row.grade = row.grade + 1
                    if src then
                        core:AddJob(src, job, row.grade)
                        JC.notify(src, 'you_promoted', 'success', JC.rank(job, row.grade), JC.label(job))
                    else
                        JC.markRaise(job, p.cid)
                    end
                elseif src then
                    JC.notify(src, 'you_kept', 'info', JC.label(job), p.score)
                end
                JC.save(row)
            end
            if p.outcome ~= 'kept' then lines[#lines + 1] = ('%s: %s (%d)'):format(p.outcome, p.name, p.score) end
        end
        report.jobs[job] = list
        if before > 0 then
            JC.log(Config.LogReport, 'report', { title = 'Weekly job report: ' .. JC.label(job), level = 'info', text = #lines > 0 and table.concat(lines, '\n') or nil, fields = {
                { name = 'Staff', value = ('%d (was %d)'):format(JC.count(job), before) }, { name = 'Positions', value = tostring(slots) }, { name = 'Run by', value = by or 'schedule' } } })
        end
    end
    JC.lastReport = report
    JC.set('week_start', now)
    core:NotifyAll({ description = L('report_out'), type = 'info', icon = 'briefcase' })
    return true
end

-- For staff: at most one every 10 minutes, because it dismisses people.
function JC.runManual(by)
    local now = os.time()
    if now - lastManual < 600 then return false end
    lastManual = now
    return JC.runReport(by)
end

CreateThread(function()
    Wait(120000) -- a report missed while the server was down comes after everything has started
    while true do
        if JC.ready and os.time() >= JC.number('next_report', math.huge) then JC.runReport() end
        Wait(30000)
    end
end)

function JC.audit(src, action, target, details)
    local name = src == 0 and 'console' or (GetPlayerName(src) or '?')
    if GetResourceState('rsg-admin') == 'started' then
        MySQL.insert('INSERT INTO rsg_admin_logs (admin, license, action, target, details, created) VALUES (?, ?, ?, ?, ?, ?)',
            { name, src == 0 and 'console' or (GetPlayerIdentifierByType(src, 'license2') or GetPlayerIdentifierByType(src, 'license') or ''), action, target, details, os.time() })
    end
    core:Log('jobcentre', 'admin', { src = src > 0 and src or nil, title = 'Admin action: ' .. action, level = 'admin', fields = { { name = 'Target', value = target }, { name = 'Details', value = details } } })
    return name
end

-- /jobreport now: the weekly report at once.
RegisterCommand('jobreport', function(src, args)
    if src ~= 0 and not IsPlayerAceAllowed(src, Config.Ace) then return end
    local text
    if args[1] ~= 'now' then text = L('report_usage')
    elseif JC.runManual(src == 0 and 'console' or GetPlayerName(src)) then
        JC.audit(src, 'jobcentre:report', 'all jobs', 'run by hand')
        text = L('report_done')
    else text = L('err_report') end
    if src == 0 then print('[rsg-jobcentre] ' .. text) else core:Notify(src, text, 'info') end
end, false)
