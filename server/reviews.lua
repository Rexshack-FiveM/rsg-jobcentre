-- Public reviews: anybody who met a worker on duty can leave 1 to 5 stars. The server notes who met whom.
local fail = JC.fail
local met = {}    -- [visitor citizenid] = { ['worker:job'] = { id, cid, job, name, license, n, at } }
local recent = {} -- ['reviewer:worker'] = when
local nextId = 0

function JC.loadReviews()
    for _, r in ipairs(MySQL.query.await('SELECT reviewer, citizenid, MAX(created) AS latest FROM rsg_jobcentre_reviews WHERE created > ? GROUP BY reviewer, citizenid',
        { os.time() - Config.Reviews.Days * 86400 }) or {}) do
        recent[r.reviewer .. ':' .. r.citizenid] = tonumber(r.latest)
    end
end

CreateThread(function()
    local C = Config.Reviews
    while true do
        Wait(C.Seconds * 1000)
        local now, places = os.time(), nil
        for src, worker in pairs(JC.online) do
            if JC.ready and worker.job and JC.staff[worker.job][worker.cid] then
                if not places then
                    places = {}
                    for id in pairs(JC.online) do
                        local ped = GetPlayerPed(id)
                        if ped and ped ~= 0 then places[id] = { pos = GetEntityCoords(ped), bucket = GetPlayerRoutingBucket(id) } end
                    end
                end
                local a = places[src]
                for id, b in pairs(places) do
                    if a and id ~= src and a.bucket == b.bucket and #(a.pos - b.pos) <= C.Distance then
                        local cid = JC.online[id].cid
                        met[cid] = met[cid] or {}
                        local key = worker.cid .. ':' .. worker.job
                        local m = met[cid][key]
                        if not m or now - m.at > C.Minutes * 60 then
                            nextId = nextId + 1
                            m = { id = nextId, cid = worker.cid, job = worker.job, name = worker.name, license = worker.license, n = 0 }
                            met[cid][key] = m
                        end
                        m.n, m.at = m.n + 1, now
                    end
                end
            end
        end
    end
end)

CreateThread(function()
    while true do
        Wait(600000)
        local now = os.time()
        for cid, list in pairs(met) do
            for key, m in pairs(list) do if now - m.at > Config.Reviews.Minutes * 60 then list[key] = nil end end
            if not next(list) then met[cid] = nil end
        end
        for key, at in pairs(recent) do if now - at > Config.Reviews.Days * 86400 then recent[key] = nil end end
    end
end)

local function mayReview(who, m)
    local C, now = Config.Reviews, os.time()
    if m.n < 2 or now - m.at > C.Minutes * 60 or not JC.staff[m.job][m.cid] then return false end
    if JC.staff[m.job][who.cid] then return false end -- colleagues are rivals for the same promotion
    if m.license ~= '' and m.license == who.license then return false end
    local at = recent[who.cid .. ':' .. m.cid]
    return not at or now - at > C.Days * 86400
end

function JC.reviewable(who)
    local out = {}
    for _, m in pairs(met[who.cid] or {}) do
        if mayReview(who, m) then out[#out + 1] = { id = m.id, name = m.name, job = JC.label(m.job), at = m.at } end
    end
    table.sort(out, function(a, b) if a.at ~= b.at then return a.at > b.at end return a.id < b.id end)
    return out
end

function JC.review(src, id, stars, text)
    local who = JC.online[src]
    if not JC.ready or not who or math.type(stars) ~= 'integer' or stars < 1 or stars > 5 then return fail('err_generic') end
    local found
    for _, m in pairs(met[who.cid] or {}) do if m.id == id then found = m end end
    if not found or not mayReview(who, found) then return fail('err_review') end
    text = type(text) == 'string' and text:gsub('%c', ' '):gsub('^%s+', ''):gsub('%s+$', '') or ''
    local cut = utf8.len(text) and utf8.offset(text, Config.Reviews.MaxText + 1)
    if not utf8.len(text) then text = '' elseif cut then text = text:sub(1, cut - 1) end
    local now, row = os.time(), JC.staff[found.job][found.cid]
    recent[who.cid .. ':' .. found.cid] = now
    row.revSum, row.revN = row.revSum + stars, row.revN + 1
    JC.save(row)
    MySQL.insert('INSERT INTO rsg_jobcentre_reviews (citizenid, job, reviewer, stars, comment, created) VALUES (?, ?, ?, ?, ?, ?)', { found.cid, found.job, who.cid, stars, text, now })
    JC.notify(JC.srcOf[found.cid], 'you_reviewed', 'info', stars)
    JC.log(Config.LogReviews, 'review', { src = src, target = JC.srcOf[found.cid], title = 'Worker reviewed', level = 'info', text = text ~= '' and text or nil, fields = {
        { name = 'Worker', value = found.name }, { name = 'Job', value = JC.label(found.job) }, { name = 'Stars', value = tostring(stars) } } })
    return { ok = true }
end
