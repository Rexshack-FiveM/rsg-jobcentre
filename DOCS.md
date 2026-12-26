# rsg-jobcentre documentation

> **For FiveM for GTA V Enhanced only.**

## Overview
Hiring, weekly reports, holidays, reviews and staffing for the jobs in `Config.Jobs`: taxi, pizza, newspaper, forklift, armoured van, medicine courier, tow, salvage, garbage, mechanic, estate agent, ambulance, fire department and police. Staff of bars and clubs (rsg-business) are hired by the owner and are not part of it.

## Requirements
rsg-core 2.16.0 and oxmysql. Optional: rsg-economy, rsg-reputation, rsg-target, rsg-admin (log table), rsg-anticheat. Without rsg-reputation everybody has 0 points, so jobs with a `level` above 0 take nobody.

## Hiring
- An application is sent at the desk (`Config.Desk`) or at the workplace. The player needs the job's citizen `level`, room in rsg-core `MaxJobs`, no other character in the same job, and no dismissal from it in the last `FiredDays`.
- `DecideMinutes` after the first application the free positions are given out: most points in the `Track` first, then the oldest application. Only online applicants are hired; others keep their place for `KeepDays`.
- A new worker starts at grade 0. If they are at another job they keep working it and switch with `/jobs`.
- `Config.OpenHiring = false` in a job closes signing up at that workplace only. Closing the job for everybody is done in the Staff tab.

## Score
| Part | Points | How |
|---|---|---|
| Time | `Weights.time` | Minutes on duty against the target: `TargetMinutes` for 7 days, less for free holiday days and for days before they were hired |
| Work | `Weights.work` | Work points per hour (minutes / 60 + 1), against the best in the same job |
| Reviews | `Weights.reviews` | Average stars, with `Reviews.Prior` 3 star reviews added |
| Extra holiday | `-Holiday.ExcessPoints` a day | Holiday days above `Allowance` in the 28 days up to that day |

Work points are the reputation points a job gives for the same work, so careful or fast work counts for more. They do not depend on the daily reputation limit. Medics get 1 per revive, firefighters 1 per finished call.

## Weekly report
Runs at `Report.Day`, `Report.Hour` in the server's time zone. A report missed while the server was down runs two minutes after the next start. For each job:
1. Positions are worked out again (see Funding).
2. The lowest score is dismissed when the job has at least `MinStaff` people. Never dismissed: the best performer, people hired less than `NewDays` ago, people with `ProtectDays` free holiday days, and grades above `maxGrade`.
3. While there are more people than positions, up to `ExtraCuts` more lose their position. They may apply again at once.
4. The best score below `maxGrade` goes up one grade, when it is at least `MinPromote`.

People who are offline are told, and their job or rank is changed, at their next login.

## Funding
`positions = base x (treasury / Funding.NormalTreasury) x funding percentage`, between `min` and `max`. The treasury is the one of rsg-economy (taxes, fees and fines). Set `NormalTreasury` to what your treasury usually holds.

## Reviews
Every `Reviews.Seconds` the server notes which players are within `Distance` of a worker on duty. After two checks they can review that worker for `Minutes`. One review per worker per `Days`. Colleagues and other characters of the same player cannot. The worker sees the stars and the comment, not the writer.

## Commands
`/jobcentre` opens the page (`Config.Command`). `/jobreport now` runs the weekly report (ACE `rsg.admin` or console, at most every 10 minutes).

## Exports (server)
- `Apply(src, job)`: sends an application and tells the player how it went. True when this job is handled here.
- `Work(src, job, points)`: counts finished work.
- `GetPositions(job)`: `{ staff, slots, open }`.

Jobs use the first two through `@rsg-core/shared/employment.lua` (`Employment.Apply`, `Employment.Work`), which does nothing when rsg-jobcentre is not running. To add a job: add it to `Config.Jobs` with its resource and duty export, and call both functions in it.

## Database
`rsg_jobcentre_staff`, `rsg_jobcentre_applications`, `rsg_jobcentre_holidays`, `rsg_jobcentre_reviews`, `rsg_jobcentre_reports`, `rsg_jobcentre_settings`. Rows of a deleted character are removed.

## Security
The server decides everything. Applying needs the player at the desk, or at the workplace (checked by the job). Reviews only work for people the server saw together. Staff actions check the ACE and are reported to rsg-anticheat when refused.

## Notes
- Check in game: the place of the desk (from the public qb-cityhall config) and the map icon.
- Languages: en, de, el, es, fr, ja, nl, pl, pt-br, ro.

## Discord log
Channel `jobcentre`: `set rsg_webhook_jobcentre "https://discord.com/api/webhooks/..."`. Events: `apply`, `hire`, `report`, `review`, `holiday`, `admin`. Use `/webhooktest jobcentre` to check it.

## Support
https://buymeacoffee.com/rexshack · https://rexshack.tebex.store

## 1.0.1: estate agents
Added the job `realestate` (rsg-realestate). Requires rsg-core 2.17.0.

## 1.1.0: firefighters
The job centre hires for the fire department (rsg-firefighter, job `fire`): 5 positions at a normal treasury, no citizen level needed, promotion up to Firefighter. Captains are appointed by staff.

## 1.2.0: newspaper round and forklift jobs
The job centre hires for rsg-newspaper (job `newspaper`) and rsg-forklift (job `forklift`). They are easy jobs to start with, so each has 10 positions at a normal treasury and needs no citizen level. Both grades above the first come with promotion.

## 1.3.0: armoured van and medicine courier jobs
The job centre hires for rsg-armouredvan (job `armouredvan`) and rsg-medcourier (job `medcourier`): 6 positions each at a normal treasury, no citizen level needed. Both grades above the first come with promotion.
