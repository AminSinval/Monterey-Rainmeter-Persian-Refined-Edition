--[[
	CalendarCore.lua
	Shared date helpers for the Clock / Notes widgets.

	Load it from a Rainmeter Lua script with:

		local base = SKIN:GetVariable('@')
		local Cal  = dofile(base .. 'Scripts\\Includes\\CalendarCore.lua')

	Each widget has its own calendar variable (CalendarSystemClock, CalendarSystemCalendar,
	CalendarSystemNotes = Gregorian | Jalali) stored in @Resources\Variables\Global.inc and
	changed from that widget's Settings.  CalendarSystem is only the fallback.  All names are written with Latin letters.
]]

local M = {}

-- ===================== Jalali <-> Gregorian (jalaali-js) =====================

local function div(a, b)
	local q = a / b
	if q >= 0 then return math.floor(q) end
	return math.ceil(q)
end

local function jmod(a, b)
	return a - div(a, b) * b
end

local BREAKS = {-61, 9, 38, 199, 426, 686, 756, 818, 1111, 1181, 1210,
	1635, 2060, 2097, 2192, 2262, 2324, 2394, 2456, 3178}

local function jalCal(jy)
	local bl = #BREAKS
	local gy = jy + 621
	local leapJ = -14
	local jp = BREAKS[1]
	local jm, jump, leap, n

	for i = 2, bl do
		jm = BREAKS[i]
		jump = jm - jp
		if jy < jm then break end
		leapJ = leapJ + div(jump, 33) * 8 + div(jmod(jump, 33), 4)
		jp = jm
	end
	n = jy - jp

	leapJ = leapJ + div(n, 33) * 8 + div(jmod(n, 33) + 3, 4)
	if jmod(jump, 33) == 4 and (jump - n) == 4 then
		leapJ = leapJ + 1
	end

	local leapG = div(gy, 4) - div((div(gy, 100) + 1) * 3, 4) - 150
	local march = 20 + leapJ - leapG

	if (jump - n) < 6 then
		n = n - jump + div(jump + 4, 33) * 33
	end
	leap = jmod(jmod(n + 1, 33) - 1, 4)
	if leap == -1 then leap = 4 end

	return {leap = leap, gy = gy, march = march}
end

local function g2d(gy, gm, gd)
	local d = div((gy + div(gm - 8, 6) + 100100) * 1461, 4)
		+ div(153 * jmod(gm + 9, 12) + 2, 5)
		+ gd - 34840408
	d = d - div(div(gy + 100100 + div(gm - 8, 6), 100) * 3, 4) + 752
	return d
end

local function d2g(jdn)
	local j = 4 * jdn + 139361631
	j = j + div(div(4 * jdn + 183187720, 146097) * 3, 4) * 4 - 3908
	local i = div(jmod(j, 1461), 4) * 5 + 308
	local gd = div(jmod(i, 153), 5) + 1
	local gm = jmod(div(i, 153), 12) + 1
	local gy = div(j, 1461) - 100100 + div(8 - gm, 6)
	return {gy = gy, gm = gm, gd = gd}
end

local function d2j(jdn)
	local gy = d2g(jdn).gy
	local jy = gy - 621
	local r = jalCal(jy)
	local jdn1f = g2d(r.gy, 3, r.march)
	local k = jdn - jdn1f
	local jm, jd

	if k >= 0 then
		if k <= 185 then
			jm = 1 + div(k, 31)
			jd = jmod(k, 31) + 1
			return {jy = jy, jm = jm, jd = jd}
		end
		k = k - 186
	else
		jy = jy - 1
		k = k + 179
		if r.leap == 1 then k = k + 1 end
	end
	jm = 7 + div(k, 30)
	jd = jmod(k, 30) + 1
	return {jy = jy, jm = jm, jd = jd}
end

function M.g2j(gy, gm, gd)
	return d2j(g2d(gy, gm, gd))
end

-- ============================== Names (Latin) ================================

M.gregorianMonths = {'January', 'February', 'March', 'April', 'May', 'June',
	'July', 'August', 'September', 'October', 'November', 'December'}

M.gregorianWeekdays = {[0] = 'Sunday', 'Monday', 'Tuesday', 'Wednesday',
	'Thursday', 'Friday', 'Saturday'}

M.jalaliMonths = {'Farvardin', 'Ordibehesht', 'Khordad', 'Tir', 'Mordad', 'Shahrivar',
	'Mehr', 'Aban', 'Azar', 'Dey', 'Bahman', 'Esfand'}

-- index = os.date('%w')  (0 = Sunday)
M.jalaliWeekdays = {[0] = 'Yek Shanbe', 'Do Shanbe', 'Se Shanbe', 'Chahar Shanbe',
	'Panj Shanbe', 'Jomeh', 'Shanbe'}

-- ================================= Helpers ===================================

-- 'Jalali' or 'Gregorian' (anything unknown falls back to Gregorian)
function M.system(skin, varName)
	local s = skin:GetVariable(varName or 'CalendarSystem', skin:GetVariable('CalendarSystem', 'Gregorian'))
	if s == 'Jalali' then return 'Jalali' end
	return 'Gregorian'
end

-- Date information for a unix timestamp in the chosen calendar.
-- Returns {year, month, day, monthName, weekdayName, hour, min, sec}
function M.info(ts, system)
	local t = os.date('*t', ts)
	local r = {hour = t.hour, min = t.min, sec = t.sec, wday = t.wday - 1}

	if system == 'Jalali' then
		local j = M.g2j(t.year, t.month, t.day)
		r.year, r.month, r.day = j.jy, j.jm, j.jd
		r.monthName = M.jalaliMonths[j.jm]
		r.weekdayName = M.jalaliWeekdays[r.wday]
	else
		r.year, r.month, r.day = t.year, t.month, t.day
		r.monthName = M.gregorianMonths[t.month]
		r.weekdayName = M.gregorianWeekdays[r.wday]
	end
	return r
end

-- "Wednesday, December 2"  /  "Yek Shanbe, 11 Azar"
function M.formatClockDate(ts, system)
	local d = M.info(ts, system)
	if system == 'Jalali' then
		return d.weekdayName .. ', ' .. d.day .. ' ' .. d.monthName
	end
	return d.weekdayName .. ', ' .. d.monthName .. ' ' .. d.day
end

-- "2 December, 2026 10:15:30"  /  "11 Azar, 1405 10:15:30"
function M.formatStamp(ts, system)
	local d = M.info(ts, system)
	return string.format('%d %s, %d %02d:%02d:%02d',
		d.day, d.monthName, d.year, d.hour, d.min, d.sec)
end

return M
