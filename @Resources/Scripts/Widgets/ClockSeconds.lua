--[[
	ClockSeconds.lua
	Seconds of the digital clock WITH the fraction of the current second,
	so the orange ring moves smoothly instead of jumping once per second.
	Returns 0 .. 59.99
]]

local timeSecs
local lastSec, t0

function Initialize()
	timeSecs = SKIN:GetMeasure('DgTimeSecs')
end

function Update()
	local s = math.floor(timeSecs:GetValue())
	local now = os.clock()
	if lastSec == nil then
		lastSec = s            -- wait for the next real second boundary
	elseif s ~= lastSec then
		lastSec = s
		t0 = now               -- a new second has just begun
	end
	local frac = 0
	if t0 then frac = math.min(now - t0, 0.999) end
	return (s % 60) + frac
end
