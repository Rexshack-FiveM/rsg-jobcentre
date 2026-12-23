-- The staff list: who holds which job, their time and work this week. It is kept in memory and written to the database,
-- so every decision is made at once and nobody can slip in between.
JC = {
    core = exports['rsg-core'],
    ready = false,
    online = {},   -- [src] = { cid, name, license, ... }; cleared on logout because server IDs are reused
    srcOf = {},    -- [citizenid] = src
    staff = {},    -- [job][citizenid] = row
    leaving = {},  -- [citizenid] = { [job] = 'fired' | 'cut' }: dismissed while offline, told at the next login
    settings = {}, -- [name] = text
}
local core = JC.core
for job in pairs(Config.Jobs) do JC.staff[job] = {} end

function JC.fail(err, ...) return { ok = false, err = err, args = select('#', ...) > 0 and { ... } or nil } end

function JC.notify(src, key, kind, ...)
    if src then core:Notify(src, { description = L(key, ...), type = kind or 'info', icon = 'briefcase' }) end
end

function JC.log(on, event, data) if on then core:Log('jobcentre', event, data) end end
function JC.flag(src, details)
    if GetResourceState('rsg-anticheat') == 'started' then exports['rsg-anticheat']:Flag(src, 'jobcentre', details, 1) end
end

local jobs -- never changes while the server runs
local function definition(job)
    jobs = jobs or core:GetJobs()
    return jobs[job]
end
function JC.label(job)
    local def = definition(job)
    return def and def.label or job
end
function JC.rank(job, grade)
    local def = definition(job)
    return def and def.grades and (def.grades[grade] or def.grades[tostring(grade)]) or tostring(grade)
end

function JC.count(job)
    local n = 0
    for _ in pairs(JC.staff[job]) do n = n + 1 end
    return n
end

---------------------------------------------------------------- settings
function JC.set(name, value)
    JC.settings[name] = tostring(value)
    MySQL.update('INSERT INTO rsg_jobcentre_settings (name, value) VALUES (?, ?) ON DUPLICATE KEY UPDATE value = VALUES(value)', { name, tostring(value) })
end
function JC.number(name, default) return tonumber(JC.settings[name]) or default end
function JC.open(job) return JC.settings['open_' .. job] ~= '0' end
function JC.funding(job) return JC.number('funding_' .. job, 100) end
function JC.slots(job) return math.tointeger(JC.number('slots_' .. job, Config.Jobs[job].base)) or Config.Jobs[job].base end

-- Works out the positions of every job from the treasury and the job's funding percentage.
function JC.refreshSlots(only)
    local treasury = Economy.Active() and Economy.Treasury() or nil
    for job, def in pairs(Config.Jobs) do
        if not only or only == job then
            local n = Score.slots(def, treasury, JC.funding(job))
            if JC.settings['slots_' .. job] ~= tostring(n) then JC.set('slots_' .. job, n) end
        end
    end
end

---------------------------------------------------------------- staff rows
function JC.save(row)
    MySQL.update([[INSERT INTO rsg_jobcentre_staff (citizenid, job, grade, name, license, hired, minutes, units, rev_sum, rev_n, pending) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, '')
        ON DUPLICATE KEY UPDATE grade = VALUES(grade), name = VALUES(name), license = VALUES(license), hired = VALUES(hired), minutes = VALUES(minutes),
        units = VALUES(units), rev_sum = VALUES(rev_sum), rev_n = VALUES(rev_n), pending = '']],
        { row.cid, row.job, row.grade, row.name, row.license, row.hired, row.minutes, row.units, row.revSum, row.revN })
    row.dirty = nil
end

function JC.addRow(job, who, grade)
    local row = { cid = who.cid, job = job, grade = grade, name = who.name, license = who.license, hired = os.time(), minutes = 0, units = 0, revSum = 0, revN = 0 }
    JC.staff[job][who.cid] = row
    JC.save(row)
    return row
end

function JC.dropRow(job, cid)
    JC.staff[job][cid] = nil
    MySQL.update('DELETE FROM rsg_jobcentre_staff WHERE citizenid = ? AND job = ?', { cid, job })
end

-- Dismisses somebody, online or not. how: 'fired' or 'cut'.
function JC.dismiss(row, how)
    local src = JC.srcOf[row.cid]
    if src then
        JC.dropRow(row.job, row.cid) -- first, so that the job change below is not taken for a resignation
        core:RemoveJob(src, row.job)
        JC.notify(src, how == 'cut' and 'you_cut' or 'you_fired', 'warn', JC.label(row.job))
    else
        JC.staff[row.job][row.cid] = nil
        JC.leaving[row.cid] = JC.leaving[row.cid] or {}
        JC.leaving[row.cid][row.job] = how
        MySQL.update('UPDATE rsg_jobcentre_staff SET pending = ? WHERE citizenid = ? AND job = ?', { how, row.cid, row.job })
    end
end

-- The framework is right about who holds a job: staff commands, the police tablet and /jobs change it too.
-- Called after a login (with how the week went while they were away) and after every change.
local function reconcile(src)
    local who = JC.online[src]
    if not who or not JC.ready or who.arriving then return end
    local held = {}
    for _, j in ipairs(core:GetPlayerJobs(src) or {}) do held[j.name] = tonumber(j.grade) or 0 end
    for job in pairs(Config.Jobs) do
        local row, grade = JC.staff[job][who.cid], held[job]
        if grade and not row then
            JC.addRow(job, who, grade)
            if JC.apps[job][who.cid] then JC.dropApp(job, who.cid) end
        elseif row and not grade then
            JC.dropRow(job, who.cid)
        elseif row and row.grade ~= grade then
            row.grade = grade
            JC.save(row)
        end
    end
end
AddEventHandler('rsg-core:server:heldJobsChanged', reconcile)

---------------------------------------------------------------- login and logout
local function arrive(src, d)
    if not d or not d.citizenid then return end
    local ci = d.charinfo or {}
    local name = ((ci.firstname or '') .. ' ' .. (ci.lastname or '')):gsub('^%s+', ''):sub(1, 60)
    if name == '' then name = (GetPlayerName(src) or '?'):sub(1, 60) end
    local who = { cid = d.citizenid, name = name, license = GetPlayerIdentifierByType(src, 'license2') or GetPlayerIdentifierByType(src, 'license') or '', movedAt = os.time() }
    JC.online[src], JC.srcOf[who.cid] = who, src
    if not JC.ready then return end

    who.arriving = true -- the changes below must not be compared with the staff list one by one
    local leaving = JC.leaving[who.cid]
    JC.leaving[who.cid] = nil
    for job, how in pairs(leaving or {}) do
        MySQL.update('DELETE FROM rsg_jobcentre_staff WHERE citizenid = ? AND job = ? AND pending <> ?', { who.cid, job, '' })
        core:RemoveJob(src, job)
        JC.notify(src, how == 'cut' and 'you_cut' or 'you_fired', 'warn', JC.label(job))
    end
    -- A promotion while they were away: the row has the new grade, the character still the old one.
    local held = {}
    for _, j in ipairs(core:GetPlayerJobs(src) or {}) do held[j.name] = tonumber(j.grade) or 0 end
    for job in pairs(Config.Jobs) do
        local row = JC.staff[job][who.cid]
        if row then
            row.name, row.license = who.name, who.license
            if held[job] and row.grade > held[job] and JC.settings[('raise_%s_%s'):format(job, who.cid)] then
                core:AddJob(src, job, row.grade)
                JC.notify(src, 'you_promoted', 'success', JC.rank(job, row.grade), JC.label(job))
            end
        end
        JC.clearRaise(job, who.cid)
    end
    who.arriving = nil
    reconcile(src)
end

-- Remembers that a promotion still has to be given at the next login.
function JC.markRaise(job, cid) JC.set(('raise_%s_%s'):format(job, cid), 1) end
function JC.clearRaise(job, cid)
    local name = ('raise_%s_%s'):format(job, cid)
    if not JC.settings[name] then return end
    JC.settings[name] = nil
    MySQL.update('DELETE FROM rsg_jobcentre_settings WHERE name = ?', { name })
end

local function leave(src)
    local who = JC.online[src]
    if not who then return end
    JC.online[src] = nil
    if JC.srcOf[who.cid] == src then JC.srcOf[who.cid] = nil end
    for job in pairs(Config.Jobs) do
        local row = JC.staff[job][who.cid]
        if row and row.dirty then JC.save(row) end
    end
end

AddEventHandler('rsg-core:server:playerLoaded', arrive)
AddEventHandler('rsg-core:server:playerUnloaded', leave)
AddEventHandler('playerDropped', function() leave(source) end)

AddEventHandler('rsg-core:server:characterDeleted', function(cid)
    JC.leaving[cid] = nil
    for job in pairs(Config.Jobs) do
        JC.staff[job][cid] = nil
        JC.apps[job][cid] = nil
        JC.clearRaise(job, cid)
    end
    JC.holidays[cid] = nil
    for _, name in ipairs({ 'staff', 'applications', 'holidays', 'reviews', 'reports' }) do
        MySQL.update(('DELETE FROM rsg_jobcentre_%s WHERE citizenid = ?'):format(name), { cid })
    end
end)

---------------------------------------------------------------- time and work
-- The job the player is at work in right now, or nil.
function JC.atWork(src)
    local job = core:GetJob(src)
    local def = type(job) == 'table' and Config.Jobs[job.name]
    if not def or GetResourceState(def.resource) ~= 'started' then return end
    local ok, on = pcall(function() return exports[def.resource][def.duty](nil, src) end)
    return ok and on == true and job.name or nil
end

exports('Work', function(src, job, points)
    local who = JC.online[tonumber(src)]
    local row = who and JC.staff[job] and JC.staff[job][who.cid]
    if not row then return false end
    row.units = row.units + math.max(1, math.min(50, math.floor(tonumber(points) or 1)))
    row.dirty, who.movedAt = true, os.time()
    return true
end)

CreateThread(function()
    while true do
        Wait(60000)
        if JC.ready then
            local now = os.time()
            for src, who in pairs(JC.online) do
                local ped = GetPlayerPed(src)
                if ped and ped ~= 0 then
                    local pos = GetEntityCoords(ped)
                    if not who.pos or #(pos - who.pos) > 5.0 then who.pos, who.movedAt = pos, now end
                end
                who.job = JC.atWork(src)
                local row = who.job and JC.staff[who.job][who.cid]
                if row and now - who.movedAt < Config.AfkMinutes * 60 then
                    row.minutes = row.minutes + 1
                    row.dirty = true
                end
                for job in pairs(Config.Jobs) do
                    local r = JC.staff[job][who.cid]
                    if r and r.dirty then JC.save(r) end
                end
            end
        end
    end
end)

---------------------------------------------------------------- start
local function runSql()
    local raw = LoadResourceFile(GetCurrentResourceName(), 'sql/rsg-jobcentre.sql') or ''
    for statement in raw:gmatch('[^;]+') do
        if statement:find('%S') then MySQL.query.await(statement) end
    end
end

-- The first start on a server that already has workers: everybody who holds a job keeps it.
local function import()
    for _, r in ipairs(MySQL.query.await('SELECT citizenid, license, data FROM rsg_characters') or {}) do
        local ok, d = pcall(json.decode, r.data)
        for job, grade in pairs(ok and type(d) == 'table' and type(d.jobs) == 'table' and d.jobs or {}) do
            local g = math.tointeger(tonumber(grade))
            if Config.Jobs[job] and g and not JC.staff[job][r.citizenid] then
                local ci = d.charinfo or {}
                JC.addRow(job, { cid = r.citizenid, name = ((ci.firstname or '') .. ' ' .. (ci.lastname or '')):sub(1, 60), license = r.license }, g)
            end
        end
    end
    JC.set('imported', 1)
end

MySQL.ready(function()
    if Config.AutoDatabase then runSql() end
    for _, r in ipairs(MySQL.query.await('SELECT name, value FROM rsg_jobcentre_settings') or {}) do JC.settings[r.name] = r.value end
    for _, r in ipairs(MySQL.query.await('SELECT * FROM rsg_jobcentre_staff') or {}) do
        if Config.Jobs[r.job] then
            if r.pending ~= '' then
                JC.leaving[r.citizenid] = JC.leaving[r.citizenid] or {}
                JC.leaving[r.citizenid][r.job] = r.pending
            else
                JC.staff[r.job][r.citizenid] = { cid = r.citizenid, job = r.job, grade = r.grade, name = r.name, license = r.license, hired = r.hired,
                    minutes = r.minutes, units = r.units, revSum = r.rev_sum, revN = r.rev_n }
            end
        end
    end
    JC.loadApps()
    JC.loadHolidays()
    JC.loadReviews()
    JC.loadReport()
    if not JC.settings.imported then import() end
    JC.ready = true
    for _, id in ipairs(GetPlayers()) do
        local src = tonumber(id)
        local d = src and core:GetPlayerData(src)
        if d then arrive(src, d) end
    end
    Wait(30000) -- rsg-economy needs a moment to load the treasury
    for job in pairs(Config.Jobs) do
        if not JC.settings['slots_' .. job] then JC.refreshSlots(job) end
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for _, rows in pairs(JC.staff) do for _, row in pairs(rows) do if row.dirty then JC.save(row) end end end
end)
