-- UpcomingEvents.lua
-- Countdown engine of the "Upcoming Events" widget.
-- Three modes (EventMode): Duration (days + hours from the moment you set it),
-- Jalali (Shamsi date + time) and Gregorian (date + time).
-- Publishes the values to the meters through !SetVariable and rings an alarm when the time comes.

-- ===== shared helpers (Lua 5.1 compatible - Rainmeter) =====
local MONTHS_G = {'Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'}
local MONTHS_J = {'Farvardin','Ordibehesht','Khordad','Tir','Mordad','Shahrivar','Mehr','Aban','Azar','Dey','Bahman','Esfand'}

local UCHAR = '[%z\1-\127\194-\244][\128-\191]*'

local function trim(s)
  s = tostring(s or '')
  s = s:gsub('^%s+', '')
  s = s:gsub('%s+$', '')
  return s
end

-- Persian / Arabic-Indic digits -> ASCII digits
local function normDigits(s)
  s = tostring(s or '')
  s = s:gsub('\219([\176-\185])', function(c) return string.char(c:byte() - 176 + 48) end)
  s = s:gsub('\217([\160-\169])', function(c) return string.char(c:byte() - 160 + 48) end)
  return s
end

-- number of UTF-8 characters
local function ulen(s)
  local n = 0
  for _ in s:gmatch(UCHAR) do n = n + 1 end
  return n
end

-- first n UTF-8 characters
local function utrunc(s, n)
  local out, i = {}, 0
  for ch in s:gmatch(UCHAR) do
    i = i + 1
    if i > n then break end
    out[#out + 1] = ch
  end
  return table.concat(out)
end

-- remove characters that would break Rainmeter variables / bangs
local function cleanTitle(s)
  s = tostring(s or '')
  s = s:gsub('[#%[%]"\r\n]', '')
  return trim(s)
end

local function div(a, b)
  local q = a / b
  if q >= 0 then return math.floor(q) else return math.ceil(q) end
end

-- ----- Jalali (Shamsi) <-> Gregorian (algorithm from jalaali-js) -----
local J_BREAKS = {-61, 9, 38, 199, 426, 686, 756, 818, 1111, 1181, 1210, 1635, 2060, 2097, 2192, 2262, 2324, 2394, 2456, 3178}

local function jalCal(jy)
  local bl = #J_BREAKS
  local gy = jy + 621
  local leapJ = -14
  local jp = J_BREAKS[1]
  local jm, jump, leapG, march, n
  if jy < jp or jy >= J_BREAKS[bl] then error('Invalid Jalali year ' .. tostring(jy)) end
  for i = 2, bl do
    jm = J_BREAKS[i]
    jump = jm - jp
    if jy < jm then break end
    leapJ = leapJ + div(jump, 33) * 8 + div(jump % 33, 4)
    jp = jm
  end
  n = jy - jp
  leapJ = leapJ + div(n, 33) * 8 + div(n % 33 + 3, 4)
  if jump % 33 == 4 and jump - n == 4 then leapJ = leapJ + 1 end
  leapG = div(gy, 4) - div((div(gy, 100) + 1) * 3, 4) - 150
  march = 20 + leapJ - leapG
  return gy, march
end

local function g2d(gy, gm, gd)
  local d = div((gy + div(gm - 8, 6) + 100100) * 1461, 4)
          + div(153 * ((gm + 9) % 12) + 2, 5)
          + gd - 34840408
  d = d - div(div(gy + 100100 + div(gm - 8, 6), 100) * 3, 4) + 752
  return d
end

local function d2g(jdn)
  local j = 4 * jdn + 139361631
  j = j + div(div(4 * jdn + 183187720, 146097) * 3, 4) * 4 - 3908
  local i = div(j % 1461, 4) * 5 + 308
  local gd = div(i % 153, 5) + 1
  local gm = div(i, 153) % 12 + 1
  local gy = div(j, 1461) - 100100 + div(8 - gm, 6)
  return gy, gm, gd
end

local function j2d(jy, jm, jd)
  local gy, march = jalCal(jy)
  return g2d(gy, 3, march) + (jm - 1) * 31 - div(jm, 7) * (jm - 7) + jd - 1
end

local function jalaliToGregorian(jy, jm, jd)
  return d2g(j2d(jy, jm, jd))
end

local function isLeapG(y)
  return (y % 4 == 0 and y % 100 ~= 0) or (y % 400 == 0)
end

local function dimG(y, m)
  local t = {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31}
  if m == 2 and isLeapG(y) then return 29 end
  return t[m]
end

-- "1405/03/05", "5-3-1405", "2026.11.30" ... -> year, month, day (year may come first or last)
local function parseDateParts(s)
  s = normDigits(s)
  local a, b, c = s:match('(%d+)%D+(%d+)%D+(%d+)')
  if not a then return nil end
  a, b, c = tonumber(a), tonumber(b), tonumber(c)
  if a > 31 then return a, b, c end
  return c, b, a
end

local function validDate(mode, y, m, d)
  if not y or not m or not d then return false end
  if m < 1 or m > 12 or d < 1 then return false end
  if mode == 'Jalali' then
    if y < 1200 or y > 1800 then return false end
    local mx = 30
    if m <= 6 then mx = 31 end
    if m == 12 then
      if j2d(y + 1, 1, 1) - j2d(y, 1, 1) == 366 then mx = 30 else mx = 29 end
    end
    return d <= mx
  end
  if y < 1900 or y > 2200 then return false end
  return d <= dimG(y, m)
end

-- "9:30", "09.30", "0930", "9:30 pm" -> hour, minute (24h)
local function parseTimeParts(s)
  s = normDigits(s):lower()
  local h, m = s:match('(%d+)%D+(%d+)')
  if not h then
    local compact = s:match('^%s*(%d%d%d%d)%s*[ap]?m?%s*$')
    if compact then
      h, m = compact:sub(1, 2), compact:sub(3, 4)
    else
      h = s:match('^%s*(%d%d?)%s*[ap]?m?%s*$')
      m = '0'
    end
  end
  if not h then return nil end
  h, m = tonumber(h), tonumber(m)
  if s:find('p', 1, true) and h < 12 then
    h = h + 12
  elseif s:find('a', 1, true) and h == 12 then
    h = 0
  end
  if h > 23 or m > 59 then return nil end
  return h, m
end


local VARFILE = '#@#Variables\\UpcomingEvents.inc'
local ringing, ringStart = false, 0
local cache = {}

local function var(n)
  local v = SKIN:GetVariable(n)
  if v == nil then return '' end
  return tostring(v)
end

-- set a skin variable only when it changed
local function setv(n, v)
  v = tostring(v)
  if cache[n] ~= v then
    cache[n] = v
    SKIN:Bang('!SetVariable', n, v)
  end
end

-- save a value in the variables file and in the running skin
local function saveVar(n, v)
  v = tostring(v)
  SKIN:Bang('!WriteKeyValue', 'Variables', n, v, VARFILE)
  SKIN:Bang('!SetVariable', n, v)
end

-- timestamp of the event (and the Jalali y,m,d for display); nil when the settings are invalid
local function targetStamp(nowt)
  local mode = var('EventMode')
  if mode == 'Jalali' or mode == 'Gregorian' then
    local ds
    if mode == 'Jalali' then ds = var('EventDateJalali') else ds = var('EventDateGregorian') end
    local y, m, d = parseDateParts(ds)
    if not validDate(mode, y, m, d) then return nil end
    local hh, mm = parseTimeParts(var('EventTime'))
    if not hh then hh, mm = 0, 0 end
    local gy, gm, gd = y, m, d
    if mode == 'Jalali' then gy, gm, gd = jalaliToGregorian(y, m, d) end
    local t = os.time({year = gy, month = gm, day = gd, hour = hh, min = mm, sec = 0})
    return t, y, m, d
  end
  -- Duration: counts from the moment the days/hours were saved
  local st = tonumber(var('EventStart')) or 0
  if st <= 0 then
    st = nowt
    saveVar('EventStart', st)
  end
  local days = tonumber(var('EventDays')) or 0
  local hours = tonumber(var('EventHours')) or 0
  return st + math.floor(days * 86400 + hours * 3600 + 0.5)
end

local function scaleFor(n)
  local l = #string.format('%d', n)
  local mx = tonumber(var('UeNumMax')) or 3
  if l > mx then return mx / l end
  return 1
end

function StopAlarm()
  if ringing then
    ringing = false
    SKIN:Bang('PlayStop')
  end
  return ''
end

local function tick()
  local nowt = os.time()
  local mode = var('EventMode')
  local T, jy, jm, jd = targetStamp(nowt)
  local valid = (T ~= nil)

  local left = 0
  if valid then left = T - nowt end
  if left < 0 then left = 0 end
  local d = math.floor(left / 86400)
  local h = math.floor((left % 86400) / 3600)
  local m = math.floor((left % 3600) / 60)
  local s = left % 60

  -- title (shrinks / truncates when too long for the widget)
  local title = cleanTitle(var('EventTitle'))
  local budget = tonumber(var('UeTitleChars')) or 12
  local len = ulen(title)
  local tscale = 1
  if len > budget then
    tscale = math.max(0.7, budget / len)
    local maxlen = math.floor(budget / 0.7)
    if len > maxlen then
      title = utrunc(title, maxlen - 1) .. '\226\128\166'
      tscale = 0.7
    end
  end
  setv('UeTitle', title)
  setv('UeTitleScale', string.format('%.3f', tscale))

  -- main number of Small / Medium: first non-zero unit
  local big, bigLabel
  if d > 0 then
    big = d
    if d == 1 then bigLabel = 'Day' else bigLabel = 'Days' end
  elseif h > 0 then
    big = h
    if h == 1 then bigLabel = 'Hour' else bigLabel = 'Hours' end
  elseif m > 0 then
    big = m
    bigLabel = 'Min'
  else
    big = s
    bigLabel = 'Sec'
  end

  setv('UeDays', d)
  setv('UeHours', h)
  setv('UeMins', m)
  setv('UeSecs', s)
  if d == 1 then setv('UeDaysLabel', 'Day') else setv('UeDaysLabel', 'Days') end
  if h == 1 then setv('UeHoursLabel', 'Hour') else setv('UeHoursLabel', 'Hours') end
  setv('UeBig', big)
  setv('UeBigLabel', bigLabel)
  setv('UeBigScale', string.format('%.3f', scaleFor(big)))
  setv('UeDaysScale', string.format('%.3f', scaleFor(d)))

  -- date text
  local dateText
  if not valid then
    dateText = 'Invalid date'
  elseif mode == 'Jalali' then
    dateText = string.format('%d %s %d', jd, MONTHS_J[jm], jy)
  else
    local t = os.date('*t', T)
    dateText = string.format('%s %d, %d', MONTHS_G[t.month], t.day, t.year)
  end
  setv('UeDate', dateText)

  -- alarm: plays the sound ONE time when the time is reached (only if it was reached within the last 10 minutes)
  if valid and nowt >= T and var('AlarmEnabled') == '1' then
    local doneStamp = tonumber(var('AlarmDone')) or 0
    if doneStamp ~= T then
      saveVar('AlarmDone', T)
      if nowt - T <= 600 then
        ringing = true
        ringStart = nowt
      end
    end
  end
  if ringing and nowt - ringStart >= 6 then StopAlarm() end -- radar.wav lasts ~4 s and is played once
end

function Update()
  local ok, err = pcall(tick)
  if not ok then print('UpcomingEvents: ' .. tostring(err)) end
  if ringing then return 1 end
  return 0
end
