-- Smooth combined (download + upload) speed graph for Speed Test / Wide
-- Builds a very smooth Bezier area path and feeds it to the GraphShape meter.
-- Smoothing is done in 3 stages so the top edge looks like a soft wave, not spikes:
--   1) moving average over the last raw samples (kills 100ms jitter)
--   2) exponential smoothing (soft rise / soft fall)
--   3) spatial blur across neighbouring points when drawing (rounds peaks)

local history, N = {}, 30
local raw = {}            -- last raw samples for the moving average
local RAW_N = 8           -- ~0.8s window at 100ms updates
local ema = 0
local ALPHA = 0.18        -- lower = smoother
local W, H = 100, 80
local peak = 1

function Initialize()
    W = SELF:GetNumberOption('GraphW', 100)
    H = SELF:GetNumberOption('GraphH', 80)
    N = SELF:GetNumberOption('Points', 30)
    for i = 1, N do history[i] = 0 end
    for i = 1, RAW_N do raw[i] = 0 end
end

local function clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

-- 1-2-1 blur, returns a new table (does not touch stored history)
local function blur(src)
    local n = #src
    local out = {}
    for i = 1, n do
        local a = src[math.max(i - 1, 1)]
        local b = src[i]
        local c = src[math.min(i + 1, n)]
        out[i] = (a + 2 * b + c) / 4
    end
    return out
end

function Update()
    local meter = SKIN:GetMeasure('TotalBase')
    local v = meter and meter:GetValue() or 0

    -- stage 1: moving average of raw samples
    table.remove(raw, 1)
    table.insert(raw, v)
    local sum = 0
    for i = 1, #raw do sum = sum + raw[i] end
    local avg = sum / #raw

    -- stage 2: exponential smoothing
    ema = ema + (avg - ema) * ALPHA

    table.remove(history, 1)
    table.insert(history, ema)

    -- auto-scale with slow decay so the graph does not jump around
    local mx = 0
    for i = 1, #history do if history[i] > mx then mx = history[i] end end
    if mx > peak then peak = peak * 0.9 + mx * 0.1 else peak = peak * 0.985 + mx * 0.015 end
    if peak < 1000 then peak = 1000 end

    -- stage 3: spatial blur (twice) for rounded peaks, drawing only
    local disp = blur(blur(history))

    local pts = {}
    local step = W / (#disp - 1)
    local top = H * 0.08
    for i = 1, #disp do
        pts[i] = { x = (i - 1) * step, y = H - (disp[i] / peak) * (H - top) }
    end

    -- Catmull-Rom -> cubic Bezier
    local t = 6
    local path = string.format('0,%.2f | LineTo 0,%.2f', H, pts[1].y)
    for i = 1, #pts - 1 do
        local p0 = pts[math.max(i - 1, 1)]
        local p1 = pts[i]
        local p2 = pts[i + 1]
        local p3 = pts[math.min(i + 2, #pts)]
        local c1x = p1.x + (p2.x - p0.x) / t
        local c1y = clamp(p1.y + (p2.y - p0.y) / t, 0, H)
        local c2x = p2.x - (p3.x - p1.x) / t
        local c2y = clamp(p2.y - (p3.y - p1.y) / t, 0, H)
        path = path .. string.format(' | CurveTo %.2f,%.2f,%.2f,%.2f,%.2f,%.2f',
            p2.x, p2.y, c1x, c1y, c2x, c2y)
    end
    path = path .. string.format(' | LineTo %.2f,%.2f | ClosePath 1', W, H)

    SKIN:Bang('!SetOption', 'GraphShape', 'GraphPath', path)
    SKIN:Bang('!UpdateMeter', 'GraphShape')
    SKIN:Bang('!Redraw')
    return v
end
