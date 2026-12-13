-- QuickLauncher.lua
-- Used by both Small.ini (double-click launches the target) and Settings.ini (choose / save things).
-- Every launcher keeps its own data in <its folder>\Data.inc, so you can have as many launchers as you like.
-- Lua 5.1 compatible (Rainmeter).

local DATA, SCRIPT, RM, CFG

-- ===== helpers =====
local function trim(s)
  s = tostring(s or '')
  s = s:gsub('^%s+', '')
  s = s:gsub('%s+$', '')
  return s
end

local function var(name)
  return tostring(SKIN:GetVariable(name, '') or '')
end

-- translated text with an English fallback
local function T(key, fallback)
  local v = var(key)
  if v == '' then return fallback end
  return v
end

local function fileName(p)
  local n = tostring(p or ''):match('([^\\/]+)$')
  return n or ''
end

local function save(k, v)
  v = tostring(v or '')
  SKIN:Bang('!WriteKeyValue', 'Variables', k, v, DATA)
  SKIN:Bang('!SetVariable', k, v)
end

local function msg(t)
  SKIN:Bang('!SetVariable', 'QlMsg', t or '')
end

-- run QuickLauncher.ps1 (file dialogs, icon extraction, add / delete launcher)
local function runPS(action, extra)
  local cmd = '["powershell.exe" -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "' .. SCRIPT .. '"'
    .. ' -Action ' .. action
    .. ' -Data "' .. DATA .. '"'
    .. ' -Rainmeter "' .. RM .. '"'
    .. ' -Config "' .. CFG .. '"'
  if extra and extra ~= '' then cmd = cmd .. ' ' .. extra end
  SKIN:Bang(cmd .. ']')
end

-- ===== address handling =====
local function normalizeUrl(s)
  s = trim(s)
  s = s:gsub('^"(.*)"$', '%1')
  if s == '' then return nil end
  if s:find('[%s"%[%]]') then return nil end

  -- anything://something (https, http, steam, spotify ...)
  if s:find('^%a[%w%+%.%-]*://') then return s end

  -- a few schemes without //
  local scheme = s:match('^(%a[%w%+%.%-]*):')
  if scheme then
    local l = scheme:lower()
    if l == 'mailto' or l == 'tel' or l == 'shell' or l:find('^ms%-') then return s end
  end

  -- plain domain: example.com, www.example.com/path
  if s:find('^%w[%w%-%.]*%.%a[%w%-]*') then return 'https://' .. s end
  if s:find('^%d+%.%d+%.%d+%.%d+') then return 'http://' .. s end
  if s:lower():find('^localhost') then return 'http://' .. s end
  return nil
end

local function hostOf(url)
  local h = url:match('^%a[%w%+%.%-]*://([^/%?#]+)')
  if h then
    h = h:gsub('^[^@]*@', '')
    h = h:gsub(':%d+$', '')
    h = h:gsub('^www%.', '')
    return h
  end
  return url:match('^(%a[%w%+%.%-]*):') or url
end

-- ===== texts shown in the settings window =====
local function refreshLabels()
  local tt = var('TargetType')
  local choose = T('tQlChoose', 'Choose...')

  local app = choose
  if tt == 'App' and var('TargetName') ~= '' then app = var('TargetName') end
  SKIN:Bang('!SetVariable', 'QlAppShown', app)

  local web = T('tQlTypeAddress', 'Type address')
  if tt == 'Web' and var('TargetName') ~= '' then web = var('TargetName') end
  SKIN:Bang('!SetVariable', 'QlWebShown', web)

  local webDefault = ''
  if tt == 'Web' then webDefault = var('Target') end
  SKIN:Bang('!SetVariable', 'QlWebDefault', webDefault)

  -- icon mode: 0 = none, 1 = automatic, 2 = custom  (the active button gets a stronger background)
  local mode = 1
  if var('IconNone') == '1' then
    mode = 0
  elseif var('IconSet') == '1' and var('IconCustom') == '1' then
    mode = 2
  end
  local on, off = '808080A0', '80808040'
  SKIN:Bang('!SetVariable', 'QlColNone',   (mode == 0) and on or off)
  SKIN:Bang('!SetVariable', 'QlColAuto',   (mode == 1) and on or off)
  SKIN:Bang('!SetVariable', 'QlColCustom', (mode == 2) and on or off)

  local bg = choose
  if var('BgSet') == '1' and var('BackgroundImage') ~= '' then bg = fileName(var('BackgroundImage')) end
  SKIN:Bang('!SetVariable', 'QlBgShown', bg)

  local cur = T('tQlNoneCurrent', 'None')
  if var('Target') ~= '' then cur = var('Target') end
  SKIN:Bang('!SetVariable', 'QlCurrentShown', cur)
end

function Initialize()
  DATA   = SKIN:ReplaceVariables('#CURRENTPATH#') .. 'Data.inc'
  SCRIPT = SKIN:ReplaceVariables('#@#') .. 'Scripts\\Widgets\\QuickLauncher.ps1'
  RM     = SKIN:ReplaceVariables('#PROGRAMPATH#') .. 'Rainmeter.exe'
  CFG    = SKIN:ReplaceVariables('#CURRENTCONFIG#')
  refreshLabels()
end

-- ===== widget (Small.ini) =====

-- double click on the tile
function Launch()
  local t = trim(var('Target'))
  if t == '' then
    -- nothing set yet: open the settings instead
    SKIN:Bang('!ActivateConfig', CFG, 'Settings.ini')
    return
  end
  SKIN:Bang('["' .. t .. '"]')
end

-- right-click menu: "Add another launcher"
function AddLauncher()
  local x = SKIN:ReplaceVariables('#CURRENTCONFIGX#')
  local y = SKIN:ReplaceVariables('#CURRENTCONFIGY#')
  runPS('Add', '-PosX "' .. x .. '" -PosY "' .. y .. '"')
end

-- right-click menu: "Delete this launcher" (only offered for the extra copies)
function DeleteLauncher()
  runPS('Delete')
end

-- ===== settings (Settings.ini) =====

-- PickApp | PickIcon | PickBg | AutoIcon | NoIcon  (the PowerShell script does the work and refreshes this window)
function Pick(kind)
  msg('')
  runPS(kind)
end

-- website box: called with the text the user typed in QlInput
function CommitWeb()
  msg('')
  local raw = trim(var('QlInput'))
  if raw == '' then return end

  local url = normalizeUrl(raw)
  if not url then
    msg(T('tQlBadUrl', 'That is not a valid web address'))
    SKIN:Bang('!UpdateMeter', 'Message')
    SKIN:Bang('!Redraw')
    return
  end

  save('Target', url)
  save('TargetType', 'Web')
  save('TargetName', hostOf(url))
  save('HasTarget', 1)
  save('IconCustom', 0)
  -- the script downloads the site's icon and refreshes this window when done
  runPS('RefreshIcon')
  SKIN:Bang('!Refresh')
end

function ClearBg()
  msg('')
  save('BackgroundImage', '')
  save('BgSet', 0)
  SKIN:Bang('!Refresh')
end
