local _, addon = ...
local M = {}
addon.SszorakModel = M
M.Capacity = 20

-- Normalized to the arena, not to a screen or live unit position.
local starts = {
    {35.4,83.5},{52.8,83.1},{43.8,94.3},{26.4,94.1},{62.7,94.1},
    {44.0,53.9},{31.0,65.0},{55.9,65.0},{29.4,45.4},{58.0,45.6},
    {17.7,58.9},{69.4,58.7},{19.1,78.7},{68.9,77.6},{43.8,36.3},
    {31.0,26.5},{56.2,26.9},{19.2,32.8},{69.1,33.3},{43.8,10.9},
}
function M.DefaultSpot(slot)
    local p = starts[slot]
    if p then return {slot = slot, x = math.floor(p[1] * 10 + .5), y = math.floor(p[2] * 10 + .5)} end
end
local function integer(v, low, high)
    return type(v) == "number" and v == math.floor(v) and v >= low and v <= high
end
function M.ValidGUID(v)
    return type(v) == "string" and #v <= 32 and v:match("^Player%-%d+%-%x+$") ~= nil
end
function M.ValidSpot(v)
    return type(v) == "table" and integer(v.x, 50, 950) and integer(v.y, 55, 945)
        and integer(v.slot, 1, M.Capacity)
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
    if #roster > M.Capacity then return {} end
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
                local x, y = math.floor(p[1] * 10 + .5), math.floor(p[2] * 10 + .5)
                -- Don't spawn a newcomer exactly on a pre-existing moved token.
                local function overlaps()
                    for _, spot in pairs(result) do
                        if math.abs(spot.x - x) < 45 and math.abs(spot.y - y) < 55 then return true end
                    end
                end
                if overlaps() then
                    for _, alternate in ipairs(starts) do
                        x, y = math.floor(alternate[1] * 10 + .5), math.floor(alternate[2] * 10 + .5)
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
    if #rows == 0 or #rows > M.Capacity then return end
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
        if integer(total, 1, M.Capacity) then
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
-- All circle geometry belongs to the encounter, not the player.
function M.FixedForRoster(roster, previous)
    local result = M.Reconcile(roster, previous)
    for key, spot in pairs(result) do result[key] = M.DefaultSpot(spot.slot) end
    return result
end

function M.Assign(layout, guid, target)
    local source, goal = layout[guid], M.DefaultSpot(target)
    if not source or not goal or source.slot == target then return end
    local other
    for key, spot in pairs(layout) do
        if spot.slot == target then other = key; break end
    end
    layout[guid] = goal
    if other then layout[other] = M.DefaultSpot(source.slot) end
    return true, other
end

function M.PreserveAssignments(layout, previous, touched)
    local ordered = {}
    for guid in pairs(touched) do
        if layout[guid] and previous[guid] then ordered[#ordered + 1] = guid end
    end
    table.sort(ordered, function(a,b) return previous[a].slot < previous[b].slot end)
    for _, guid in ipairs(ordered) do M.Assign(layout, guid, previous[guid].slot) end
end

-- Use actual rendered scale, including compact mode and screen-fit constraints.
-- Match complete UTF-8 characters rather than cutting a multibyte name in half.
function M.MapLabel(name, scale)
    local limit = scale < .50 and 4 or scale < .67 and 5 or
        scale < .78 and 6 or scale < .90 and 7
    if not limit then return name end
    local units = {}
    for char in name:gmatch("[^%z\128-\191][\128-\191]*") do
        units[#units + 1] = char
        if #units == limit then return table.concat(units) end
    end
    return name
end
