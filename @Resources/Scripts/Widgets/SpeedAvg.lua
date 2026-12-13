-- Rolling average of a NetIn/NetOut measure (bytes per second).
-- Options: Source=<measure name>, Window=<number of samples>
local buf, N, src = {}, 5, 'DownBytes'

function Initialize()
    src = SELF:GetOption('Source', 'DownBytes')
    N = math.max(1, SELF:GetNumberOption('Window', 5))
    buf = {}
end

function Update()
    local m = SKIN:GetMeasure(src)
    local v = m and m:GetValue() or 0
    table.insert(buf, v)
    while #buf > N do table.remove(buf, 1) end
    local s = 0
    for i = 1, #buf do s = s + buf[i] end
    return s / #buf
end
