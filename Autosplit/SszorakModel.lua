local _, addon = ...
local M = {}
addon.SszorakModel = M

-- Normalized to the arena, not to a screen or live unit position.
local starts = {
    {35,83},{53,83},{44,94},{26,94},{62,94},
    {44,54},{31,65},{57,65},{29,45},{58,45},
    {18,59},{69,59},{19,77},{69,77},{44,36},
    {31,26},{56,27},{19,33},{69,34},{44,12},
    {79,12},{79,24},{79,36},{79,48},{79,60},{79,72},{79,84},{79,94},
    {89,12},{89,24},{89,36},{89,48},{89,60},{89,72},{89,84},{89,94},
    {10,18},{10,41},{10,64},{10,87},
}
local function integer(v, low, high)
    return type(v) == "number" and v == math.floor(v) and v >= low and v <= high
end
function M.ValidGUID(v)
    return type(v) == "string" and #v <= 32 and v:match("^Player%-%d+%-%x+$") ~= nil
end
function M.ValidSpot(v)
    return type(v) == "table" and integer(v.x, 50, 950) and integer(v.y, 55, 945)
        and integer(v.slot, 1, 40)
end
function M.Copy(layout)
    local copy = {}
    for key, spot in pairs(type(layout) == "table" and layout or {}) do
        if M.ValidGUID(key) and M.ValidSpot(spot) then
            copy[key] = {slot = spot.slot, x = spot.x, y = spot.y}
        end
    end
    return copy
end
function M.Reconcile(roster, previous)
    previous = M.Copy(previous)
    local result, taken = {}, {}
    for _, row in ipairs(roster) do
        local spot = previous[row.guid]
        if spot and not taken[spot.slot] then
            result[row.guid], taken[spot.slot] = spot, true
        end
    end
    local nextSlot = 1
    for _, row in ipairs(roster) do
        if not result[row.guid] then
            while taken[nextSlot] do nextSlot = nextSlot + 1 end
            local p = starts[nextSlot]
            if p then
                local x, y = p[1] * 10, p[2] * 10
                -- Don't spawn a newcomer exactly on a pre-existing moved token.
                local function overlaps()
                    for _, spot in pairs(result) do
                        if math.abs(spot.x - x) < 45 and math.abs(spot.y - y) < 55 then return true end
                    end
                end
                if overlaps() then
                    for _, alternate in ipairs(starts) do
                        x, y = alternate[1] * 10, alternate[2] * 10
                        if not overlaps() then break end
                    end
                end
                result[row.guid], taken[nextSlot] = {slot = nextSlot, x = x, y = y}, true
            end
        end
    end
    return result
end

-- Small atomic snapshots. Only the current leader may start/finish one
-- (enforced at the client boundary); the wire format never contains names.
function M.Encode(layout, serial)
    if not integer(serial, 1, 2147483647) then return end
    local rows, taken = {}, {}
    for key, spot in pairs(layout) do
        if not M.ValidGUID(key) or not M.ValidSpot(spot) or taken[spot.slot] then return end
        taken[spot.slot] = true
        rows[#rows + 1] = ("%s,%d,%d,%d"):format(key, spot.slot, spot.x, spot.y)
    end
    if #rows == 0 or #rows > 40 then return end
    table.sort(rows)
    local header = ("%d:"):format(serial)
    local packets = {"B:" .. header .. #rows}
    local chunk = "D:" .. header
    local prefix = #chunk
    for _, row in ipairs(rows) do
        if #chunk + #row + 1 > 244 then
            packets[#packets + 1] = chunk
            chunk = "D:" .. header
        end
        chunk = chunk .. (#chunk == prefix and "" or ";") .. row
    end
    packets[#packets + 1] = chunk
    packets[#packets + 1] = "E:" .. header
    return packets
end
function M.Receive(state, message, now)
    if type(message) ~= "string" or #message > 244 then return state end
    local kind, serial, payload = message:match("^([BDE]):(%d+):(.*)$")
    serial = tonumber(serial)
    if not integer(serial, 1, 2147483647) then return state end
    if kind == "B" then
        local total = payload:match("^%d+$") and tonumber(payload)
        if integer(total, 1, 40) then
            return {serial = serial, total = total, expires = now + 12, layout = {}, slots = {}, count = 0}
        end
        return state
    end
    if not state or state.expires < now or state.serial ~= serial then return state end
    if kind == "E" then
        if payload == "" and state.count == state.total then return nil, state.layout end
        return nil
    end
    if payload == "" or payload:sub(1, 1) == ";" or payload:sub(-1) == ";" or payload:find(";;", 1, true) then return nil end
    for row in payload:gmatch("[^;]+") do
        local key, slot, x, y = row:match("^([^,]+),(%d+),(%d+),(%d+)$")
        local spot = {slot = tonumber(slot), x = tonumber(x), y = tonumber(y)}
        if not M.ValidGUID(key) or not M.ValidSpot(spot) then return nil end
        local prior = state.layout[key]
        if prior then
            if prior.slot ~= spot.slot or prior.x ~= spot.x or prior.y ~= spot.y then return nil end
        else
            if state.slots[spot.slot] or state.count >= state.total then return nil end
            state.layout[key], state.slots[spot.slot] = spot, true
            state.count = state.count + 1
        end
    end
    return state
end
