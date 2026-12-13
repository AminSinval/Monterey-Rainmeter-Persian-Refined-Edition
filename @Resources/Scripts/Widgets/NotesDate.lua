--[[
	NotesDate.lua
	Used by the Notes widget (Small / Medium / Wide / Large).

	Stamp measure   [Stamp]          : Update() returns the current unix time (number).
	                                   Saved into LastUpdate when a note is edited.
	LastUpdateFmt   [LastUpdateFmt]  : Update() formats the saved LastUpdate in the
	                                   calendar chosen in Settings (Gregorian / Jalali).

	LastUpdate holds a unix timestamp, so changing the calendar in Settings
	re-renders the old edit time in the new calendar.  If LastUpdate still holds an
	old text value (e.g. "23 Aban, 1405 09:46:53") it is shown unchanged until the
	note is edited once.

	Which role a measure plays is chosen with the option  Mode=Stamp | Format
	on the [Script] measure.
]]

local Cal
local Mode = 'Format'

function Initialize()
	local base = SKIN:GetVariable('@')
	Cal = dofile(base .. 'Scripts\\Includes\\CalendarCore.lua')
	Mode = SELF:GetOption('Mode', 'Format')
end

function Update()
	if Mode == 'Stamp' then
		return os.time()
	end

	local raw = SKIN:GetVariable('LastUpdate', '')
	local ts = tonumber(raw)
	if ts and raw:match('^%d+$') then
		return Cal.formatStamp(ts, Cal.system(SKIN, 'CalendarSystemNotes'))
	end
	return raw
end
