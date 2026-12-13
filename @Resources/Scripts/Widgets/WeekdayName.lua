--[[
	WeekdayName.lua
	Weekday name for the Small / Wide calendar widgets. ALWAYS English (Latin letters).
	Gregorian -> "Wednesday"
	Jalali    -> "4 Shanbe" / "Jomeh" / "Shanbe"
	(File is pure ASCII on purpose - Rainmeter garbles non-ASCII text in UTF-8 scripts without BOM.)
]]

local Cal
local Mode = 'Name'
local numbered = {[0] = '1 Shanbe', '2 Shanbe', '3 Shanbe', '4 Shanbe', '5 Shanbe', 'Jomeh', 'Shanbe'}

function Initialize()
	Cal = dofile(SKIN:GetVariable('@') .. 'Scripts\\Includes\\CalendarCore.lua')
	Mode = SELF:GetOption('Mode', 'Name')
end

local function name()
	local wd = tonumber(os.date('%w'))
	if Cal.system(SKIN, 'CalendarSystemCalendar') == 'Jalali' then
		return numbered[wd]
	end
	return Cal.gregorianWeekdays[wd]
end

function Update()
	local n = name()
	if Mode == 'Len' then
		-- number of characters, used to scale the font size
		return #n
	end
	return n
end
