--[[
	ClockDate.lua
	Date line of the Clock (Wide) widget.

	The date text is ALWAYS English (Latin letters), whatever the skin language is.
	The calendar is chosen with CalendarSystemClock (Settings > Clock):  Gregorian | Jalali

	Gregorian -> "Wednesday, December 2"
	Jalali    -> "Yek Shanbe, 11 Azar"      (Latin transliteration)
]]

local Cal

function Initialize()
	local base = SKIN:GetVariable('@')
	Cal = dofile(base .. 'Scripts\\Includes\\CalendarCore.lua')
end

function Update()
	local ts = os.time()
	local system = Cal.system(SKIN, 'CalendarSystemClock')
	return Cal.formatClockDate(ts, system)
end
