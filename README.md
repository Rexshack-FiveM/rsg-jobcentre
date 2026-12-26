# rsg-jobcentre

> **For FiveM for GTA V Enhanced only.** Not tested on a live server.

Runs the staff of every job by itself. Each job has a limited number of positions. Players apply, the applicant with the best reputation gets the free position, and everybody starts at the lowest rank. A weekly job report promotes the best worker of each job and dismisses the lowest.

## For players
1. Go to the **job centre** (City Services on Alta Street, briefcase on the map) or to the workplace itself, and apply. You hear back in about five minutes. When the job is full you are on a waiting list, best reputation first.
2. Work. Time on duty and finished work both count. Standing still for ten minutes stops the clock.
3. `/jobcentre` opens the page anywhere: your score this week, holidays, reviews and the last report.
4. **Holidays**: book them at least a day ahead. Seven days in any 28 are free and lower the week's target. Every day above that costs points.
5. **Reviews**: give one to five stars to somebody you met while they were at work.

## The weekly report
Every Sunday at 20:00 (server time). The score is out of 100: time at work 40, work done per hour 40, reviews 20, minus 5 for each extra holiday day.
- The best worker of each job goes up a rank. The lowest loses the job and can apply again after seven days.
- Not judged: people hired less than three days ago, and people with four or more free holiday days that week. In a job with one worker nobody is dismissed.
- The number of positions follows the city treasury and the job's own funding. When a job has too many people for its funding, one more position is cut each week.

## For staff
The **Staff** tab (ACE `rsg.admin`) sets the funding of each job, opens and closes hiring and runs the report at once (`/jobreport now` does the same). `/setjob`, the police tablet and `/jobs` keep working, and the staff list follows them. A police or EMS chief is appointed by staff: the report never promotes to chief and never dismisses one.

## Install
1. Requires oxmysql and rsg-core 2.16.0. Add `ensure rsg-jobcentre` to server.cfg after the job resources.
2. The tables are created on the first start. To do it yourself, import `sql/rsg-jobcentre.sql` and set `Config.AutoDatabase = false`. Everybody who already has a job keeps it.
3. Used when they run: rsg-economy 1.2.20 (treasury and wages by rank), rsg-reputation, rsg-target, rsg-admin and rsg-anticheat. **Update rsg-banking to 2.0.2 together with rsg-core 2.16.0**, or the highest rank of the new job ranks can open the company account.
4. Without this resource the jobs hire people themselves, as before.

Settings: `shared/config.lua`. Language: `setr rsg_locale "en"` (en, de, el, es, fr, ja, nl, pl, pt-br, ro). See DOCS.md for details.

## Discord log
Uses the shared webhook system of rsg-core, channel `jobcentre`. Set `set rsg_webhook_jobcentre "https://discord.com/api/webhooks/..."` (or the default `set rsg_webhook`) in server.cfg. Nothing is sent until a webhook is set.
Logged: hiring (`Config.LogHire`), the weekly reports (`Config.LogReport`), reviews (`Config.LogReviews`), holidays (`Config.LogHoliday`), staff actions and, off by default, applications (`Config.LogApply`).

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store

## 1.0.1: estate agents
Added the job `realestate` (rsg-realestate). Requires rsg-core 2.17.0.

## 1.1.0: firefighters
The job centre hires for the fire department (rsg-firefighter, job `fire`): 5 positions at a normal treasury, no citizen level needed, promotion up to Firefighter. Captains are appointed by staff.

## 1.2.0: newspaper round and forklift jobs
The job centre hires for rsg-newspaper (job `newspaper`) and rsg-forklift (job `forklift`). They are easy jobs to start with, so each has 10 positions at a normal treasury and needs no citizen level. Both grades above the first come with promotion.

## 1.3.0: armoured van and medicine courier jobs
The job centre hires for rsg-armouredvan (job `armouredvan`) and rsg-medcourier (job `medcourier`): 6 positions each at a normal treasury, no citizen level needed. Both grades above the first come with promotion.
