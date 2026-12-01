local _, addon = ...
local M = addon.SszorakModel
local prefix = "NET_SSZ1"
local frame, canvas, slider, sizeText, status, unlock, save, share
local grip, subtitle, legend, sizeLabel, compactBar, fullCompact, title, closeFull, fullBackground
local tokens, empty, draft, incoming = {}, {}, {}, nil
local pending, moved, incomingAuthor = {}, {}, nil
local knownLeader, activeDrag, moving, cachedRows, cachedLeader
local serial, generation, announced, channelReady = 0, 0, false, false
local width, height, miniHeight = 700, 610, 558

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
local function updateDrag(token)
    if not mayEdit() or InCombatLockdown() then return end
    local spot, left, top = draft[token.row.guid], canvas:GetLeft(), canvas:GetTop()
    local s = canvas:GetEffectiveScale()
    if not spot or not left or not top or s <= 0 then return end
    local x, y = GetCursorPosition()
    local oldX, oldY = spot.x, spot.y
    spot.x = math.floor(math.max(50, math.min(950, (x / s - left) * 1000 / canvas:GetWidth())) + .5)
    spot.y = math.floor(math.max(55, math.min(945, (top - y / s) * 1000 / canvas:GetHeight())) + .5)
    if spot.x ~= oldX or spot.y ~= oldY then moved[token.row.guid] = true end
    place(token, spot)
end
local function stopDrag(token, finish)
    if activeDrag ~= token then return end
    if finish then updateDrag(token) end
    token:SetScript("OnUpdate", nil)
    activeDrag = nil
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
    b.rim = b:CreateTexture(nil, "ARTWORK", nil, 2)
    b.rim:SetTexture("Interface\\AddOns\\Autosplit\\SszorakRim")
    b.rim:SetSize(53, 53)
    b.rim:SetPoint("CENTER")
    local badge = b:CreateTexture(nil, "ARTWORK", nil, 3)
    badge:SetTexture("Interface\\AddOns\\Autosplit\\SszorakToken")
    badge:SetVertexColor(.19, .24, .30, 1)
    badge:SetSize(24, 24)
    badge:SetPoint("CENTER", b, "TOPLEFT", 12, -10)
    b.number = label(b, "GameFontHighlightSmall", "CENTER", badge, "CENTER", 0, 0)
    b.name = label(b, "GameFontHighlightSmall", "CENTER", b, "CENTER", 0, -1)
    b.name:SetWidth(44)
    b.name:SetWordWrap(false)
    b:SetScript("OnEnter", function()
        if not b.row then return end
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        GameTooltip:SetText(b.row.name)
        if b.row.own then GameTooltip:AddLine("Your assigned position", 0.5, 1, 0.8) end
        if mayEdit() then GameTooltip:AddLine(isCompact() and "Expand the map to edit." or "Drag to assign a position", 0.8, 0.85, 0.84) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnDragStart", function()
        if isCompact() or not mayEdit() or InCombatLockdown() or not b.row or not draft[b.row.guid] then return end
        activeDrag = b
        b:Raise()
        b:SetScript("OnUpdate", updateDrag)
        updateDrag(b)
    end)
    b:SetScript("OnDragStop", function() stopDrag(b, true) end)
    b:SetScript("OnHide", function() stopDrag(b, false) end)
    return b
end
local function refresh(message)
    if not frame or not frame:IsShown() then return end
    local rows, leader, complete = roster()
    validateSession(leader)
    if activeDrag then stopDrag(activeDrag, false) end
    local total = public(GetNumGroupMembers(), "number") or 0
    local overCapacity = IsInRaid() and (total > M.Capacity or #rows > M.Capacity)
    local edit = (mayEdit() or (InCombatLockdown() and config().enabled)) and canAssign(ownRow(rows))
    if edit and complete and not overCapacity then
        -- Temporarily absent members keep their draft spot if they rejoin and
        -- the numbered spot has not been reused.
        for guid, spot in pairs(M.Reconcile(rows, draft)) do draft[guid] = spot end
    end
    local layout = not overCapacity and (edit and draft or incoming)
    local count, own, filled, mini = 0, nil, {}, isCompact()
    for _, row in ipairs(rows) do
        local spot = layout and layout[row.guid]
        if spot then
            filled[spot.slot] = true
            count = count + 1
            local b = tokens[count] or createToken()
            tokens[count], b.row = b, row
            local c = row.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[row.class]
            b.dot:SetVertexColor(c and c.r or .28, c and c.g or .56, c and c.b or .51, 1)
            if row.own then b.edge:SetVertexColor(1, .86, .40, 1); own = spot.slot
            else b.edge:SetVertexColor(.08, .14, .14, 1) end
            b.number:SetText(spot.slot)
            b.number:SetFontObject(mini and GameFontNormalLarge or GameFontHighlightSmall)
            b.name:SetShown(not mini)
            b.name:SetText((row.name:gsub("%-.*$", "")))
            place(b, spot)
            b:Show()
        end
    end
    for i = count + 1, #tokens do tokens[i]:Hide(); tokens[i].row = nil end
    for slot, marker in ipairs(empty) do
        marker:SetShown(not filled[slot])
        marker.number:SetFontObject(mini and GameFontNormalLarge or GameFontHighlightSmall)
    end
    local allowed = edit and complete and not overCapacity and not InCombatLockdown()
    save:SetShown(not mini and not not edit)
    share:SetShown(not mini and not not edit)
    save:SetEnabled(not not allowed)
    share:SetEnabled(not not (allowed and channelReady))
    status:SetText(message or (not IsInRaid() and "Join a raid to assign the 20 Mythic spots."
        or overCapacity and "Mythic board: reduce the raid to 20 players or fewer to assign spots."
        or not complete and count > 0 and "Showing the last readable raid roster."
        or not complete and "The raid roster is not available right now."
        or edit and ("%d/20 assigned  |  Drag a marker to assign a spot."):format(count)
        or layout and ("%d/20 assigned  |  %s"):format(count, own and ("Your spot: " .. own) or "No spot assigned to you")
        or "Waiting for your raid leader or an assistant to share a layout."))
end
local function capture()
    local rows, leader, complete = roster()
    validateSession(leader)
    if not mayEdit() or InCombatLockdown() or not complete or #rows > M.Capacity or not leader or not canAssign(ownRow(rows)) then return end
    return M.Reconcile(rows, draft)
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
                if spot and spot.x == published.x and spot.y == published.y then moved[guid] = nil end
            end
            refresh("Layout saved and sent to the raid.")
        end
    end
    refresh("Sending layout to the raid…")
    transmit(1)
end
local function layoutWindow()
    local db = config()
    local w, h = UIParent:GetSize()
    if w <= 0 or h <= 0 then return end
    local requested, mini = tonumber(db.size) or 90, isCompact()
    local windowHeight = mini and miniHeight or height
    local minimapWidth = 174
    if Minimap and Minimap.GetWidth and Minimap.GetEffectiveScale then
        minimapWidth = Minimap:GetWidth() * Minimap:GetEffectiveScale() / UIParent:GetEffectiveScale()
    end
    local compactWidth = math.max(152, math.min(232, minimapWidth))
    local s = math.min(mini and compactWidth / width or requested / 100,
        w / (width + 12), h / (windowHeight + 12))
    frame:SetScale(s)
    frame:SetHeight(windowHeight)
    compactBar:SetScale(1 / s)
    compactBar:SetWidth(width * s - 4)
    compactBar:SetShown(mini)
    for _, region in ipairs({title, grip, subtitle, legend, sizeLabel, sizeText,
        slider, unlock, fullCompact, status, closeFull, fullBackground}) do region:SetShown(not mini) end
    frame:ClearAllPoints()
    local x = math.max(s * width / 2 + 5, math.min(w - s * width / 2 - 5, w * (tonumber(db.x) or .5)))
    local y = math.max(s * windowHeight / 2 + 5, math.min(h - s * windowHeight / 2 - 5, h * (tonumber(db.y) or .5)))
    frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / s, y / s)
    local actual = math.floor(s * 100 + .5)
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
    fullBackground = color(frame, "BACKGROUND", .038,.075,.074,.96)
    fullBackground:SetAllPoints()
    title = label(frame, "GameFontNormalLarge", "TOPLEFT", frame, "TOPLEFT", 17, -12, "Sszorak Map")
    title:SetTextColor(.79,.90,.85)
    closeFull = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    closeFull:SetSize(24, 22)
    closeFull:SetPoint("TOPRIGHT", -14, -8)
    closeFull:SetText("X")
    closeFull:SetScript("OnClick", function() frame:Hide() end)
    tinsert(UISpecialFrames, "NEToolsSszorakWindow")
    grip = CreateFrame("Frame", nil, frame)
    grip:SetPoint("TOPLEFT", 4, -1)
    grip:SetSize(width - 90, 31)
    grip:EnableMouse(true)
    grip:RegisterForDrag("LeftButton")
    grip:SetScript("OnDragStart", function()
        if config().unlocked then moving = true; frame:StartMoving() end
    end)
    grip:SetScript("OnDragStop", stopMove)
    frame:SetScript("OnHide", stopMove)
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
    subtitle = label(frame, "GameFontHighlightSmall", "TOPLEFT", frame, "TOPLEFT", 18, -40,
        "THE VENOMOUS ABYSS  /  20-PLAYER MYTHIC ASSIGNMENTS")
    subtitle:SetTextColor(.60, .82, .74)
    legend = label(frame, "GameFontHighlightSmall", "TOPRIGHT", frame, "TOPRIGHT", -20, -40,
        "Planning view  •  Positions approximate")
    legend:SetTextColor(.68,.75,.73)
    status = label(frame, "GameFontHighlight", "BOTTOMLEFT", frame, "BOTTOMLEFT", 18, 46)
    save = button(frame, "Save Layout", 16, 14, 114, saveLayout)
    share = button(frame, "Share / Update", 138, 14, 128, shareLayout)
    unlock = button(frame, "", 589, 14, 94, function()
        config().unlocked = not config().unlocked
        unlock:SetText(config().unlocked and "Lock" or "Unlock")
    end)
    unlock:SetText(config().unlocked and "Lock" or "Unlock")
    sizeLabel = label(frame, "GameFontHighlightSmall", "RIGHT", unlock, "LEFT", -213, 0, "Size")
    sizeText = label(frame, "GameFontNormalSmall", "RIGHT", unlock, "LEFT", -12, 0)
    slider = CreateFrame("Slider", nil, frame)
    slider:SetPoint("RIGHT", unlock, "LEFT", -64, 0)
    slider:SetSize(139, 19)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(60, 130)
    slider:SetValueStep(5)
    slider:SetObeyStepOnDrag(true)
    slider:EnableMouse(true)
    local track = color(slider, "BACKGROUND", .16,.29,.27,1)
    track:SetPoint("LEFT", 4, 0); track:SetPoint("RIGHT", -4, 0); track:SetHeight(4)
    local thumb = color(slider, "OVERLAY", .43,.85,.71,1)
    thumb:SetSize(12, 17)
    slider:SetThumbTexture(thumb)
    slider:SetValue(math.max(60, math.min(130, tonumber(config().size) or 90)))
    slider:SetScript("OnValueChanged", function(_, value)
        config().size = value
        layoutWindow()
    end)
    local function mode(mini)
        config().compact = mini
        if activeDrag then stopDrag(activeDrag, false) end
        layoutWindow()
        refresh()
    end
    fullCompact = button(frame, "Compact", 274, 14, 84, function() mode(true) end)
    compactBar = CreateFrame("Frame", nil, frame)
    compactBar:SetPoint("TOP", frame, "TOP", 0, 0)
    compactBar:SetHeight(22)
    compactBar:SetFrameLevel(frame:GetFrameLevel() + 30)
    compactBar:EnableMouse(true)
    compactBar:RegisterForDrag("LeftButton")
    compactBar:SetScript("OnDragStart", function()
        if config().unlocked then moving = true; frame:StartMoving() end
    end)
    compactBar:SetScript("OnDragStop", stopMove)
    local barArt = color(compactBar, "BACKGROUND", .035,.09,.085,.97)
    barArt:SetAllPoints()
    local compactTitle = label(compactBar, "GameFontHighlightSmall", "LEFT", compactBar, "LEFT", 5, 0, "Sszorak")
    compactTitle:SetTextColor(.69,.88,.81)
    local close = CreateFrame("Button", nil, compactBar, "UIPanelButtonTemplate")
    close:SetPoint("RIGHT", -1, 0)
    close:SetSize(20, 20)
    close:SetText("X")
    close:SetScript("OnClick", function() frame:Hide() end)
    local expand = CreateFrame("Button", nil, compactBar, "UIPanelButtonTemplate")
    expand:SetPoint("RIGHT", close, "LEFT", -3, 0)
    expand:SetSize(62, 20)
    expand:SetText("Expand")
    expand:SetScript("OnClick", function() mode(false) end)
    layoutWindow()
end
function addon.OpenSszorakMap()
    if not config().enabled and not incoming then
        notify("Enable Sszorak Map in NE Tools → General.")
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
            -- Slot numbers and all untouched positions come from their snapshot.
            local nextDraft = M.Reconcile(rows, incoming)
            for guid in pairs(moved) do
                local localSpot, sharedSpot = draft[guid], nextDraft[guid]
                if localSpot and sharedSpot then
                    sharedSpot.x, sharedSpot.y = localSpot.x, localSpot.y
                end
            end
            draft = nextDraft
        end
        if addon.RefreshSszorakSettings then addon.RefreshSszorakSettings() end
        if not announced and not (frame and frame:IsShown()) then
            notify("A raid leader or assistant shared the Sszorak Map. Type /ne sszorak to view it.")
        end
        announced = true
        refresh(mayEdit() and ("Layout updated by " .. incomingAuthor .. ". Your unsent moves are kept.") or nil)
    elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
        if frame and frame:IsShown() then layoutWindow() end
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
