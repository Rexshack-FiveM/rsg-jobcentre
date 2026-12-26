Config = {}

Config.AutoDatabase = true -- false: import sql/rsg-jobcentre.sql yourself
Config.Ace = 'rsg.admin'   -- permission for the Staff tab and /jobreport

-- The job centre desk. Applications are sent here or at the workplace itself.
Config.Desk = { coords = vector3(-265.0, -963.6, 31.2), distance = 3.0 }
Config.UseTarget = true    -- rsg-target at the desk; without it a marker and the E key are used
Config.Command = 'jobcentre' -- opens the page anywhere (applying still needs the desk); false for none
Config.Blip = { sprite = 407, colour = 3, scale = 0.8 } -- false for none

-- The jobs that are handled here. Names are the ones in rsg-core Config.Jobs.
-- resource, duty: the resource and its server export that says whether a player is at work.
-- base: positions with normal funding. min, max: never fewer or more than this.
-- level: citizen level (rsg-reputation) needed to apply. The applicant with the most points gets the position.
-- maxGrade: highest grade a weekly promotion can give. Anybody above it was appointed by staff and is never dismissed here.
Config.Jobs = {
    taxi      = { resource = 'rsg-taxi',     duty = 'IsOnShift', base = 6, min = 2, max = 12, level = 0, maxGrade = 2 },
    pizza     = { resource = 'rsg-pizza',    duty = 'IsOnShift', base = 6, min = 2, max = 12, level = 0, maxGrade = 2 },
    newspaper = { resource = 'rsg-newspaper', duty = 'IsOnShift', base = 10, min = 4, max = 20, level = 0, maxGrade = 2 }, -- easy jobs to start with, so more positions
    forklift  = { resource = 'rsg-forklift', duty = 'IsOnShift', base = 10, min = 4, max = 20, level = 0, maxGrade = 2 },
    armouredvan = { resource = 'rsg-armouredvan', duty = 'IsOnShift', base = 6, min = 2, max = 12, level = 0, maxGrade = 2 },
    medcourier = { resource = 'rsg-medcourier', duty = 'IsOnShift', base = 6, min = 2, max = 12, level = 0, maxGrade = 2 },
    tow       = { resource = 'rsg-tow',      duty = 'IsOnShift', base = 5, min = 2, max = 10, level = 0, maxGrade = 2 },
    salvage   = { resource = 'rsg-salvage',  duty = 'IsOnShift', base = 5, min = 2, max = 10, level = 0, maxGrade = 2 },
    garbage   = { resource = 'rsg-garbage',  duty = 'IsOnRound', base = 8, min = 2, max = 16, level = 0, maxGrade = 2 },
    mechanic  = { resource = 'rsg-mechanic', duty = 'IsOnDuty',  base = 4, min = 2, max = 8,  level = 0, maxGrade = 2 },
    realestate = { resource = 'rsg-realestate', duty = 'IsOnDuty', base = 5, min = 2, max = 10, level = 0, maxGrade = 2 },
    ambulance = { resource = 'rsg-medic',    duty = 'IsOnDuty',  base = 5, min = 2, max = 10, level = 1, maxGrade = 1 },
    fire      = { resource = 'rsg-firefighter', duty = 'IsOnDuty', base = 5, min = 2, max = 10, level = 0, maxGrade = 1 },
    police    = { resource = 'rsg-police',   duty = 'IsOnDuty',  base = 8, min = 2, max = 16, level = 2, maxGrade = 1 },
}

Config.Hiring = {
    Track = 'citizen',      -- rsg-reputation track that decides
    DecideMinutes = 5,      -- a free position is given out this long after the first application
    MaxApplications = 3,    -- open applications per character
    KeepDays = 14,          -- an application lapses after this
    FiredDays = 7,          -- days before somebody who was dismissed may apply for that job again
}

-- Funding: positions = base x (treasury / NormalTreasury) x the job's funding percentage (Staff tab), between min and max.
-- Worked out again with every weekly report. Without rsg-economy the treasury counts as normal.
Config.Funding = { NormalTreasury = 100000, MaxPercent = 300 }

Config.Report = {
    Day = 1, Hour = 20,     -- 1 is Sunday, 7 is Saturday; server time
    Weights = { work = 40, time = 40, reviews = 20 }, -- add up to 100
    TargetMinutes = 300,    -- time at work for full marks in a week of 7 days
    MinStaff = 2,           -- nobody is dismissed from a job with fewer people than this
    NewDays = 3,            -- people hired less than this many days ago are not judged yet
    MinPromote = 30,        -- score needed for a promotion
    ExtraCuts = 1,          -- when a job has more people than funded positions: how many more may go in one week
}

Config.Holiday = {
    Notice = 1,             -- days ahead a holiday must be booked
    MaxDays = 14,           -- longest single holiday
    MaxAhead = 60,          -- how far ahead
    Allowance = 7,          -- free days in any 28 days. These lower the week's target
    ExcessPoints = 5,       -- score lost for every holiday day in the week above the allowance
    ProtectDays = 4,        -- this many free holiday days in a week: not judged that week
}

Config.Reviews = {
    Distance = 15.0,        -- metres from a worker on duty to count as having met
    Seconds = 15,           -- how often that is checked; two checks are needed
    Minutes = 60,           -- how long after meeting a review can be left
    Days = 7,               -- days before the same worker can be reviewed again
    MaxText = 120,
    Prior = 3,              -- counts as this many 3 star reviews, so one review cannot decide a week
}

Config.AfkMinutes = 10      -- time at work stops counting after this long without moving or finishing work

-- Discord log (rsg-core webhook channel "jobcentre").
Config.LogApply = false     -- applications
Config.LogHire = true
Config.LogReport = true     -- one entry per job every week
Config.LogReviews = true
Config.LogHoliday = true
