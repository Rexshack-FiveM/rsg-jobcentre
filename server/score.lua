-- The sums behind the weekly report. No natives and no database here, so it can be tested on its own.
Score = {}

-- Day number of a moment (1 January 1970 is 0), by the calendar of the server's own time zone.
function Score.day(time)
    local t = os.date('*t', time)
    local y, m = t.month <= 2 and t.year - 1 or t.year, (t.month + 9) % 12 -- years that begin in March, so a leap day comes last
    return y * 365 + y // 4 - y // 100 + y // 400 + (m * 306 + 5) // 10 + t.day - 1 - 719468
end

-- The next weekly moment after `from`.
function Score.nextReport(from, wday, hour)
    local t = os.date('*t', from)
    local add = (wday - t.wday) % 7
    local at = os.time({ year = t.year, month = t.month, day = t.day + add, hour = hour })
    if at <= from then at = os.time({ year = t.year, month = t.month, day = t.day + add + 7, hour = hour }) end
    return at
end

-- Holiday days between two days (both included), split into free days and days above the allowance.
-- holidays: list of { start = day, days = n } that do not overlap.
function Score.holiday(holidays, from, to, allowance)
    local off = {}
    for _, h in ipairs(holidays or {}) do for d = h.start, h.start + h.days - 1 do off[d] = true end end
    local free, excess = 0, 0
    for d = from, to do
        if off[d] then
            local used = 0
            for back = d - 27, d do if off[back] then used = used + 1 end end
            if used > allowance then excess = excess + 1 else free = free + 1 end
        end
    end
    return free, excess
end

function Score.slots(def, treasury, percent)
    local ratio = treasury and treasury / Config.Funding.NormalTreasury or 1.0
    local n = math.floor(def.base * ratio * (percent or 100) / 100 + 0.5)
    return math.tointeger(math.max(def.min, math.min(def.max, n)))
end

local function clamp01(n) return math.max(0.0, math.min(1.0, n)) end

-- people: list of { minutes, units, revSum, revN, hired, free, excess, days } of one job; days: days of the period they were employed.
-- Adds score (0-100), target, rating and the parts to each of them, and sorts the list: best first.
function Score.evaluate(people)
    local R, best = Config.Report, 0
    for _, p in ipairs(people) do
        -- Work per hour. The extra hour keeps five lucky minutes from beating a week of steady work.
        p.rate = p.units / (p.minutes / 60 + 1)
        best = math.max(best, p.rate)
    end
    for _, p in ipairs(people) do
        p.target = math.floor(R.TargetMinutes * math.max(0, math.min(7, p.days) - p.free) / 7 + 0.5)
        p.work = best > 0 and p.rate / best or 0.0
        p.time = p.target > 0 and clamp01(p.minutes / p.target) or 1.0
        p.rating = (3 * Config.Reviews.Prior + p.revSum) / math.max(1, Config.Reviews.Prior + p.revN)
        p.opinion = clamp01((p.rating - 1) / 4)
        local score = p.work * R.Weights.work + p.time * R.Weights.time + p.opinion * R.Weights.reviews - p.excess * Config.Holiday.ExcessPoints
        p.score = math.floor(math.max(0, math.min(100, score)) + 0.5)
    end
    table.sort(people, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        if a.minutes ~= b.minutes then return a.minutes > b.minutes end
        if a.units ~= b.units then return a.units > b.units end
        if a.hired ~= b.hired then return a.hired < b.hired end
        return a.cid < b.cid
    end)
    return people
end

-- Decides the week for one job. people: the result of evaluate. Sets outcome on each: 'fired', 'cut', 'promoted', 'new', 'holiday' or 'kept'.
function Score.decide(people, def, slots)
    local R = Config.Report
    for _, p in ipairs(people) do
        p.outcome = p.fresh and 'new' or p.free >= Config.Holiday.ProtectDays and 'holiday' or 'kept'
    end
    local left = #people
    local function lowest()
        for i = #people, 2, -1 do -- never the best performer
            local p = people[i]
            if p.outcome == 'kept' and p.grade <= def.maxGrade then return p end
        end
    end
    if left >= math.max(2, R.MinStaff) then
        local p = lowest()
        if p then p.outcome, left = 'fired', left - 1 end
        for _ = 1, R.ExtraCuts do
            if left <= slots then break end
            p = lowest()
            if not p then break end
            p.outcome, left = 'cut', left - 1
        end
    end
    for _, p in ipairs(people) do
        -- The best performer who can still rise.
        if p.outcome == 'kept' and p.grade < def.maxGrade and p.minutes > 0 and p.score >= R.MinPromote then
            p.outcome = 'promoted'
            break
        end
    end
    return people
end
