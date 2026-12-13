-- Smooth single-series speed graph (used once for Download and once for Upload).
-- Options: Source (NetIn/NetOut measure name), FillMeter, LineMeter, GraphW, GraphH, Points
-- Draws a soft area (FillMeter) and a smooth stroke along its top edge (LineMeter).

local history, N = {}, 60
local raw, RAW_N = {}, 12
local ema = 0
local ALPHA_UP, ALPHA_DOWN = 0.16, 0.10   -- softer rise, softer fall
local MIN_PEAK = 100000                    -- ~100 KB/s: small traffic stays low on the graph
local HEADROOM = 1.30                      -- tallest point sits at ~77% of the height, never touches the edge
local W, H = 100, 40
local peak = 1
local src, fillM, lineM = 'GraphDownBytes', 'GraphDownFill', 'GraphDownLine'

function Initialize()
    src   = SELF:GetOption('Source', 'GraphDownBytes')
    fillM = SELF:GetOption('FillMeter', 'GraphDownFill')
    lineM = SELF:GetOption('LineMeter', 'GraphDownLine')
    W = SELF:GetNumberOption('GraphW', 100)
    H = SELF:GetNumberOption('GraphH', 40)
    N = math.max(8, SELF:GetNumberOption('Points', 60))
    for i = 1, N do history[i] = 0 end
    for i = 1, RAW_N do raw[i] = 0 end
end

local function clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

local function blur(s)
    local n, out = #s, {}
    for i = 1, n do
        local a = s[math.max(i - 1, 1)]
        local b = s[i]
        local c = s[math.min(i + 1, n)]
        out[i] = (a + 2 * b + c) / 4
    end
    return out
end

function Update()
    local m = SKIN:GetMeasure(src)
    local v = m and m:GetValue() or 0

    table.remove(raw, 1); table.insert(raw, v)
    local sum = 0
    for i = 1, #raw do sum = sum + raw[i] end
    local avg = sum / #raw
    ema = ema + (avg - ema) * (avg > ema and ALPHA_UP or ALPHA_DOWN)

    table.remove(history, 1); table.insert(history, ema)

    local mx = 0
    for i = 1, #history do if history[i] > mx then mx = history[i] end end
    -- scale jumps up instantly (so a spike can never overshoot the box), and only decays slowly
    local target = math.max(mx * HEADROOM, MIN_PEAK)
    if target > peak then peak = target else peak = peak * 0.985 + target * 0.015 end

    local disp = blur(blur(blur(history)))
    local step = W / (#disp - 1)
    local top = H * 0.10
    local bot = H * 0.92          -- keep a little room so the stroke is never clipped
    local pts = {}
    for i = 1, #disp do
        pts[i] = { x = (i - 1) * step, y = bot - clamp(disp[i] / peak, 0, 1) * (bot - top) }
    end

    local t = 6
    local curve = ''
    for i = 1, #pts - 1 do
        local p0 = pts[math.max(i - 1, 1)]
        local p1 = pts[i]
        local p2 = pts[i + 1]
        local p3 = pts[math.min(i + 2, #pts)]
        local c1x = p1.x + (p2.x - p0.x) / t
        local lo, hi = math.min(p1.y, p2.y), math.max(p1.y, p2.y)
        local c1y = clamp(p1.y + (p2.y - p0.y) / t, lo, hi)
        local c2x = p2.x - (p3.x - p1.x) / t
        local c2y = clamp(p2.y - (p3.y - p1.y) / t, lo, hi)
        curve = curve .. string.format(' | CurveTo %.2f,%.2f,%.2f,%.2f,%.2f,%.2f',
            p2.x, p2.y, c1x, c1y, c2x, c2y)
    end

    local linePath = string.format('0,%.2f', pts[1].y) .. curve
    local fillPath = string.format('0,%.2f | LineTo 0,%.2f', H, pts[1].y) .. curve ..
        string.format(' | LineTo %.2f,%.2f | ClosePath 1', W, H)

    SKIN:Bang('!SetOption', fillM, 'GraphPath', fillPath)
    SKIN:Bang('!SetOption', lineM, 'LinePath', linePath)
    SKIN:Bang('!UpdateMeter', fillM)
    SKIN:Bang('!UpdateMeter', lineM)
    SKIN:Bang('!Redraw')
    return v
end
