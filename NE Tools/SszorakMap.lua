local _, addon = ...
function addon.NewEncounterMap(cfg)
cfg = cfg or {}
local M = cfg.model or addon.SszorakModel
local prefix = cfg.prefix or "NET_SSZ1"
local dbKey, mapName, command = cfg.dbKey or "sszorak", cfg.name or "Sszorak Map", cfg.command or "sszorak"
local frameKey, eventKey = cfg.frameKey or "NEToolsSszorak", cfg.eventKey or "SSZORAK"
local storageKey = cfg.storageKey or "Sszorak"
local limit = cfg.rosterLimit or M.Capacity
local geometry, geometryMode, geometryButton, geometryDrag
local cc, ccCheck, ccCandidates, ccTicker = cfg.ccFilter
local handles, geometryTouched = {}, false
local frame, canvas, slider, sizeText, status, unlock, save, share
local header, panel, panelToggle, editButton, rosterScroll, rosterContent, ghost, nameValue, refresh, layoutWindow
local rosterAllowed, panelTitle, sync, verify, load, saveDialog, layoutEdit, saveHint
local layoutPicker, pickerScroll, pickerHint, pickerButtons = nil,nil,nil,{}
local draftInitialized, activeName, editMode
local draftMembers = {}
local rosterCount, previousRowHeight = 0, nil
local rosterRows, panelWidth, scrollOffset, resizing = {}, 236, 0, false
local tokens, empty, draft, incoming = {}, {}, {}, nil
local pending, moved, incomingAuthor = {}, {}, nil
local knownLeader, activeDrag, moving, cachedRows, cachedLeader
local serial, generation, announced, channelReady = 0, 0, false, false
local width, height, miniHeight = M.CanvasWidth + 32, M.CanvasHeight + 32, M.CanvasHeight + 32

local function public(v, kind)
    if issecretvalue and issecretvalue(v) then return nil end
    if type(v) == kind then return v end
end
local function config()
    if type(AutosplitCharDB) ~= "table" then AutosplitCharDB = {} end
    if type(AutosplitCharDB[dbKey]) ~= "table" then AutosplitCharDB[dbKey] = {} end
    return AutosplitCharDB[dbKey]
end
local function mapUnlocked()
    local value = config().unlocked
    if value == nil then return cfg.geometry == true end
    return value == true
end
local function setGeometry(raw)
    if not cfg.geometry then return end
    geometry = M.Geometry(raw)
    config().geometry = geometry
end
local function circle(slot)
    return geometry and geometry[slot] or M.DefaultSpot(slot)
end
local function memberIdentity(entry)
    if type(entry) ~= "table" then return end
    return M.Member(public(entry.name,"string"), public(entry.class,"string"))
end
local function memberCache()
    local db = config()
    if type(db.members) ~= "table" then db.members = {} end
    return db.members
end
local function lookupMember(guid)
    if not GetPlayerInfoByGUID then return end
    local ok, _, class, _, _, _, name, realm = pcall(GetPlayerInfoByGUID,guid)
    if not ok then return end
    name, realm = public(name,"string"), public(realm,"string")
    if not name or name == "" or name == UNKNOWNOBJECT then return end
    if not name:find("-",1,true) and realm and realm ~= "" then name = name .. "-" .. realm end
    return M.Member(name,public(class,"string"))
end
local function snapshotMembers(layout, preferred, allowLookup)
    local cache, result = memberCache(), {}
    if type(preferred) ~= "table" then preferred = nil end
    for guid in pairs(layout) do
        local cached = memberIdentity(cache[guid])
        local member = memberIdentity(preferred and preferred[guid]) or cached
        if allowLookup and (not member or not (member.class or (cached and cached.class))) then
            local known = lookupMember(guid)
            if known then cached, cache[guid] = known, known end
        end
        if member and not member.class and cached then member.class = cached.class end
        if member or cached then result[guid] = member or cached end
    end
    return result
end
local function setDraft(layout, members)
    draft, draftInitialized = M.Canonical(layout), true
    draftMembers = snapshotMembers(draft,members or draftMembers,true)
    local db = config()
    db.layout, db.layoutMembers = M.Canonical(draft), draftMembers
end
local function rememberMembers(rows)
    local db = config()
    if type(db.members) ~= "table" then db.members = {} end
    for _, row in ipairs(rows) do
        local previous = db.members[row.guid]
        db.members[row.guid] = {name=row.name, class=row.class or (type(previous) == "table" and previous.class or nil)}
    end
    -- Keep the active and saved layouts readable without accumulating old rosters forever.
    local count = 0
    for _ in pairs(db.members) do count = count + 1 end
    if count > 2600 then
        local keep = {}
        local function retain(layout) for guid in pairs(layout or {}) do keep[guid] = true end end
        retain(draft)
        for _, entry in pairs(type(db.layouts) == "table" and db.layouts or {}) do
            if type(entry) == "table" and type(entry.spots) == "table" then retain(entry.spots) end
        end
        for guid in pairs(db.members) do if not keep[guid] then db.members[guid] = nil end end
        for _, row in ipairs(rows) do db.members[row.guid] = {name=row.name, class=row.class} end
    end
    return db.members
end
local function circleScale()
    return math.max(50, math.min(170, tonumber(config().circleScale) or 100))
end
local function circleDiameter()
    local scale = frame:GetScale()
    return (scale < .40 and 24 or 31) * 1.30 * (circleScale() / 100) / scale
end
local function otherOpacity()
    if cfg.geometry then return .70 end
    local db = config()
    local percent = tonumber(db.dimPercent) or (db.dimOthers == false and 0 or 30)
    return (100 - math.max(0,math.min(100,percent))) / 100
end
local function notify(text)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff65d6abNE Tools:|r " .. text) end
end
local function fullName(unit, fallback)
    local name, realm = UnitFullName(unit)
    name, realm = public(name, "string"), public(realm, "string")
    if not name then name = public(fallback, "string") end
    if not name or name == "" or name == UNKNOWNOBJECT then return end
    if name:find("-", 1, true) then return name end
    realm = realm and realm ~= "" and realm or GetNormalizedRealmName()
    return realm and realm ~= "" and (name .. "-" .. realm) or name
end
local function normalized(name)
    local player, realm = name:match("^([^-]+)%-(.+)$")
    if not player then player, realm = name, GetNormalizedRealmName() or "" end
    return player:lower() .. "-" .. realm:gsub("[%s']", ""):lower()
end
local function roster()
    if not IsInRaid() then cachedRows, cachedLeader = nil, nil; return {}, nil, false end
    local rows, leader, seen = {}, nil, {}
    local total = public(GetNumGroupMembers(), "number") or 0
    local self = public(UnitGUID("player"), "string")
    for index = 1, math.min(total, 40) do
        local unit = "raid" .. index
        local fallback, rank, _, _, _, class = GetRaidRosterInfo(index)
        local guid = public(UnitGUID(unit), "string")
        local nativeRank = public(rank, "number")
        local name = fullName(unit, fallback)
        if M.ValidGUID(guid) and name and not seen[guid] then
            local own = guid == self
            local rankUnit = own and "player" or unit
            if nativeRank ~= 2 and public(UnitIsGroupLeader(rankUnit),"boolean") == true then nativeRank = 2
            elseif not nativeRank and UnitIsGroupAssistant and public(UnitIsGroupAssistant(rankUnit),"boolean") == true then nativeRank = 1 end
            class = public(class, "string")
            local race
            if cc then
                if not class and UnitClass then local _, token = UnitClass(unit); class=public(token,"string") end
                if UnitRace then local _, token = UnitRace(unit); race=public(token,"string") end
            end
            local row = {guid = guid, name = name, class = class, race = race,
                rank = nativeRank, own = own}
            seen[guid] = true
            rows[#rows + 1] = row
            if row.rank == 2 then leader = row end
        end
    end
    local complete = total > 0 and #rows == total and leader ~= nil
    if complete then
        cachedRows, cachedLeader = rows, leader
    elseif InCombatLockdown() and cachedRows and (not leader or leader.guid == cachedLeader.guid) then
        return cachedRows, cachedLeader, false
    end
    return rows, leader, complete
end
local function canAssign(row)
    return row and (row.rank == 2 or row.rank == 1)
end
local function mayEdit()
    return config().enabled == true and IsInRaid() and
        (public(UnitIsGroupLeader("player"), "boolean") == true or
        (UnitIsGroupAssistant and public(UnitIsGroupAssistant("player"), "boolean") == true))
end
local function mayModify()
    return editMode and mayEdit() and not InCombatLockdown()
end
local function twinCanShare(total)
    return mayEdit() and not InCombatLockdown() and not geometryDrag and total <= limit
end
local function quickCircleMove()
    return cfg.geometry and not activeDrag and not moving and mayEdit() and
        not InCombatLockdown() and IsShiftKeyDown and IsShiftKeyDown()
end
local function showPanel()
    if mayEdit() then return config().rosterOpen ~= false end
    return config().viewOptions == true
end
local function ownRow(rows)
    for _, row in ipairs(rows) do if row.own then return row end end
end
local function ccWanted()
    return cc and config().ccOnly==true
end
local function sendCC(message)
    if not cc or not channelReady or not IsInRaid() or InCombatLockdown() then return end
    local instance=LE_PARTY_CATEGORY_INSTANCE
    local channel=instance and IsInRaid(instance) and "INSTANCE_CHAT" or "RAID"
    pcall(C_ChatInfo.SendAddonMessage,prefix,message,channel)
end
local function updateCC()
    if not cc then return end
    local wanted=ccWanted()
    if ccCheck then
        ccCheck:SetChecked(config().ccOnly==true)
        ccCandidates:SetChecked(config().ccIncludePossible==true)
        ccCandidates:SetShown(not not wanted)
    end
    if not wanted or (not frame:IsShown() or not showPanel()) then
        if ccTicker then ccTicker:Cancel();ccTicker=nil end
        return
    end
    if mayEdit() and channelReady and not InCombatLockdown() then cc.Query(sendCC,false) end
    if not ccTicker and C_Timer and C_Timer.NewTicker then
        ccTicker=C_Timer.NewTicker(10,function()
            if not activeDrag and not geometryDrag then refresh() end
        end)
    end
end
local function validateSession(leader)
    local key = leader and leader.guid
    -- An unreadable roster inside an encounter is not a leadership change.
    if (key or not IsInRaid()) and key ~= knownLeader then
        knownLeader, incoming, incomingAuthor, pending, announced = key, nil, nil, {}, false
        generation = generation + 1
        if cc then cc.Reset() end
    end
end
local function color(parent, layer, r, g, b, a)
    local texture = parent:CreateTexture(nil, layer or "BACKGROUND")
    texture:SetColorTexture(r,g,b,a or 1)
    return texture
end
local function label(parent, font, point, relative, anchor, x, y, text)
    local f = parent:CreateFontString(nil, "OVERLAY", font)
    f:SetPoint(point, relative, anchor, x, y)
    f:SetText(text or "")
    return f
end
local function button(parent, text, x, y, w, click)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 25)
    b:SetPoint("BOTTOMLEFT", x, y)
    b:SetText(text)
    b:SetScript("OnClick", click)
    return b
end
local function place(token, spot)
    token:ClearAllPoints()
    local x,y = M.CanvasPoint(spot.x,spot.y)
    token:SetPoint("CENTER", canvas, "TOPLEFT", x, -y)
end
local function palette(row)
    local c = row and row.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[row.class]
    return c and c.r or .52, c and c.g or .68, c and c.b or .63
end
local function shortName(row)
    return (row.name:gsub("%-.*$", ""))
end
local font = "Fonts\\FRIZQT__.TTF"
local function nameSize()
    return math.max(11, math.min(22, tonumber(config().nameSize) or 13))
end
local function dragText()
    local s = UIParent:GetEffectiveScale()
    local x, y = GetCursorPosition()
    ghost:ClearAllPoints()
    ghost:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / s + 10, y / s + 9)
end
local function beginDrag(source)
    if geometryMode or not mayModify() or not source.row or source.row.absent then return end
    activeDrag = source
    GameTooltip:Hide()
    ghost.title:SetText(shortName(source.row))
    ghost.title:SetTextColor(palette(source.row))
    ghost:Show()
    ghost:SetScript("OnUpdate", dragText)
    dragText()
end
local function stopDrag(source, finish)
    if activeDrag ~= source then return end
    activeDrag = nil
    ghost:SetScript("OnUpdate", nil)
    ghost:Hide()
    if not finish or not source.row or not mayModify() then return end
    local left, top, scale = canvas:GetLeft(), canvas:GetTop(), canvas:GetEffectiveScale()
    if not left or not top or scale <= 0 then return end
    local x, y = GetCursorPosition()
    x, y = x / scale - left, top - y / scale
    -- Hit test against fixed circle centers. Empty space never changes an assignment.
    local closest, best
    local radius = cfg.geometry and circleDiameter() * .5 or 30
    for slot = 1, M.Capacity do
        local p = circle(slot)
        local cx,cy = M.CanvasPoint(p.x,p.y)
        local dx, dy = x - cx, y - cy
        local d = dx * dx + dy * dy
        if d <= radius * radius and (not best or d < best) then closest, best = slot, d end
    end
    if not closest then return end
    local rows, leader, complete = roster()
    validateSession(leader)
    if not complete or #rows > limit or not canAssign(ownRow(rows)) then return end
    local guid = source.row.guid
    local present
    for _, row in ipairs(rows) do if row.guid == guid then present = true; break end end
    if not present then return end
    local layout = M.Canonical(draft)
    local changed, other = M.Assign(layout, guid, closest)
    if changed then
        setDraft(layout)
        moved[guid] = true
        if other then moved[other] = true end
        refresh()
    end
end
local function wireDrag(source)
    source:RegisterForDrag("LeftButton")
    source:SetScript("OnDragStart", beginDrag)
    source:SetScript("OnDragStop", function(self) stopDrag(self, true) end)
    source:SetScript("OnHide", function(self) stopDrag(self, false) end)
end
local function rowTooltip(source)
    local row = source.row
    if not row then return end
    GameTooltip:SetOwner(source, "ANCHOR_RIGHT")
    GameTooltip:SetText(row.name)
    if row.own then GameTooltip:AddLine("Your assigned position", 0.5, 1, 0.8) end
    if row.absent then GameTooltip:AddLine("Saved assignment; player is not in the current raid.", .8,.85,.84,true) end
    if ccWanted() and source:GetParent()==rosterContent then
        local detail,verified=cc.Explain(row)
        if detail then GameTooltip:AddLine(detail,1,verified and 1 or .84,verified and 1 or .55,true) end
    end
    if mayModify() and not row.absent then GameTooltip:AddLine("Drag the name onto a circle.", 0.8, 0.85, 0.84) end
    GameTooltip:Show()
end
local function makeRosterRow()
    local b = CreateFrame("Button", nil, rosterContent)
    b.shade = color(b, "BACKGROUND", .10,.17,.17,1)
    b.shade:SetAllPoints()
    b.swatch = color(b, "ARTWORK", .72,.79,.76,1)
    b.swatch:SetSize(4, 15)
    b.swatch:SetPoint("LEFT", 3, 0)
    b.number = label(b, "GameFontHighlightSmall", "LEFT", b, "LEFT", 13, 0)
    b.name = label(b, "GameFontHighlight", "LEFT", b, "LEFT", 39, 0)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    b:SetScript("OnEnter", rowTooltip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    wireDrag(b)
    return b
end
local function renderRoster(entries, editing)
    local rowH = nameSize() + 9
    table.sort(entries, function(a,b) return a.spot.slot < b.spot.slot end)
    local listWidth = math.max(65, (panelWidth - 32) / 2)
    for i, entry in ipairs(entries) do
        local b = rosterRows[i] or makeRosterRow()
        rosterRows[i], b.row = b, entry.row
        local r,g,blue = palette(entry.row)
        b:SetSize(listWidth, rowH - 2)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", (i - 1) % 20 >= 10 and listWidth + 8 or 0, -(((i - 1) % 10) + math.floor((i - 1)/20)*10) * rowH)
        b.swatch:SetColorTexture(r,g,blue,1)
        b.number:SetText(entry.spot.slot <= M.Capacity and ("%02d"):format(entry.spot.slot) or "--")
        b.number:SetTextColor(entry.row.own and 1 or .78, entry.row.own and .85 or .84, entry.row.own and .4 or .81)
        if cfg.geometry then b.number:SetFont(font, math.max(12,nameSize()), "") end
        b.name:SetFont(font, nameSize(), "OUTLINE")
        b.name:SetWidth(listWidth - 43)
        b.name:SetText(shortName(entry.row))
        b.name:SetTextColor(r,g,blue)
        b:SetAlpha((editing or entry.row.own) and 1 or otherOpacity())
        b:Show()
    end
    for i=#entries+1,#rosterRows do rosterRows[i]:Hide(); rosterRows[i].row = nil end
    local contentH = (math.floor(#entries/20)*10 + math.min(10,#entries%20)) * rowH
    rosterContent:SetSize(listWidth*2+8, math.max(1,contentH))
    rosterScroll:SetVerticalScroll(math.min(scrollOffset, math.max(0, contentH - rosterScroll:GetHeight())))
end
local function createToken()
    local b = CreateFrame("Button", nil, canvas)
    b:SetSize(58, 54)
    b:SetHitRectInsets(2, 2, 1, 1)
    b:RegisterForDrag("LeftButton")
    b.dot = b:CreateTexture(nil, "ARTWORK")
    b.dot:SetTexture("Interface\\AddOns\\Autosplit\\SszorakToken")
    b.dot:SetSize(53, 53)
    b.dot:SetPoint("CENTER")
    b.edge = b:CreateTexture(nil, "BACKGROUND")
    b.edge:SetTexture("Interface\\AddOns\\Autosplit\\SszorakToken")
    b.edge:SetSize(58, 58)
    b.edge:SetPoint("CENTER")
    local badge = b:CreateTexture(nil, "ARTWORK", nil, 3)
    badge:SetTexture("Interface\\AddOns\\Autosplit\\SszorakToken")
    if cfg.geometry then badge:SetVertexColor(.035,.055,.07,1)
    else badge:SetVertexColor(.19, .24, .30, 1) end
    badge:SetSize(24, 24)
    badge:SetPoint("CENTER", b, "TOPLEFT", cfg.geometry and 3 or 5, cfg.geometry and -2 or -3)
    b.badge = badge
    b.number = label(b, "GameFontHighlightSmall", "CENTER", badge, "CENTER", 0, 0)
    b.name = label(b, "GameFontHighlightSmall", "CENTER", b, "CENTER", 0, -1)
    b.name:SetWidth(140)
    b.name:SetWordWrap(false)
    b:SetScript("OnEnter", rowTooltip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    wireDrag(b)
    return b
end
refresh = function(message)
    if not frame or not frame:IsShown() then return end
    local rows, leader, complete = roster()
    validateSession(leader)
    if rosterAllowed ~= not not mayEdit() then layoutWindow() end
    if activeDrag then stopDrag(activeDrag, false) end
    local total = public(GetNumGroupMembers(), "number") or 0
    local overCapacity = IsInRaid() and (total > limit or #rows > limit)
    local edit = (mayEdit() or (InCombatLockdown() and config().enabled)) and canAssign(ownRow(rows))
    local provisional
    if not cfg.geometry and (edit or mayEdit()) and not draftInitialized and #rows > 0 then
        if complete and not overCapacity then
            setDraft((M.SyncRoster(rows,{})))
        else
            local first = {}
            for i=1,math.min(#rows,M.Capacity) do first[i] = rows[i] end
            provisional = M.SyncRoster(first,{})
        end
    end
    if not edit or overCapacity then editMode,geometryMode,geometryDrag = false,false,nil end
    local editing = edit and mayModify() and complete and not overCapacity
    local layout = provisional or (draftInitialized and draft)
    local members = rememberMembers(rows)
    if draftInitialized then
        -- Fill holes in upgraded saves when the client can identify a player.
        draftMembers = snapshotMembers(draft,draftMembers,false)
        config().layoutMembers = draftMembers
    end
    local ownGUID = public(UnitGUID("player"),"string")
    local displayRows, seen = {}, {}
    for i, row in ipairs(rows) do displayRows[i], seen[row.guid] = row, true end
    for guid in pairs(layout or {}) do
        if not seen[guid] then
            local member = draftMembers[guid] or memberIdentity(members[guid])
            displayRows[#displayRows+1] = {guid=guid, name=member and member.name or "Unknown player",
                class=member and member.class, own=guid == ownGUID, absent=true}
        end
    end
    local count, own, filled, mini, entries = 0, nil, {}, frame:GetScale() < .40, {}
    for index, row in ipairs(displayRows) do
        local spot = layout and layout[row.guid]
        if spot then
            spot = circle(spot.slot)
            filled[spot.slot] = true
            entries[#entries + 1] = {row = row, spot = spot}
            count = count + 1
            local b = tokens[count] or createToken()
            tokens[count], b.row = b, row
            local r,g,blue = palette(row)
            b.dot:SetVertexColor(r,g,blue,1)
            if row.own then b.edge:SetVertexColor(1, .86, .40, 1); own = spot.slot
            else b.edge:SetVertexColor(.08, .14, .14, 1) end
            b.number:SetText(spot.slot)
            b.name:Show()
            local s = frame:GetScale()
            if cfg.geometry then
                local diameter = circleDiameter()
                b:SetSize(diameter,diameter)
                b.dot:SetSize(diameter,diameter)
                b.edge:Hide()
            end
            local badgePx = cfg.geometry and (mini and 17 or 21) or (mini and 11 or 16)
            b.badge:SetSize(badgePx / s,badgePx / s)
            b.number:SetFont(font, math.floor((cfg.geometry and (mini and 12 or 15) or (mini and 8 or 11)) / s + .5),
                cfg.geometry and "" or "OUTLINE")
            b.number:SetTextColor(1, cfg.geometry and 1 or .98, cfg.geometry and 1 or .91)
            local pixels = nameSize()
            if mini then
                pixels = row.own and math.max(10, math.min(14,pixels - 2))
                    or math.max(7, math.min(10,math.floor(pixels * .66 + .5)))
            end
            b:SetFrameLevel(canvas:GetFrameLevel() + (row.own and 5 or 2))
            b.name:SetWidth((cfg.geometry and math.max(104,pixels*8) or (mini and (row.own and 48 or 34) or 102)) / s)
            b.name:SetFont(font, math.max(12, math.floor(pixels / s + .5)), mini and "OUTLINE" or "THICKOUTLINE")
            b.name:SetTextColor(1,1,1)
            b.name:SetText(M.MapLabel(shortName(row), s, cfg.geometry and 6 or nil))
            b:SetAlpha((editing or row.own) and 1 or otherOpacity())
            place(b, spot)
            b:SetShown(not geometryMode and (not geometryDrag or geometryDrag~=handles[spot.slot]))
        elseif (edit or (cc and IsInRaid())) and not overCapacity then
            entries[#entries+1] = {row=row,spot={slot=M.Capacity+index}}
        end
    end
    for i = count + 1, #tokens do tokens[i]:Hide(); tokens[i].row = nil end
    for slot, marker in ipairs(empty) do
        place(marker,circle(slot))
        if cfg.geometry then
            local diameter = circleDiameter()
            marker:SetSize(diameter, diameter)
            marker.number:SetShown(not filled[slot])
            marker:SetShown(not filled[slot] and not geometryMode and (not geometryDrag or geometryDrag~=handles[slot]))
            marker:SetAlpha(1)
        else
            marker:SetShown(not geometryMode and not filled[slot])
            marker:SetAlpha(editing and 1 or otherOpacity())
        end
        if cfg.geometry then
            local px = math.min(mini and 14 or 17, circleDiameter() * frame:GetScale() * .68)
            marker.number:SetFont(font,math.floor(px / frame:GetScale() + .5),"")
        else
            marker.number:SetFont(font,math.floor((mini and 8 or 11) / frame:GetScale() + .5),"OUTLINE")
        end
    end
    local allowed = editing and not geometryMode
    if geometryButton then
        geometryButton:SetShown(not not mayEdit())
        geometryButton:SetEnabled(not not (mayEdit() and complete and not InCombatLockdown()))
        geometryButton:SetText(geometryMode and "Done Circles" or "Edit Circles")
        local quick = quickCircleMove()
        for slot,handle in ipairs(handles) do
            local diameter = circleDiameter()
            handle:SetSize(diameter,diameter)
            if handle~=geometryDrag then place(handle,circle(slot)) end
            local dragging = geometryDrag==handle
            handle.disk:SetShown(not not (geometryMode or dragging))
            local px = math.min(mini and 14 or 17, diameter * frame:GetScale() * .68)
            handle.number:SetFont(font,math.floor(px / frame:GetScale() + .5),"OUTLINE")
            handle.number:SetShown(not not (geometryMode or dragging))
            handle:SetShown(not not (geometryMode or dragging or quick))
        end
    end
    local canSave = mayEdit() and not InCombatLockdown() and not overCapacity and (count > 0 or cfg.geometry)
    if not canSave and saveDialog:IsShown() then saveDialog:Hide() end
    updateCC()
    if ccWanted() then
        local shown={}
        for _,entry in ipairs(entries) do
            if cc.Allows(entry.row,config().ccIncludePossible) then shown[#shown+1]=entry end
        end
        entries=shown
    end
    local rowHeight = nameSize() + 9
    if #entries ~= rosterCount or previousRowHeight ~= rowHeight then
        rosterCount, previousRowHeight = #entries, rowHeight
        if not resizing then layoutWindow() end
    end
    renderRoster(entries, editing)
    editButton:SetText(editMode and "Done Editing" or "Edit")
    editButton:SetEnabled(not not (edit and complete and not overCapacity and not InCombatLockdown()))
    save:SetShown(not not mayEdit())
    share:SetShown(not not (cfg.geometry and mayEdit() or edit))
    if sync then
        sync:SetShown(not not edit)
        sync:SetEnabled(not not allowed)
    end
    if verify then
        verify:SetShown(not not mayEdit())
        verify:SetEnabled(not not (mayEdit() and complete and not overCapacity and not InCombatLockdown() and next(draft)))
    end
    load:SetEnabled(not (mayEdit() and InCombatLockdown()))
    save:SetEnabled(not not canSave)
    local ready = (cfg.geometry and twinCanShare(total) or not cfg.geometry and allowed)
    share:SetEnabled(not not (ready and channelReady))
    status:SetText(message or (not IsInRaid() and not layout and ("Join a raid to assign the %d spots."):format(M.Capacity)
        or overCapacity and ("Preview only: reduce the roster to %d to edit."):format(limit)
        or ccWanted() and #entries==0 and (config().ccIncludePossible==true
            and "No AoE CC candidates." or "No confirmed AoE CC yet. Include possible to see unverified talents.")
        or cfg.geometry and mayEdit() and not channelReady and "Raid sharing is unavailable on this client."
        or not complete and IsInRaid() and count > 0 and "Showing the current assignments; live roster is unavailable."
        or not complete and IsInRaid() and "The raid roster is not available right now."
        or edit and ("%d/%d assigned%s"):format(count,M.Capacity, activeName and ("  |  " .. activeName) or "")
        or layout and ("%d/%d assigned  |  %s"):format(count,M.Capacity, own and ("Your spot: " .. own) or "No spot assigned to you")
        or "Waiting for your raid leader or an assistant to share a layout."))
end
local function bank()
    local db = config()
    if type(db.layouts) ~= "table" then db.layouts = {} end
    return db.layouts
end
local function bankEntries()
    local entries = {}
    for key, entry in pairs(bank()) do
        if type(entry) == "table" and M.LayoutName(entry.name) and (cfg.geometry or next(M.Canonical(entry.spots))) then
            entries[#entries+1] = {key=key, entry=entry}
        end
    end
    table.sort(entries,function(a,b)
        local an,bn = a.entry.name:lower(),b.entry.name:lower()
        if an ~= bn then return an < bn end
        return a.key < b.key
    end)
    return entries
end
local function storeLayout(name, spots, publisher, identities, layoutGeometry)
    name = M.LayoutName(name)
    if not name or (not cfg.geometry and not next(spots)) then return end
    local key = (publisher and publisher.guid or "local") .. ":" .. name:lower()
    local layouts = bank()
    if not layouts[key] then
        local count = 0
        for _ in pairs(layouts) do count=count+1 end
        if count >= 120 then return end
    end
    local canonical = M.Canonical(spots)
    layouts[key] = {name=name, spots=canonical, author=publisher and publisher.name or nil,
        members=snapshotMembers(canonical,identities,true), geometry=M.Geometry(layoutGeometry or geometry)}
    return true
end
local function capture(forSave)
    local rows, leader, complete = roster()
    validateSession(leader)
    local total = public(GetNumGroupMembers(),"number") or 0
    if total > limit or #rows > limit or InCombatLockdown() then return end
    if forSave then
        if not mayEdit() or #rows == 0 then return end
        local layout = (cfg.geometry or draftInitialized) and draft or M.SyncRoster(rows,{})
        if not layout or (not cfg.geometry and not next(layout)) then return end
        return M.Canonical(layout), complete and canAssign(ownRow(rows))
    end
    if cfg.geometry then
        if not twinCanShare(total) then return end
    elseif geometryMode or not mayModify() or not complete or not leader or not canAssign(ownRow(rows)) then
        return
    end
    return M.Canonical(draft)
end
local function sendLayout(layout, name)
    if not channelReady then
        refresh(name and "Saved on this character; raid sharing is unavailable." or "Raid sharing is unavailable.")
        return
    end
    serial = serial % 2147483646 + 1
    local publishedGeometry=geometry
    local packets = M.Encode(layout, serial, name, snapshotMembers(layout,draftMembers,true),publishedGeometry)
    if not packets then refresh("No assignments to share."); return end
    generation = generation + 1
    local ticket, partyCategory = generation, LE_PARTY_CATEGORY_INSTANCE
    local distribution = partyCategory and IsInRaid(partyCategory) and "INSTANCE_CHAT" or "RAID"
    local function transmit(i)
        if generation ~= ticket then return end
        if InCombatLockdown() or not mayEdit() then
            refresh(name and "Saved locally; raid send interrupted." or "Share interrupted. Try again after combat.")
            return
        end
        local ok, result = pcall(C_ChatInfo.SendAddonMessage, prefix, packets[i], distribution)
        local success = Enum and Enum.SendAddonMessageResult and Enum.SendAddonMessageResult.Success
        if not ok or result == false or (type(result) == "number" and success ~= nil and result ~= success) then
            refresh(name and "Saved locally; could not send to the raid." or "Could not share the layout.")
            return
        end
        if i < #packets then C_Timer.After(.23, function() transmit(i + 1) end)
        else
            if not name then
                if geometry == publishedGeometry then geometryTouched = false end
                for guid in pairs(moved) do
                    local spot, published = draft[guid],layout[guid]
                    if (not spot and not published) or (spot and published and spot.slot == published.slot) then moved[guid] = nil end
                end
            end
            refresh(name and ("Saved " .. name .. " and sent to raid.") or "Assignments sent to the raid.")
        end
    end
    refresh(name and ("Saved " .. name .. "; sending to raid.") or "Sending assignments to the raid.")
    transmit(1)
end
local function saveLayout()
    if not capture(true) then return end
    layoutPicker:Hide()
    saveHint:SetText("Enter a name for these assignments.")
    layoutEdit:SetText("")
    saveDialog:Show()
    layoutEdit:SetFocus()
end
local function commitSave()
    local name = M.LayoutName(layoutEdit:GetText())
    if not name then saveHint:SetText("Enter a layout name (1–48 bytes; no |)."); return end
    local layout, canSend = capture(true)
    if not layout or (not cfg.geometry and not next(layout)) then saveHint:SetText("There are no assignments to save."); return end
    rememberMembers(roster())
    if not storeLayout(name, layout, nil, draftMembers) then saveHint:SetText("No room for another saved layout."); return end
    saveDialog:Hide()
    setDraft(layout)
    activeName = name
    if canSend then sendLayout(layout, name)
    else refresh("Saved locally. The full raid roster is not ready to receive it.") end
end
local function shareLayout()
    local layout = capture()
    if not layout then return end
    sendLayout(layout)
end
local function syncRoster()
    if not capture() then return end
    local rows = roster()
    local result, added = M.SyncRoster(rows,draft)
    if not result then return end
    for guid, spot in pairs(result) do
        if not draft[guid] or draft[guid].slot ~= spot.slot then moved[guid] = true end
    end
    for guid in pairs(draft) do if not result[guid] then moved[guid] = true end end
    setDraft(result)
    refresh(("%d new players placed in open spots."):format(added))
end
local function verifyRoster()
    if not mayEdit() or InCombatLockdown() then return end
    local rows, _, complete = roster()
    local total = public(GetNumGroupMembers(),"number") or 0
    if not complete or total > limit or not canAssign(ownRow(rows)) then
        refresh("Could not verify a complete 20-player-or-smaller roster. No changes made.")
        return
    end
    local present, verified, removed = {}, M.Canonical(draft), 0
    for _, row in ipairs(rows) do present[row.guid] = true end
    for guid in pairs(verified) do
        if not present[guid] then
            verified[guid], moved[guid] = nil, true
            removed = removed + 1
        end
    end
    if removed > 0 then setDraft(verified) end
    refresh(removed == 0 and "Verified: all assigned players are in the raid."
        or ("Verified: cleared %d missing %s."):format(removed, removed == 1 and "player" or "players"))
end
local function chooseLayout(key)
    local entry = bank()[key]
    if not entry then return end
    rememberMembers(roster())
    setDraft(entry.spots, type(entry.members) == "table" and entry.members or {})
    entry.members = snapshotMembers(draft,draftMembers,false)
    setGeometry(entry.geometry)
    geometryTouched = cfg.geometry and true or false
    moved, activeName = {},entry.name
    layoutPicker:Hide()
    refresh("Loaded " .. entry.name .. ".")
end
local refreshPicker
local deletePopup = "NETOOLS_"..eventKey.."_DELETE_LAYOUT"
StaticPopupDialogs[deletePopup] = {
    text = [[Delete "%s" from your saved layouts? This does not change the map or other players' copies.]],
    button1 = DELETE or "Delete",
    button2 = CANCEL or "Cancel",
    timeout = 0,
    hideOnEscape = true,
    OnAccept = function(_, data)
        local layouts = bank()
        if layouts[data.key] ~= data.entry then return end
        layouts[data.key] = nil
        if layoutPicker:IsVisible() then refreshPicker() end
        refresh("Deleted " .. data.entry.name .. " from your saved layouts.")
    end,
}
local function confirmDeleteLayout(key)
    local entry = bank()[key]
    if not entry then return end
    StaticPopup_Show(deletePopup, entry.name, nil, {key = key, entry = entry})
end
refreshPicker = function()
    local entries = bankEntries()
    pickerHint:SetShown(#entries == 0)
    local body = pickerScroll:GetScrollChild()
    local listWidth = pickerScroll:GetWidth()
    for i, item in ipairs(entries) do
        local row = pickerButtons[i]
        if not row then
            local loadRow = button(body,"",0,0,198,function(self) chooseLayout(self.layoutKey) end)
            loadRow:ClearAllPoints()
            loadRow:SetPoint("TOPLEFT",0,-(i-1)*27)
            local deleteRow = button(body,"X",0,0,25,function(self) confirmDeleteLayout(self.layoutKey) end)
            deleteRow:ClearAllPoints()
            deleteRow:SetPoint("LEFT",loadRow,"RIGHT",4,0)
            deleteRow:SetScript("OnEnter",function(self)
                GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
                GameTooltip:SetText("Delete saved layout")
                GameTooltip:Show()
            end)
            deleteRow:SetScript("OnLeave",function() GameTooltip:Hide() end)
            row = {load = loadRow, delete = deleteRow}
            pickerButtons[i] = row
        end
        row.load.layoutKey, row.delete.layoutKey = item.key, item.key
        row.load:SetText(item.entry.name .. (item.entry.author and ("  (" .. item.entry.author:gsub("%-.*$","") .. ")") or ""))
        row.load:SetWidth(math.max(1,listWidth-29))
        row.load:Show()
        row.delete:Show()
    end
    for i=#entries+1,#pickerButtons do
        pickerButtons[i].load:Hide()
        pickerButtons[i].delete:Hide()
    end
    local contentHeight = math.max(1,#entries*27)
    local scroll = math.min(pickerScroll:GetVerticalScroll(),math.max(0,contentHeight-pickerScroll:GetHeight()))
    body:SetSize(listWidth,contentHeight)
    pickerScroll:UpdateScrollChildRect()
    pickerScroll:SetVerticalScroll(scroll)
end
layoutWindow = function()
    local db = config()
    local w, h = UIParent:GetSize()
    if w <= 0 or h <= 0 then return end
    rosterAllowed = not not mayEdit()
    local requested = math.max(35, math.min(130, tonumber(db.size) or 60))
    local shown = showPanel()
    local showRoster = rosterAllowed or (cc and IsInRaid())
    panelWidth = math.min(showRoster and 352 or 244, math.max(178, math.floor(w * .44)))
    local sideSpace = shown and panelWidth + 8 or 0
    local s = math.min(requested / 100,
        (w - sideSpace) / (width + 12), h / (miniHeight + 12))
    frame:SetScale(s)
    frame:SetHeight(miniHeight)
    header:SetScale(1 / s)
    header:SetWidth(canvas:GetWidth() * s)
    panel:SetScale(1 / s)
    panel:SetShown(shown)
    panelToggle.activeWash:SetShown(shown)
    panelTitle:SetText(rosterAllowed and "Raid Roster" or "Map Settings")
    rosterScroll:SetShown(showRoster)
    status:SetShown(showRoster)
    if ccCheck then
        ccCheck:ClearAllPoints()
        ccCheck:SetPoint("TOPLEFT",10,rosterAllowed and -249 or -221)
        ccCandidates:ClearAllPoints()
        ccCandidates:SetPoint("TOPLEFT",ccCheck,"BOTTOMLEFT",12,-1)
    end
    local sw = math.max(108, panelWidth - 24)
    status:SetWidth(panelWidth - 22)
    for _, control in ipairs({editButton, unlock, save, share, load, verify or geometryButton, sync}) do control:SetWidth(math.floor((panelWidth - 29) / 2)) end
    editButton:SetShown(rosterAllowed)
    unlock:ClearAllPoints()
    if rosterAllowed then unlock:SetPoint("TOPRIGHT",-10,-38)
    else unlock:SetPoint("TOPLEFT",10,-38) end
    frame:ClearAllPoints()
    local x = math.max(s * width / 2 + 5,
        math.min(w - (cfg.geometry and 0 or sideSpace) - s * width / 2 - 5, w * (tonumber(db.x) or .5)))
    local y = math.max(s * miniHeight / 2 + 5,
        math.min(h - s * miniHeight / 2 - 5, h * (tonumber(db.y) or .5)))
    frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / s, y / s)
    local mapTop = y + s * (miniHeight / 2 - 16)
    local rowsHigh = math.min(10,rosterCount) * (nameSize() + 9)
    local listTop = (cc and not rosterAllowed) and 253 or 284
    if ccWanted() then listTop = listTop + 23 end
    local listOverhead = listTop + 33
    local desiredH = showRoster and (listOverhead + rowsHigh) or (cc and (ccWanted() and 275 or 252) or 222)
    local panelTop = math.min(h - 5, math.max(math.min(desiredH + 5,398), mapTop))
    local panelH = math.min(desiredH, panelTop - 5)
    if layoutPicker then layoutPicker:SetHeight(math.min(247,panelH-12)) end
    panel:SetSize(panelWidth, panelH)
    rosterScroll:ClearAllPoints()
    rosterScroll:SetPoint("TOPLEFT",12,-listTop)
    rosterScroll:SetSize(sw, math.max(1, panelH - listOverhead))
    panel:ClearAllPoints()
    if cfg.geometry and shown and w - x - M.CanvasWidth * s / 2 < panelWidth and x > w / 2 then
        panel:SetPoint("TOPRIGHT", canvas, "TOPLEFT", 0, panelTop - mapTop)
    else
        panel:SetPoint("TOPLEFT", canvas, "TOPRIGHT", 0, panelTop - mapTop)
    end
    local actual = math.floor(s * 100 + .5)
    load:ClearAllPoints()
    load:SetPoint("TOPLEFT",10,rosterAllowed and -219 or -188)
    sizeText:SetText(actual < requested and ("%d%% (fit)"):format(actual) or ("%d%%"):format(requested))
end
local function stopMove()
    if not moving then return end
    moving = false
    frame:StopMovingOrSizing()
    local x, y = frame:GetCenter()
    local w, h = UIParent:GetSize()
    if x and y and w > 0 and h > 0 then
        local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
        config().x, config().y = x * scale / w, y * scale / h
        layoutWindow()
    end
end
local function createCircleHandles()
        for slot=1,M.Capacity do
            local b=CreateFrame("Button",nil,canvas)
            b:SetSize(37,35)
            b:SetFrameLevel(canvas:GetFrameLevel()+10)
            b:RegisterForDrag("LeftButton")
            local disk=b:CreateTexture(nil,"ARTWORK")
            disk:SetAllPoints()
            disk:SetTexture("Interface\\AddOns\\Autosplit\\SszorakToken")
            if slot <= 2 then disk:SetVertexColor(.67,.45,.04,1) else disk:SetVertexColor(.04,.37,.57,1) end
            local n=label(b,"GameFontNormal","CENTER",b,"CENTER",0,0,slot)
            n:SetTextColor(1,1,1)
            local function position()
                local left,top,scale=canvas:GetLeft(),canvas:GetTop(),canvas:GetEffectiveScale()
                if not left or not top or not scale or scale<=0 then return end
                local x,y=GetCursorPosition()
                local function clamp(v,a,z) return math.floor(math.max(a,math.min(z,v))+.5) end
                return {slot=slot,x=clamp((x/scale-left)*1000/M.CanvasWidth,50,950),
                    y=clamp((top-y/scale)*1000/M.CoordinateHeight,55,945)}
            end
            b:SetScript("OnDragStart",function(self)
                if not (geometryMode or quickCircleMove()) or not mayEdit() or InCombatLockdown() then return end
                geometryDrag=self
                refresh()
                self:SetScript("OnUpdate",function()
                    if geometryDrag==self and not InCombatLockdown() then
                        local p=position()
                        if p then place(self,p) end
                    end
                end)
            end)
            b:SetScript("OnDragStop",function(self)
                self:SetScript("OnUpdate",nil)
                if geometryDrag~=self then return end
                geometryDrag=nil
                if not mayEdit() or InCombatLockdown() then refresh(); return end
                local rows,_,complete=roster()
                local p=complete and #rows<=limit and canAssign(ownRow(rows)) and position()
                if p then
                    local nextGeometry=M.Geometry(geometry)
                    nextGeometry[slot]=p
                    setGeometry(nextGeometry)
                    geometryTouched=true
                end
                refresh()
            end)
            b:SetScript("OnHide",function(self)
                self:SetScript("OnUpdate",nil)
                if geometryDrag==self then geometryDrag=nil end
            end)
            b.disk,b.number=disk,n
            handles[slot]=b
            b:Hide()
        end
end
local function toggleGeometry()
            if not mayEdit() or InCombatLockdown() then return end
            local rows,_,complete=roster()
            if not complete or #rows>limit or not canAssign(ownRow(rows)) then return end
            if activeDrag then stopDrag(activeDrag,false) end
            geometryMode,editMode,geometryDrag=not geometryMode,false,nil
            refresh(geometryMode and "Drag the five circles to align them." or "Circle positions saved on this character.")
end
local function createLayoutDialogs()
    local function dialog(name,title,height)
        local d = CreateFrame("Frame",name,panel)
        d:SetPoint("TOPLEFT",6,-6); d:SetPoint("TOPRIGHT",-6,-6)
        d:SetHeight(height)
        d:SetFrameLevel(panel:GetFrameLevel()+16)
        d:EnableMouse(true)
        local fill = color(d,"BACKGROUND",.045,.095,.084,1)
        fill:SetAllPoints()
        label(d,"GameFontNormalLarge","TOPLEFT",d,"TOPLEFT",12,-10,title)
        local close=button(d,"X",0,0,26,function() d:Hide() end)
        close:ClearAllPoints(); close:SetPoint("TOPRIGHT",-6,-5)
        d:Hide()
        return d
    end
    saveDialog = CreateFrame("Frame",frameKey.."Save",UIParent)
    saveDialog:SetAllPoints(UIParent)
    saveDialog:SetFrameStrata("FULLSCREEN_DIALOG")
    saveDialog:EnableMouse(true)
    local veil = color(saveDialog,"BACKGROUND",.015,.025,.021,.66)
    veil:SetAllPoints()
    local card = CreateFrame("Frame",nil,saveDialog,"BackdropTemplate")
    card:SetSize(366,191)
    card:SetPoint("CENTER")
    local white = "Interface\\Buttons\\WHITE8X8"
    card:SetBackdrop({bgFile=white,edgeFile=white,edgeSize=1})
    card:SetBackdropColor(.058,.099,.087,1)
    card:SetBackdropBorderColor(.40,.56,.46,1)
    local saveTitle = label(card,"GameFontNormalLarge","TOPLEFT",card,"TOPLEFT",18,-16,"Save Layout")
    saveTitle:SetTextColor(.95,.90,.75)
    local nameLabel = label(card,"GameFontHighlight","TOPLEFT",card,"TOPLEFT",19,-50,"Layout name")
    nameLabel:SetTextColor(.86,.94,.90)
    layoutEdit = CreateFrame("EditBox",frameKey.."LayoutName",card,"BackdropTemplate")
    layoutEdit:SetPoint("TOPLEFT",18,-69); layoutEdit:SetPoint("TOPRIGHT",-18,-69)
    layoutEdit:SetHeight(33); layoutEdit:SetAutoFocus(false); layoutEdit:SetMaxLetters(48)
    layoutEdit:SetFontObject(GameFontHighlight)
    layoutEdit:SetTextInsets(9,9,0,0)
    layoutEdit:SetBackdrop({bgFile=white,edgeFile=white,edgeSize=1})
    layoutEdit:SetBackdropColor(.022,.048,.042,1)
    layoutEdit:SetBackdropBorderColor(.49,.70,.59,1)
    layoutEdit:SetScript("OnEnterPressed",commitSave)
    layoutEdit:SetScript("OnEscapePressed",function() saveDialog:Hide() end)
    saveHint = label(card,"GameFontHighlightSmall","TOPLEFT",card,"TOPLEFT",18,-112,"")
    saveHint:SetWidth(329); saveHint:SetJustifyH("LEFT")
    saveDialog:SetScript("OnHide",function() layoutEdit:ClearFocus() end)
    button(card,"Save Named Layout",18,-148,150,commitSave)
    button(card,"Cancel",178,-148,89,function() saveDialog:Hide() end)
    saveDialog:Hide()
    layoutPicker = dialog(frameKey.."Load","Saved Layouts",247)
    layoutPicker:SetScript("OnHide",function() StaticPopup_Hide(deletePopup) end)
    pickerHint = label(layoutPicker,"GameFontHighlightSmall","TOPLEFT",layoutPicker,"TOPLEFT",12,-44,"No saved layouts yet.")
    pickerScroll = CreateFrame("ScrollFrame",nil,layoutPicker)
    pickerScroll:SetPoint("TOPLEFT",10,-39)
    pickerScroll:SetPoint("BOTTOMRIGHT",-10,9)
    pickerScroll:EnableMouseWheel(true)
    local pickerBody = CreateFrame("Frame",nil,pickerScroll)
    pickerBody:SetSize(198,1)
    pickerScroll:SetScrollChild(pickerBody)
    pickerScroll:SetScript("OnSizeChanged",function()
        if layoutPicker:IsVisible() then refreshPicker() end
    end)
    pickerScroll:SetScript("OnMouseWheel",function(self,delta)
        local max = math.max(0,pickerBody:GetHeight()-self:GetHeight())
        self:SetVerticalScroll(math.max(0,math.min(max,self:GetVerticalScroll()-delta*54)))
    end)
end
local function createCanvas()
    canvas = CreateFrame("Frame", nil, frame)
    canvas:SetPoint("TOPLEFT", 16, -16)
    if cfg.geometry then
        canvas:EnableMouse(true)
        canvas:RegisterForDrag("LeftButton")
        canvas:SetScript("OnDragStart",function()
            if mapUnlocked() and not geometryMode and not activeDrag then
                moving = true
                frame:StartMoving()
            end
        end)
        canvas:SetScript("OnDragStop",stopMove)
    end
    canvas:SetSize(M.CanvasWidth, M.CanvasHeight)
    local art = canvas:CreateTexture(nil, "BACKGROUND")
    art:SetAllPoints()
    art:SetTexture("Interface\\AddOns\\Autosplit\\"..(cfg.art or "SszorakArena"))
    if cfg.texCoord then art:SetTexCoord(unpack(cfg.texCoord)) end
    for slot = 1, M.Capacity do
        local marker = CreateFrame("Frame", nil, canvas)
        marker:SetSize(37, 35)
        marker:EnableMouse(false)
        place(marker, M.DefaultSpot(slot))
        local disk = marker:CreateTexture(nil, "BACKGROUND")
        disk:SetAllPoints()
        disk:SetTexture("Interface\\AddOns\\Autosplit\\SszorakToken")
        if cfg.geometry then
            marker:SetFrameLevel(canvas:GetFrameLevel() + 1)
            if slot <= 2 then disk:SetVertexColor(1,.84,.19,1)
            else disk:SetVertexColor(.30,.84,1,1) end
        else
            disk:SetVertexColor(.09, .20, .19, .88)
        end
        local n = label(marker, "GameFontHighlightSmall", "CENTER", marker, "CENTER", 0, 0, slot)
        if cfg.geometry then n:SetTextColor(.02,.04,.04)
        else n:SetTextColor(.55, .74, .69) end
        marker.number = n
        empty[slot] = marker
    end
    if cfg.geometry then createCircleHandles() end
    if not cfg.geometry then
    local boss = canvas:CreateTexture(nil, "ARTWORK")
    boss:SetTexture("Interface\\AddOns\\Autosplit\\SszorakBoss")
    boss:SetSize(71, 84)
    local bossX,bossY = M.CanvasPoint(1000*332/755,1000*397.5/540)
    boss:SetPoint("CENTER", canvas, "TOPLEFT", bossX, -bossY)
    local flame = canvas:CreateTexture(nil, "ARTWORK")
    flame:SetTexture("Interface\\AddOns\\Autosplit\\SszorakFlame")
    flame:SetSize(27, 28)
    local flameX,flameY = M.CanvasPoint(1000*361.5/755,1000*28/540)
    flame:SetPoint("CENTER", canvas, "TOPLEFT", flameX, -flameY)
    end
end
local function installHeaderDrag()
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        if mapUnlocked() and not geometryDrag then moving = true; frame:StartMoving() end
    end)
    header:SetScript("OnDragStop", stopMove)
end
local function installUnlockButton()
    unlock = button(panel, "", 0, 0, 104, function()
        config().unlocked = not mapUnlocked()
        unlock:SetText(mapUnlocked() and "Lock" or "Unlock")
    end)
    unlock:ClearAllPoints()
    unlock:SetPoint("TOPRIGHT", -10, -38)
    unlock:SetText(mapUnlocked() and "Lock" or "Unlock")
end
local function makeSlider(caption, key, y, low, high, step, value, callback)
    label(panel, "GameFontHighlightSmall", "TOPLEFT", panel, "TOPLEFT", 12, y, caption)
    local valueText = label(panel, "GameFontHighlightSmall", "TOPRIGHT", panel, "TOPRIGHT", -12, y, "")
    local control = CreateFrame("Slider", nil, panel)
    control:SetPoint("TOPLEFT", 12, y - 16)
    control:SetPoint("TOPRIGHT", -12, y - 16)
    control:SetHeight(17)
    control:SetOrientation("HORIZONTAL")
    control:SetMinMaxValues(low, high)
    control:SetValueStep(step)
    control:SetObeyStepOnDrag(true)
    control:EnableMouse(true)
    local track = color(control, "BACKGROUND", .17,.28,.25,1)
    track:SetPoint("LEFT", 2, 0); track:SetPoint("RIGHT", -2, 0); track:SetHeight(4)
    local thumb = color(control, "OVERLAY", .47,.87,.72,1)
    thumb:SetSize(10, 15)
    control:SetThumbTexture(thumb)
    control:SetValue(math.max(low, math.min(high, tonumber(config()[key]) or value)))
    control:SetScript("OnValueChanged", function(_, n)
        config()[key] = n
        valueText:SetText(tostring(n) .. (key == "nameSize" and " pt" or "%"))
        callback()
    end)
    return control, valueText
end
local function installThirdSlider()
    if cfg.geometry then
        local control, value = makeSlider("Circle Scale","circleScale",-146,50,170,5,100,function() refresh() end)
        control.settingKey = "circleScale"
        value:SetText(("%d%%"):format(circleScale()))
    else
        local control, value = makeSlider("Other player transparency","dimPercent",-146,0,100,1,
            config().dimOthers == false and 0 or 30,function() refresh() end)
        control.settingKey = "dimPercent"
        value:SetText(("%d%%"):format(math.floor((1-otherOpacity())*100 + .5)))
    end
end
local function installCCCheckbox()
    if not cc then return end
    ccCheck=CreateFrame("CheckButton","NEToolsTwinFangsAOECC",panel,"UICheckButtonTemplate")
    ccCheck:SetSize(22,22)
    ccCheck:SetPoint("TOPLEFT",10,-249)
    label(ccCheck,"GameFontHighlightSmall","LEFT",ccCheck,"RIGHT",3,0,"AoE CC only")
    ccCheck:SetScript("OnClick",function(self)
        config().ccOnly=not not self:GetChecked()
        if mayEdit() and channelReady and config().ccOnly and not InCombatLockdown() then cc.Query(sendCC,true) end
        layoutWindow()
        refresh()
    end)
    ccCheck:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetText("AoE CC only")
        GameTooltip:AddLine("Shows only players whose current abilities are confirmed. Other players can be verified by NE Tools during a raid officer check. Circle assignments are never filtered.",1,1,1,true)
        GameTooltip:Show()
    end)
    ccCheck:SetScript("OnLeave",function() GameTooltip:Hide() end)
    ccCandidates=CreateFrame("CheckButton","NEToolsTwinFangsAOECCPossible",panel,"UICheckButtonTemplate")
    ccCandidates:SetSize(20,20)
    label(ccCandidates,"GameFontHighlightSmall","LEFT",ccCandidates,"RIGHT",3,0,"Include possible")
    ccCandidates:SetScript("OnClick",function(self)
        config().ccIncludePossible=not not self:GetChecked()
        refresh()
    end)
    ccCandidates:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetText("Include possible")
        GameTooltip:AddLine("Also show raiders whose class can learn AoE CC but whose current talents are unverified. Players who reported no AoE CC stay hidden.",1,1,1,true)
        GameTooltip:Show()
    end)
    ccCandidates:SetScript("OnLeave",function() GameTooltip:Hide() end)
    ccCandidates:Hide()
end
local function installActionButtons()
    installCCCheckbox()
    save = button(panel, "Save Layout", 10, 0, 104, saveLayout)
    save:ClearAllPoints()
    save:SetPoint("TOPLEFT", 10, -188)
    share = button(panel, "Share / Update", 0, 0, 104, shareLayout)
    share:ClearAllPoints()
    share:SetPoint("TOPRIGHT", -10, -188)
    if not cfg.geometry then
        sync = button(panel,"Sync Roster",10,-219,104,syncRoster)
        sync:ClearAllPoints(); sync:SetPoint("TOPRIGHT",-10,-219)
    end
    load = button(panel,"Load Layout",0,0,104,function()
        saveDialog:Hide()
        layoutPicker:Show()
        refreshPicker()
        pickerScroll:SetVerticalScroll(0)
    end)
    if cfg.geometry then
        geometryButton=button(panel,"Edit Circles",10,-219,104,toggleGeometry)
        geometryButton:ClearAllPoints()
        geometryButton:SetPoint("TOPRIGHT",-10,-219)
    else
    verify = button(panel,"Verify",10,-249,104,verifyRoster)
    verify:ClearAllPoints()
    verify:SetPoint("TOPRIGHT",-10,-249)
    verify:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetText("Verify against the current raid")
        GameTooltip:AddLine("Clear spots for players who left. Keep everyone else's spot.",1,1,1,true)
        GameTooltip:Show()
    end)
    verify:SetScript("OnLeave",function() GameTooltip:Hide() end)
    end
end
local function createWindow()
    if frame then return end
    frame = CreateFrame("Frame", frameKey.."Window", UIParent)
    frame:Hide()
    frame:SetSize(width, height)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetScript("OnHide", function()
        resizing, editMode,geometryMode,geometryDrag = false,false,false,nil
        if saveDialog then saveDialog:Hide() end
        if layoutPicker then layoutPicker:Hide() end
        if activeDrag then stopDrag(activeDrag, false) end
        stopMove()
    end)
    createCanvas()
    header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPRIGHT", canvas, "TOPRIGHT", 0, 0)
    header:SetHeight(22)
    header:SetFrameLevel(frame:GetFrameLevel() + 25)
    header:EnableMouse(true)
    installHeaderDrag()
    local close = CreateFrame("Button", frameKey.."Close", header, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", header, "TOPRIGHT", -2, -2)
    close:SetSize(23, 23)
    close:SetScript("OnClick", function()
        config().dismissed = true
        frame:Hide()
    end)
    panelToggle = CreateFrame("Button", frameKey.."RosterToggle", header)
    panelToggle:SetPoint("RIGHT", close, "LEFT", -2, 0)
    panelToggle:SetSize(22,22)
    local dock = color(panelToggle,"BACKGROUND",.055,.115,.104,.94)
    dock:SetAllPoints()
    panelToggle.activeWash = color(panelToggle,"ARTWORK",.34,.56,.45,.32)
    panelToggle.activeWash:SetAllPoints()
    local hover = color(panelToggle,"HIGHLIGHT",.53,.78,.69,.20)
    hover:SetAllPoints()
    local gear = panelToggle:CreateTexture(nil,"OVERLAY")
    gear:SetPoint("CENTER");gear:SetSize(16,16)
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("common-icon-settings") then
        gear:SetAtlas("common-icon-settings")
    else
        gear:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
        gear:SetTexCoord(.10,.90,.10,.90)
    end
    panelToggle:SetScript("OnClick", function()
        if mayEdit() then config().rosterOpen = not showPanel()
        else config().viewOptions = not showPanel() end
        if activeDrag then stopDrag(activeDrag, false) end
        layoutWindow()
        refresh()
    end)
    panelToggle:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(showPanel() and "Close map settings" or "Open map settings")
        GameTooltip:Show()
    end)
    panelToggle:SetScript("OnLeave", function() GameTooltip:Hide() end)

    panel = CreateFrame("Frame", frameKey.."Roster", frame)
    panel:SetFrameLevel(frame:GetFrameLevel() + 20)
    panel:EnableMouse(true)
    local fill = color(panel, "BACKGROUND", .055,.105,.096,.98)
    fill:SetAllPoints()
    panelTitle = label(panel, "GameFontNormalLarge", "TOPLEFT", panel, "TOPLEFT", 12, -12, "Map Settings")
    panelTitle:SetTextColor(.86,.94,.90)

    editButton = button(panel,"Edit",10,0,104,function()
        if not mayEdit() or InCombatLockdown() then return end
        local rows,_,complete = roster()
        if not complete or #rows > limit or not canAssign(ownRow(rows)) then return end
        if activeDrag then stopDrag(activeDrag,false) end
        if geometryMode then geometryMode,geometryDrag=false,nil end
        editMode = not editMode
        if not editMode then saveDialog:Hide() end
        refresh()
    end)
    editButton:ClearAllPoints()
    editButton:SetPoint("TOPLEFT",10,-38)
    installUnlockButton()
    slider, sizeText = makeSlider("Map size", "size", -76, 35, 130, 5, 60, function()
        -- Resizing the linked map reanchors the roster. Keep the slider still
        -- until the pointer has released it, so its track cannot chase the thumb.
        if not resizing then layoutWindow(); refresh() end
    end)
    slider:SetScript("OnMouseDown", function() resizing = true end)
    local function finishResize()
        if not resizing then return end
        resizing = false
        layoutWindow()
        refresh()
    end
    slider:SetScript("OnMouseUp", finishResize)
    slider:SetScript("OnUpdate", function(self)
        if resizing and IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
            finishResize()
        end
    end)
    local nameSlider
    nameSlider, nameValue = makeSlider("Name size", "nameSize", -116, 11, 22, 1, 13, function() refresh() end)
    nameValue:SetText(tostring(nameSize()) .. " pt")
    installThirdSlider()
    installActionButtons()
    createLayoutDialogs()
    status = label(panel, "GameFontHighlightSmall", "BOTTOMLEFT", panel, "BOTTOMLEFT", 11, 8)
    status:SetJustifyH("LEFT")
    status:SetJustifyV("BOTTOM")
    status:SetHeight(24)
    rosterScroll = CreateFrame("ScrollFrame", nil, panel)
    rosterScroll:SetPoint("TOPLEFT", 12, -284)
    rosterScroll:EnableMouseWheel(true)
    rosterContent = CreateFrame("Frame", nil, rosterScroll)
    rosterContent:SetSize(panelWidth - 24, 1)
    rosterScroll:SetScrollChild(rosterContent)
    rosterScroll:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, rosterContent:GetHeight() - self:GetHeight())
        scrollOffset = math.max(0, math.min(max, self:GetVerticalScroll() - delta * (nameSize() + 9) * 3))
        self:SetVerticalScroll(scrollOffset)
    end)
    ghost = CreateFrame("Frame", nil, UIParent)
    ghost:SetFrameStrata("TOOLTIP")
    ghost:SetSize(150, 25)
    local ghostBack = color(ghost, "BACKGROUND", .025,.065,.06,.94)
    ghostBack:SetAllPoints()
    ghost.title = label(ghost, "GameFontHighlight", "LEFT", ghost, "LEFT", 8, 0)
    ghost:Hide()
    layoutWindow()
end
addon["Open"..storageKey.."Map"] = function()
    if not config().enabled and not incoming and not next(bank()) then
        notify("Enable " .. mapName .. " in NE Tools > Raid Tools.")
        return
    end
    local _, leader = roster()
    validateSession(leader)
    if not config().enabled and not incoming and not next(bank()) then return end
    config().dismissed = nil
    createWindow()
    frame:Show()
    frame:Raise()
    layoutWindow()
    refresh()
end
addon["Set"..storageKey.."Enabled"] = function(enabled)
    config().enabled = enabled == true
    if enabled then
        addon["Open"..storageKey.."Map"]()
    elseif frame then frame:Hide() end
end
addon[storageKey.."Status"] = function()
    return config().enabled == true, (incoming ~= nil and IsInRaid()) or next(bank()) ~= nil
end
local function ensureEnabledVisible()
    local db = config()
    if db.enabled and not db.dismissed and not (frame and frame:IsShown()) then
        addon["Open"..storageKey.."Map"]()
    end
end
local events = CreateFrame("Frame")
for _, event in ipairs({"PLAYER_LOGIN", "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD",
    "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
    "CHAT_MSG_ADDON"}) do events:RegisterEvent(event) end
if cfg.geometry then events:RegisterEvent("MODIFIER_STATE_CHANGED") end
if cc then events:RegisterEvent("SPELLS_CHANGED") end
events:SetScript("OnEvent", function(_, event, p, message, channel, sender)
    if event == "PLAYER_LOGIN" then
        local db = config()
        if db.compact and db.size == nil then db.size = 35 end
        db.compact = nil
        draft = M.Canonical(config().layout)
        setGeometry(db.geometry)
        draftInitialized = type(db.layout) == "table"
        draftMembers = snapshotMembers(draft,type(db.layoutMembers) == "table" and db.layoutMembers or nil,true)
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix and C_ChatInfo.SendAddonMessage then
            local ok, result = pcall(C_ChatInfo.RegisterAddonMessagePrefix, prefix)
            local success = Enum and Enum.RegisterAddonMessagePrefixResult and Enum.RegisterAddonMessagePrefixResult.Success
            local duplicate = Enum and Enum.RegisterAddonMessagePrefixResult and Enum.RegisterAddonMessagePrefixResult.DuplicatePrefix
            channelReady = ok and (result == true or result == nil or result == success or (duplicate ~= nil and result == duplicate))
        end
        ensureEnabledVisible()
    elseif event == "CHAT_MSG_ADDON" then
        local partyCategory = LE_PARTY_CATEGORY_INSTANCE
        local distribution = partyCategory and IsInRaid(partyCategory) and "INSTANCE_CHAT" or "RAID"
        if public(p, "string") ~= prefix or public(channel, "string") ~= distribution or not IsInRaid() then return end
        sender, message = public(sender, "string"), public(message, "string")
        if not sender or not message then return end
        local rows, leader, complete = roster()
        validateSession(leader)
        if #rows > limit or (not cfg.geometry and (not complete or not leader)) then return end
        local publisher, senderKey = nil, normalized(sender)
        if cc then
            local report
            for _,row in ipairs(rows) do
                if not row.own and normalized(row.name)==senderKey then report=row;break end
            end
            local handled,changed=cc.Incoming(message,report,canAssign(report),sendCC)
            if handled then if changed and not activeDrag and not geometryDrag then refresh() end;return end
        end
        for _, row in ipairs(rows) do
            if canAssign(row) and not row.own and normalized(row.name) == senderKey then
                publisher = row
                break
            end
        end
        if not publisher then return end
        local received, named, identities, incomingGeometry
        pending[publisher.guid], received, named, identities, incomingGeometry = M.Receive(pending[publisher.guid], message, GetTime())
        if not received then return end
        rememberMembers(rows)
        if named then
            if storeLayout(named, received, publisher, identities,incomingGeometry) then
                if layoutPicker and layoutPicker:IsShown() then refreshPicker() end
                if addon["Refresh"..storageKey.."Settings"] then addon["Refresh"..storageKey.."Settings"]() end
            end
            return
        end
        if cfg.geometry and (not mayEdit() or not geometryTouched) then setGeometry(incomingGeometry) end
        incoming, incomingAuthor = received, publisher.name:gsub("%-.*$", "")
        if activeDrag then stopDrag(activeDrag, false) end
        if mayEdit() and canAssign(ownRow(rows)) then
            -- Keep locally moved coordinates when another editor sends an update.
            -- Untouched slot assignments come from their snapshot.
            local nextDraft = M.Canonical(incoming)
            M.PreserveAssignments(nextDraft, draft, moved)
            local combined = snapshotMembers(incoming,identities,true)
            for guid in pairs(moved) do
                if draftMembers[guid] then combined[guid] = draftMembers[guid] end
            end
            setDraft(nextDraft,combined)
        else
            setDraft(incoming,identities)
            moved = {}
        end
        activeName = nil
        if addon["Refresh"..storageKey.."Settings"] then addon["Refresh"..storageKey.."Settings"]() end
        if not announced and not (frame and frame:IsShown()) then
            notify("A raid leader or assistant shared the " .. mapName .. ". Type /ne " .. command .. " to view it.")
        end
        announced = true
        refresh(mayEdit() and ("Layout updated by " .. incomingAuthor .. ". Your unsent moves are kept.") or nil)
    elseif event == "SPELLS_CHANGED" then
        if frame and frame:IsShown() and not activeDrag and not geometryDrag then refresh() end
    elseif event == "MODIFIER_STATE_CHANGED" then
        if (p == "LSHIFT" or p == "RSHIFT") and frame and frame:IsShown() and not activeDrag then refresh() end
    elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
        if frame and frame:IsShown() and not resizing then layoutWindow(); refresh() end
    else
        if event == "PLAYER_REGEN_DISABLED" then geometryMode,geometryDrag=false,nil end
        if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
            local rows, leader, complete = roster()
            validateSession(leader)
            if event == "PLAYER_ENTERING_WORLD" then ensureEnabledVisible() end
            if complete then
                local permitted = {}
                for _, row in ipairs(rows) do if canAssign(row) then permitted[row.guid] = true end end
                for guid in pairs(pending) do if not permitted[guid] then pending[guid] = nil end end
            end
        end
        refresh()
    end
end)

end
addon.NewEncounterMap()
