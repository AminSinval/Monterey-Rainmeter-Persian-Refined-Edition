-- UpcomingEventsSettings.lua
-- Handles the inputs of the "Upcoming Events" settings window:
-- validates what you type and saves it to Variables\UpcomingEvents.inc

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


local FILE = '#@#Variables\\UpcomingEvents.inc'

local function save(k, v)
  v = tostring(v)
  SKIN:Bang('!WriteKeyValue', 'Variables', k, v, FILE)
  SKIN:Bang('!SetVariable', k, v)
end

-- text from the language file (falls back to English)
local function tr(key, default)
  local v = SKIN:GetVariable(key)
  if v == nil or tostring(v) == '' then return default end
  return tostring(v)
end

local function msg(t)
  SKIN:Bang('!SetVariable', 'UeMsg', t or '')
end

local function refreshImgName()
  local p = tostring(SKIN:GetVariable('BackgroundImage') or '')
  local name = p:match('([^\\/]+)$')
  if p == '' or not name then name = tr('tUeNone', 'None') end
  SKIN:Bang('!SetVariable', 'UeImgName', name)
end

local function redraw()
  SKIN:Bang('!UpdateMeter', '*')
  SKIN:Bang('!Redraw')
end

function Initialize()
  SKIN:Bang('PlayStop') -- opening the settings silences a ringing alarm
  refreshImgName()
end

-- called by the "Countdown mode" menu
function SetMode(mode)
  local old = tostring(SKIN:GetVariable('EventMode') or '')
  if old ~= mode then
    save('EventMode', mode)
    if mode == 'Duration' then save('EventStart', os.time()) end
    save('AlarmDone', 0)
  end
end

-- called by the alarm switch
function SetAlarm(on)
  save('AlarmEnabled', on)
  save('AlarmDone', 0)
end

-- called by every input box: Commit('EventDays') ...
function Commit(field)
  local raw = tostring(SKIN:GetVariable('UeInput') or '')
  msg('')

  if field == 'EventTitle' then
    local v = cleanTitle(raw)
    if v == '' then msg(tr('tUeMsgEmptyName', 'The name cannot be empty')); return end
    save('EventTitle', utrunc(v, 40))

  elseif field == 'EventDays' or field == 'EventHours' then
    local n = tonumber((normDigits(raw):match('%d+')))
    if not n then msg(tr('tUeMsgNumber', 'Enter a whole number')); return end
    if n > 99999 then n = 99999 end
    save(field, string.format('%d', n))
    save('EventStart', os.time()) -- the countdown restarts from now

  elseif field == 'EventDateJalali' or field == 'EventDateGregorian' then
    local mode = 'Gregorian'
    if field == 'EventDateJalali' then mode = 'Jalali' end
    local y, m, d = parseDateParts(raw)
    if not validDate(mode, y, m, d) then msg(tr('tUeMsgDate', 'Invalid date. Use YYYY/MM/DD')); return end
    save(field, string.format('%04d/%02d/%02d', y, m, d))

  elseif field == 'EventTime' then
    local h, mi = parseTimeParts(raw)
    if not h then msg(tr('tUeMsgTime', 'Invalid time. Use HH:MM (24h)')); return end
    save('EventTime', string.format('%02d:%02d', h, mi))

  elseif field == 'BackgroundImage' then
    local v = trim(raw)
    v = v:gsub('^"(.*)"$', '%1')
    save('BackgroundImage', v)
    refreshImgName()

  else
    return
  end

  save('AlarmDone', 0)
  redraw()
end
