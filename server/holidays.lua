-- Holidays are booked for the character, so they count for every job they hold.
local fail = JC.fail
JC.holidays = {} -- [citizenid] = { { id, start, days } }

function JC.loadHolidays()
    MySQL.query.await('DELETE FROM rsg_jobcentre_holidays WHERE start_day < ?', { Score.day(os.time()) - 90 })
    for _, r in ipairs(MySQL.query.await('SELECT id, citizenid, start_day, days FROM rsg_jobcentre_holidays ORDER BY start_day') or {}) do
        JC.holidays[r.citizenid] = JC.holidays[r.citizenid] or {}
        table.insert(JC.holidays[r.citizenid], { id = r.id, start = r.start_day, days = r.days })
    end
end

function JC.onHoliday(cid)
    local today = Score.day(os.time())
    for _, h in ipairs(JC.holidays[cid] or {}) do if today >= h.start and today < h.start + h.days then return true end end
    return false
end

local function employed(cid)
    for _, rows in pairs(JC.staff) do if rows[cid] then return true end end
    return false
end

-- ahead: days from today; days: how long.
function JC.book(src, ahead, days)
    local who, H = JC.online[src], Config.Holiday
    if not JC.ready or not who or math.type(ahead) ~= 'integer' or math.type(days) ~= 'integer' then return fail('err_generic') end
    if not employed(who.cid) then return fail('err_no_job') end
    if ahead < H.Notice or ahead > H.MaxAhead or days < 1 or days > H.MaxDays then return fail('err_dates') end
    local start = Score.day(os.time()) + ahead
    local list = JC.holidays[who.cid] or {}
    for _, h in ipairs(list) do if start < h.start + h.days and h.start < start + days then return fail('err_overlap') end end
    if who.booking then return fail('err_generic') end
    who.booking = true
    local id = MySQL.insert.await('INSERT INTO rsg_jobcentre_holidays (citizenid, start_day, days, created) VALUES (?, ?, ?, ?)', { who.cid, start, days, os.time() })
    who.booking = nil
    if not id then return fail('err_generic') end
    JC.holidays[who.cid] = JC.holidays[who.cid] or {}
    list = JC.holidays[who.cid]
    list[#list + 1] = { id = id, start = start, days = days }
    table.sort(list, function(a, b) return a.start < b.start end)
    JC.log(Config.LogHoliday, 'holiday', { src = src, title = 'Holiday booked', level = 'info', fields = {
        { name = 'From', value = os.date('!%Y-%m-%d', start * 86400) }, { name = 'Days', value = tostring(days) } } })
    return { ok = true }
end

-- A holiday that has begun is ended today; the days already taken still count.
function JC.cancel(src, id)
    local who = JC.online[src]
    local list = who and JC.holidays[who.cid] or {}
    local today = Score.day(os.time())
    for i, h in ipairs(list) do
        if h.id == id then
            if today >= h.start + h.days then return fail('err_generic') end
            if today < h.start then
                table.remove(list, i)
                MySQL.update('DELETE FROM rsg_jobcentre_holidays WHERE id = ?', { id })
            else
                h.days = today - h.start + 1
                MySQL.update('UPDATE rsg_jobcentre_holidays SET days = ? WHERE id = ?', { h.days, id })
            end
            return { ok = true }
        end
    end
    return fail('err_generic')
end
