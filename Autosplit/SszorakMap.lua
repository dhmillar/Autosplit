local _, addon = ...
local M = addon.SszorakModel
local prefix = "NET_SSZ1"
local frame, canvas, slider, sizeText, status, unlock, save, share
local header, panel, panelToggle, modeButton, rosterScroll, rosterContent, ghost, nameValue, refresh, layoutWindow
local rosterAllowed, panelTitle
local rosterRows, panelWidth, scrollOffset, resizing = {}, 236, 0, false
local tokens, empty, draft, incoming = {}, {}, {}, nil
local pending, moved, incomingAuthor = {}, {}, nil
local knownLeader, activeDrag, moving, cachedRows, cachedLeader
local serial, generation, announced, channelReady = 0, 0, false, false
local width, height, miniHeight = 700, 558, 558

local function public(v, kind)
    if issecretvalue and issecretvalue(v) then return nil end
    if type(v) == kind then return v end
end
local function config()
    if type(AutosplitCharDB) ~= "table" then AutosplitCharDB = {} end
    if type(AutosplitCharDB.sszorak) ~= "table" then AutosplitCharDB.sszorak = {} end
    return AutosplitCharDB.sszorak
end
local function isCompact() return config().compact ~= false end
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
        local name = fullName(unit, fallback)
        if M.ValidGUID(guid) and name and not seen[guid] then
            local row = {guid = guid, name = name, class = public(class, "string"),
                rank = public(rank, "number"), own = guid == self}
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
local function showPanel()
    if mayEdit() then return config().rosterOpen ~= false end
    return config().viewOptions == true
end
local function ownRow(rows)
    for _, row in ipairs(rows) do if row.own then return row end end
end
local function validateSession(leader)
    local key = leader and leader.guid
    -- An unreadable roster inside an encounter is not a leadership change.
    if (key or not IsInRaid()) and key ~= knownLeader then
        knownLeader, incoming, incomingAuthor, pending, announced = key, nil, nil, {}, false
        draft, moved = M.Copy(config().layout), {}
        generation = generation + 1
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
    token:SetPoint("CENTER", canvas, "TOPLEFT", canvas:GetWidth() * spot.x / 1000, -canvas:GetHeight() * spot.y / 1000)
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
    return math.max(11, math.min(22, tonumber(config().nameSize) or 14))
end
local function dragText()
    local s = UIParent:GetEffectiveScale()
    local x, y = GetCursorPosition()
    ghost:ClearAllPoints()
    ghost:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / s + 10, y / s + 9)
end
local function beginDrag(source)
    if isCompact() or not mayEdit() or InCombatLockdown() or not source.row or not draft[source.row.guid] then return end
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
    if not finish or not source.row or not mayEdit() or InCombatLockdown() then return end
    local left, top, scale = canvas:GetLeft(), canvas:GetTop(), canvas:GetEffectiveScale()
    if not left or not top or scale <= 0 then return end
    local x, y = GetCursorPosition()
    x, y = x / scale - left, top - y / scale
    local w, h = canvas:GetSize()
    -- Hit test against fixed circle centers. Empty space never changes an assignment.
    local closest, best
    for slot = 1, M.Capacity do
        local p = M.DefaultSpot(slot)
        local dx, dy = x - w * p.x / 1000, y - h * p.y / 1000
        local d = dx * dx + dy * dy
        if d <= 30 * 30 and (not best or d < best) then closest, best = slot, d end
    end
    if not closest then return end
    local rows, leader, complete = roster()
    validateSession(leader)
    if not complete or #rows > M.Capacity or not canAssign(ownRow(rows)) then return end
    local guid = source.row.guid
    local layout = M.FixedForRoster(rows, draft)
    local changed, other = M.Assign(layout, guid, closest)
    if changed then
        draft = layout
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
    if mayEdit() then GameTooltip:AddLine("Drag the name onto a circle.", 0.8, 0.85, 0.84) end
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
    local listWidth = math.max(108, panelWidth - 24)
    for i, entry in ipairs(entries) do
        local b = rosterRows[i] or makeRosterRow()
        rosterRows[i], b.row = b, entry.row
        local r,g,blue = palette(entry.row)
        b:SetSize(listWidth, rowH - 2)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
        b.swatch:SetColorTexture(r,g,blue,1)
        b.number:SetText(("%02d"):format(entry.spot.slot))
        b.number:SetTextColor(entry.row.own and 1 or .78, entry.row.own and .85 or .84, entry.row.own and .4 or .81)
        b.name:SetFont(font, nameSize(), "OUTLINE")
        b.name:SetWidth(listWidth - 43)
        b.name:SetText(shortName(entry.row))
        b.name:SetTextColor(r,g,blue)
        b:SetAlpha((editing or entry.row.own) and 1 or .30)
        b:Show()
    end
    for i=#entries+1,#rosterRows do rosterRows[i]:Hide(); rosterRows[i].row = nil end
    rosterContent:SetSize(listWidth, math.max(1,#entries * rowH))
    rosterScroll:SetVerticalScroll(math.min(scrollOffset, math.max(0, #entries * rowH - rosterScroll:GetHeight())))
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
    badge:SetVertexColor(.19, .24, .30, 1)
    badge:SetSize(24, 24)
    badge:SetPoint("CENTER", b, "TOPLEFT", 12, -10)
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
    local overCapacity = IsInRaid() and (total > M.Capacity or #rows > M.Capacity)
    local edit = (mayEdit() or (InCombatLockdown() and config().enabled)) and canAssign(ownRow(rows))
    if edit and complete and not overCapacity then
        -- Temporarily absent members keep their draft spot if they rejoin and
        -- the numbered spot has not been reused.
        for guid, spot in pairs(M.FixedForRoster(rows, draft)) do draft[guid] = spot end
    end
    local editing = edit and not isCompact() and complete and not overCapacity and not InCombatLockdown()
    local layout = not overCapacity and (edit and draft or incoming)
    local count, own, filled, mini, entries = 0, nil, {}, isCompact(), {}
    for _, row in ipairs(rows) do
        local spot = layout and layout[row.guid]
        if spot then
            spot = M.DefaultSpot(spot.slot)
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
            b.number:SetFontObject(mini and GameFontNormalLarge or GameFontHighlightSmall)
            b.name:Show()
            local s = frame:GetScale()
            local pixels = nameSize()
            if mini then
                pixels = row.own and math.max(10, math.min(14,pixels - 2))
                    or math.max(7, math.min(10,math.floor(pixels * .66 + .5)))
            end
            b:SetFrameLevel(canvas:GetFrameLevel() + (row.own and 5 or 2))
            b.name:SetWidth((mini and (row.own and 48 or 34) or 102) / s)
            b.name:SetFont(font, math.max(12, math.floor(pixels / s + .5)), mini and "OUTLINE" or "THICKOUTLINE")
            b.name:SetTextColor(1,1,1)
            b.name:SetText(M.MapLabel(shortName(row), s))
            b:SetAlpha((editing or row.own) and 1 or .30)
            place(b, spot)
            b:Show()
        end
    end
    for i = count + 1, #tokens do tokens[i]:Hide(); tokens[i].row = nil end
    for slot, marker in ipairs(empty) do
        marker:SetShown(not filled[slot])
        marker:SetAlpha(editing and 1 or .30)
        marker.number:SetFontObject(mini and GameFontNormalLarge or GameFontHighlightSmall)
    end
    local allowed = editing
    renderRoster(entries, editing)
    save:SetShown(not mini and not not edit)
    share:SetShown(not mini and not not edit)
    save:SetEnabled(not not allowed)
    share:SetEnabled(not not (allowed and channelReady))
    status:SetText(message or (not IsInRaid() and "Join a raid to assign the 20 Mythic spots."
        or overCapacity and "Mythic board: reduce the raid to 20 players or fewer to assign spots."
        or not complete and count > 0 and "Showing the last readable raid roster."
        or not complete and "The raid roster is not available right now."
        or edit and ("%d/20 assigned  |  Drag a name into a circle."):format(count)
        or layout and ("%d/20 assigned  |  %s"):format(count, own and ("Your spot: " .. own) or "No spot assigned to you")
        or "Waiting for your raid leader or an assistant to share a layout."))
end
local function capture()
    local rows, leader, complete = roster()
    validateSession(leader)
    if not mayEdit() or InCombatLockdown() or not complete or #rows > M.Capacity or not leader or not canAssign(ownRow(rows)) then return end
    return M.FixedForRoster(rows, draft)
end
local function saveLayout()
    local layout = capture()
    if not layout then return end
    config().layout = M.Copy(layout)
    refresh("Layout saved for this character.")
end
local function shareLayout()
    if not channelReady then return end
    local layout = capture()
    if not layout then return end
    serial = serial % 2147483646 + 1
    local packets = M.Encode(layout, serial)
    if not packets then return end
    config().layout = M.Copy(layout)
    generation = generation + 1
    local ticket, partyCategory = generation, LE_PARTY_CATEGORY_INSTANCE
    local distribution = partyCategory and IsInRaid(partyCategory) and "INSTANCE_CHAT" or "RAID"
    local function transmit(i)
        if generation ~= ticket then return end
        if InCombatLockdown() or not mayEdit() then
            refresh("Share interrupted. You can update the raid after combat.")
            return
        end
        local ok, result = pcall(C_ChatInfo.SendAddonMessage, prefix, packets[i], distribution)
        local success = Enum and Enum.SendAddonMessageResult and Enum.SendAddonMessageResult.Success
        if not ok or result == false or (type(result) == "number" and success ~= nil and result ~= success) then
            refresh("Could not share the layout. Try Share / Update again.")
            return
        end
        if i < #packets then C_Timer.After(.23, function() transmit(i + 1) end)
        else
            for guid, published in pairs(layout) do
                local spot = draft[guid]
                if spot and spot.slot == published.slot then moved[guid] = nil end
            end
            refresh("Layout saved and sent to the raid.")
        end
    end
    refresh("Sending layout to the raid…")
    transmit(1)
end
layoutWindow = function()
    local db = config()
    local w, h = UIParent:GetSize()
    if w <= 0 or h <= 0 then return end
    rosterAllowed = not not mayEdit()
    local requested, mini, shown = tonumber(db.size) or 90, isCompact(), showPanel()
    local minimapWidth = 174
    if Minimap and Minimap.GetWidth and Minimap.GetEffectiveScale then
        minimapWidth = Minimap:GetWidth() * Minimap:GetEffectiveScale() / UIParent:GetEffectiveScale()
    end
    local compactWidth = math.max(152, math.min(232, minimapWidth))
    panelWidth = math.min(244, math.max(178, math.floor(w * .44)))
    local sideSpace = shown and panelWidth + 8 or 0
    local s = math.min(mini and compactWidth / width or requested / 100,
        (w - sideSpace) / (width + 12), h / (miniHeight + 12))
    frame:SetScale(s)
    frame:SetHeight(miniHeight)
    header:SetScale(1 / s)
    header:SetWidth(canvas:GetWidth() * s)
    panel:SetScale(1 / s)
    panel:SetShown(shown)
    panelToggle.activeWash:SetShown(shown)
    panelTitle:SetText(rosterAllowed and "Raid Roster" or "Map Settings")
    rosterScroll:SetShown(rosterAllowed)
    status:SetShown(rosterAllowed)
    local sw = math.max(108, panelWidth - 24)
    status:SetWidth(panelWidth - 22)
    for _, control in ipairs({modeButton, unlock, save, share}) do control:SetWidth(math.floor((panelWidth - 29) / 2)) end
    modeButton:SetText(mini and "Expand" or "Compact")
    frame:ClearAllPoints()
    local x = math.max(s * width / 2 + 5,
        math.min(w - sideSpace - s * width / 2 - 5, w * (tonumber(db.x) or .5)))
    local y = math.max(s * miniHeight / 2 + 5,
        math.min(h - s * miniHeight / 2 - 5, h * (tonumber(db.y) or .5)))
    frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / s, y / s)
    local mapTop = y + s * (miniHeight / 2 - 64)
    local panelTop = math.min(h - 5, math.max(rosterAllowed and 300 or 165, mapTop))
    local panelH = math.min(rosterAllowed and 688 or 155, panelTop - 5)
    panel:SetSize(panelWidth, panelH)
    rosterScroll:SetSize(sw, math.max(40, panelH - 220))
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", canvas, "TOPRIGHT", 0, panelTop - mapTop)
    local actual = math.floor(s * 100 + .5)
    sizeText:SetText(mini and "Compact" or actual < requested and ("%d%% (fit)"):format(actual) or ("%d%%"):format(requested))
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
local function createWindow()
    if frame then return end
    frame = CreateFrame("Frame", "NEToolsSszorakWindow", UIParent)
    frame:Hide()
    frame:SetSize(width, height)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    tinsert(UISpecialFrames, "NEToolsSszorakWindow")
    frame:SetScript("OnHide", function()
        resizing = false
        if activeDrag then stopDrag(activeDrag, false) end
        stopMove()
    end)
    canvas = CreateFrame("Frame", nil, frame)
    canvas:SetPoint("TOPLEFT", 16, -64)
    canvas:SetSize(width - 32, 478)
    local art = canvas:CreateTexture(nil, "BACKGROUND")
    art:SetAllPoints()
    art:SetTexture("Interface\\AddOns\\Autosplit\\SszorakArena")
    for slot = 1, M.Capacity do
        local marker = CreateFrame("Frame", nil, canvas)
        marker:SetSize(37, 35)
        marker:EnableMouse(false)
        place(marker, M.DefaultSpot(slot))
        local disk = marker:CreateTexture(nil, "BACKGROUND")
        disk:SetAllPoints()
        disk:SetTexture("Interface\\AddOns\\Autosplit\\SszorakToken")
        disk:SetVertexColor(.09, .20, .19, .88)
        local n = label(marker, "GameFontHighlightSmall", "CENTER", marker, "CENTER", 0, 0, slot)
        n:SetTextColor(.55, .74, .69)
        marker.number = n
        empty[slot] = marker
    end
    local boss = canvas:CreateTexture(nil, "ARTWORK")
    boss:SetTexture("Interface\\AddOns\\Autosplit\\SszorakBoss")
    boss:SetSize(71, 84)
    boss:SetPoint("CENTER", canvas, "TOPLEFT", canvas:GetWidth() * (332/755), -canvas:GetHeight() * (397.5/540))
    local flame = canvas:CreateTexture(nil, "ARTWORK")
    flame:SetTexture("Interface\\AddOns\\Autosplit\\SszorakFlame")
    flame:SetSize(27, 28)
    flame:SetPoint("CENTER", canvas, "TOPLEFT", canvas:GetWidth() * (361.5/755), -canvas:GetHeight() * (28/540))
    header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPRIGHT", canvas, "TOPRIGHT", 0, 0)
    header:SetHeight(22)
    header:SetFrameLevel(frame:GetFrameLevel() + 25)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        if config().unlocked then moving = true; frame:StartMoving() end
    end)
    header:SetScript("OnDragStop", stopMove)
    local close = CreateFrame("Button", "NEToolsSszorakClose", header, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", header, "TOPRIGHT", -2, -2)
    close:SetSize(23, 23)
    close:SetScript("OnClick", function() frame:Hide() end)
    panelToggle = CreateFrame("Button", "NEToolsSszorakRosterToggle", header)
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

    panel = CreateFrame("Frame", "NEToolsSszorakRoster", frame)
    panel:SetFrameLevel(frame:GetFrameLevel() + 20)
    panel:EnableMouse(true)
    local fill = color(panel, "BACKGROUND", .055,.105,.096,.98)
    fill:SetAllPoints()
    panelTitle = label(panel, "GameFontNormalLarge", "TOPLEFT", panel, "TOPLEFT", 12, -12, "Map Settings")
    panelTitle:SetTextColor(.86,.94,.90)

    local function mode()
        config().compact = not isCompact()
        if activeDrag then stopDrag(activeDrag, false) end
        layoutWindow()
        refresh()
    end
    modeButton = button(panel, "Expand", 10, 0, 104, mode)
    modeButton:ClearAllPoints()
    modeButton:SetPoint("TOPLEFT", 10, -38)
    unlock = button(panel, "", 0, 0, 104, function()
        config().unlocked = not config().unlocked
        unlock:SetText(config().unlocked and "Lock" or "Unlock")
    end)
    unlock:ClearAllPoints()
    unlock:SetPoint("TOPRIGHT", -10, -38)
    unlock:SetText(config().unlocked and "Lock" or "Unlock")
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
            valueText:SetText(tostring(n) .. (key == "size" and "%" or " pt"))
            callback()
        end)
        return control, valueText
    end
    slider, sizeText = makeSlider("Expanded map size", "size", -76, 60, 130, 5, 90, function()
        -- Resizing the linked map reanchors the roster. Keep the slider still
        -- until the pointer has released it, so its track cannot chase the thumb.
        if not resizing then layoutWindow(); refresh() end
    end)
    local originalSize
    slider:SetScript("OnMouseDown", function()
        resizing = true
        originalSize = tonumber(config().size) or 90
    end)
    local function finishResize()
        if not resizing then return end
        resizing = false
        if isCompact() and config().size and config().size ~= originalSize then config().compact = false end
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
    nameSlider, nameValue = makeSlider("Name size", "nameSize", -116, 11, 22, 1, 14, function() refresh() end)
    nameValue:SetText(tostring(nameSize()) .. " pt")
    save = button(panel, "Save Layout", 10, 0, 104, saveLayout)
    save:ClearAllPoints()
    save:SetPoint("TOPLEFT", 10, -154)
    share = button(panel, "Share / Update", 0, 0, 104, shareLayout)
    share:ClearAllPoints()
    share:SetPoint("TOPRIGHT", -10, -154)
    status = label(panel, "GameFontHighlightSmall", "BOTTOMLEFT", panel, "BOTTOMLEFT", 11, 8)
    status:SetJustifyH("LEFT")
    status:SetJustifyV("BOTTOM")
    status:SetHeight(24)
    rosterScroll = CreateFrame("ScrollFrame", nil, panel)
    rosterScroll:SetPoint("TOPLEFT", 12, -189)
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
function addon.OpenSszorakMap()
    if not config().enabled and not incoming then
        notify("Enable Sszorak Map in NE Tools → Raid Tools.")
        return
    end
    local _, leader = roster()
    validateSession(leader)
    if not config().enabled and not incoming then return end
    createWindow()
    frame:Show()
    frame:Raise()
    layoutWindow()
    refresh()
end
function addon.SetSszorakEnabled(enabled)
    config().enabled = enabled == true
    if enabled then
        draft, moved = M.Copy(incoming or config().layout), {}
        addon.OpenSszorakMap()
    elseif frame then frame:Hide() end
end
function addon.SszorakStatus()
    return config().enabled == true, incoming ~= nil and IsInRaid()
end
local events = CreateFrame("Frame")
for _, event in ipairs({"PLAYER_LOGIN", "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD",
    "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
    "CHAT_MSG_ADDON"}) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, p, message, channel, sender)
    if event == "PLAYER_LOGIN" then
        draft = M.Copy(config().layout)
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix and C_ChatInfo.SendAddonMessage then
            local ok, result = pcall(C_ChatInfo.RegisterAddonMessagePrefix, prefix)
            local success = Enum and Enum.RegisterAddonMessagePrefixResult and Enum.RegisterAddonMessagePrefixResult.Success
            local duplicate = Enum and Enum.RegisterAddonMessagePrefixResult and Enum.RegisterAddonMessagePrefixResult.DuplicatePrefix
            channelReady = ok and (result == true or result == nil or result == success or (duplicate ~= nil and result == duplicate))
        end
    elseif event == "CHAT_MSG_ADDON" then
        local partyCategory = LE_PARTY_CATEGORY_INSTANCE
        local distribution = partyCategory and IsInRaid(partyCategory) and "INSTANCE_CHAT" or "RAID"
        if public(p, "string") ~= prefix or public(channel, "string") ~= distribution or not IsInRaid() then return end
        sender, message = public(sender, "string"), public(message, "string")
        if not sender or not message then return end
        local rows, leader, complete = roster()
        validateSession(leader)
        if not complete or #rows > M.Capacity or not leader then return end
        local publisher, senderKey = nil, normalized(sender)
        for _, row in ipairs(rows) do
            if canAssign(row) and not row.own and normalized(row.name) == senderKey then
                publisher = row
                break
            end
        end
        if not publisher then return end
        local received
        pending[publisher.guid], received = M.Receive(pending[publisher.guid], message, GetTime())
        if not received then return end
        incoming, incomingAuthor = received, publisher.name:gsub("%-.*$", "")
        if activeDrag then stopDrag(activeDrag, false) end
        if mayEdit() and canAssign(ownRow(rows)) then
            -- Keep locally moved coordinates when another editor sends an update.
            -- Untouched slot assignments come from their snapshot.
            local nextDraft = M.FixedForRoster(rows, incoming)
            M.PreserveAssignments(nextDraft, draft, moved)
            draft = nextDraft
        end
        if addon.RefreshSszorakSettings then addon.RefreshSszorakSettings() end
        if not announced and not (frame and frame:IsShown()) then
            notify("A raid leader or assistant shared the Sszorak Map. Type /ne sszorak to view it.")
        end
        announced = true
        refresh(mayEdit() and ("Layout updated by " .. incomingAuthor .. ". Your unsent moves are kept.") or nil)
    elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
        if frame and frame:IsShown() and not resizing then layoutWindow(); refresh() end
    else
        if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
            local rows, leader, complete = roster()
            validateSession(leader)
            if complete then
                local permitted = {}
                for _, row in ipairs(rows) do if canAssign(row) then permitted[row.guid] = true end end
                for guid in pairs(pending) do if not permitted[guid] then pending[guid] = nil end end
            end
        end
        refresh()
    end
end)
