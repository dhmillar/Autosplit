local _, addon = ...
local M = addon.SszorakModel
local prefix = "NET_SSZ1"
local frame, canvas, slider, sizeText, status, unlock, save, share
local tokens, draft, incoming = {}, {}, nil
local pending, knownLeader, activeDrag, moving, cachedRows, cachedLeader
local serial, generation, announced, channelReady = 0, 0, false, false
local width, height = 700, 610

local function public(v, kind)
    if issecretvalue and issecretvalue(v) then return nil end
    if type(v) == kind then return v end
end
local function config()
    if type(AutosplitCharDB) ~= "table" then AutosplitCharDB = {} end
    if type(AutosplitCharDB.sszorak) ~= "table" then AutosplitCharDB.sszorak = {} end
    return AutosplitCharDB.sszorak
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
        local name = fullName(unit, fallback)
        if M.ValidGUID(guid) and name and not seen[guid] then
            local row = {guid = guid, name = name, class = public(class, "string"), own = guid == self}
            seen[guid] = true
            rows[#rows + 1] = row
            if public(rank, "number") == 2 then leader = row end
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
local function mayEdit()
    return config().enabled == true and IsInRaid() and public(UnitIsGroupLeader("player"), "boolean") == true
end
local function validateSession(leader)
    local key = leader and leader.guid
    -- An unreadable roster inside an encounter is not a leadership change.
    if (key or not IsInRaid()) and key ~= knownLeader then
        knownLeader, incoming, pending, announced = key, nil, nil, false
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
    spot.x = math.floor(math.max(50, math.min(950, (x / s - left) * 1000 / canvas:GetWidth())) + .5)
    spot.y = math.floor(math.max(55, math.min(945, (top - y / s) * 1000 / canvas:GetHeight())) + .5)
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
    b:SetSize(54, 40)
    b:SetHitRectInsets(2, 2, 1, 1)
    b:RegisterForDrag("LeftButton")
    b.dot = b:CreateTexture(nil, "ARTWORK")
    b.dot:SetTexture("Interface\\AddOns\\Autosplit\\SszorakToken")
    b.dot:SetSize(44, 40)
    b.dot:SetPoint("CENTER")
    b.edge = b:CreateTexture(nil, "BACKGROUND")
    b.edge:SetTexture("Interface\\AddOns\\Autosplit\\SszorakToken")
    b.edge:SetSize(49, 45)
    b.edge:SetPoint("CENTER")
    b.number = label(b, "GameFontNormalSmall", "TOPLEFT", b, "TOPLEFT", 0, 0)
    b.name = label(b, "GameFontHighlightSmall", "CENTER", b, "CENTER", 0, -1)
    b.name:SetWidth(40)
    b.name:SetWordWrap(false)
    b:SetScript("OnEnter", function()
        if not b.row then return end
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        GameTooltip:SetText(b.row.name)
        if b.row.own then GameTooltip:AddLine("Your assigned position", 0.5, 1, 0.8) end
        if mayEdit() then GameTooltip:AddLine("Drag to assign a position", 0.8, 0.85, 0.84) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnDragStart", function()
        if not mayEdit() or InCombatLockdown() or not b.row or not draft[b.row.guid] then return end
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
    local edit = (mayEdit() or (InCombatLockdown() and config().enabled)) and leader and leader.own
    if edit and complete then
        -- Temporarily absent members keep their draft spot if they rejoin and
        -- the numbered spot has not been reused.
        for guid, spot in pairs(M.Reconcile(rows, draft)) do draft[guid] = spot end
    end
    local layout = edit and draft or incoming
    local count, own = 0, nil
    for _, row in ipairs(rows) do
        local spot = layout and layout[row.guid]
        if spot then
            count = count + 1
            local b = tokens[count] or createToken()
            tokens[count], b.row = b, row
            local c = row.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[row.class]
            b.dot:SetVertexColor(c and c.r or .28, c and c.g or .56, c and c.b or .51, 1)
            if row.own then b.edge:SetVertexColor(1, .86, .40, 1); own = spot.slot
            else b.edge:SetVertexColor(.08, .14, .14, 1) end
            b.number:SetText(spot.slot)
            b.name:SetText((row.name:gsub("%-.*$", "")))
            place(b, spot)
            b:Show()
        end
    end
    for i = count + 1, #tokens do tokens[i]:Hide(); tokens[i].row = nil end
    local allowed = edit and complete and not InCombatLockdown()
    save:SetShown(not not edit)
    share:SetShown(not not edit)
    save:SetEnabled(not not allowed)
    share:SetEnabled(not not (allowed and channelReady))
    status:SetText(message or (not IsInRaid() and "Join a raid to assign positions."
        or not complete and count > 0 and "Showing the last readable raid roster."
        or not complete and "The raid roster is not available right now."
        or edit and ("%d players  |  Drag a marker to assign a spot."):format(count)
        or layout and ("%d assigned  |  %s"):format(count, own and ("Your spot: " .. own) or "No spot assigned to you")
        or "Waiting for your raid leader to share a layout."))
end
local function capture()
    local rows, leader, complete = roster()
    validateSession(leader)
    if not mayEdit() or InCombatLockdown() or not complete or not leader or not leader.own then return end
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
        else refresh("Layout saved and sent to the raid.") end
    end
    refresh("Sending layout to the raid…")
    transmit(1)
end
local function layoutWindow()
    local db = config()
    local w, h = UIParent:GetSize()
    if w <= 0 or h <= 0 then return end
    local requested = tonumber(db.size) or 90
    local s = math.min(requested / 100, w / (width + 12), h / (height + 12))
    frame:SetScale(s)
    frame:ClearAllPoints()
    local x = math.max(s * width / 2 + 5, math.min(w - s * width / 2 - 5, w * (tonumber(db.x) or .5)))
    local y = math.max(s * height / 2 + 5, math.min(h - s * height / 2 - 5, h * (tonumber(db.y) or .5)))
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
    frame = CreateFrame("Frame", "NEToolsSszorakWindow", UIParent, "BasicFrameTemplateWithInset")
    frame:Hide()
    frame:SetSize(width, height)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame.TitleText:SetText("Sszorak Map")
    tinsert(UISpecialFrames, "NEToolsSszorakWindow")
    local grip = CreateFrame("Frame", nil, frame)
    grip:SetPoint("TOPLEFT", 4, -1)
    grip:SetSize(width - 140, 25)
    grip:EnableMouse(true)
    grip:RegisterForDrag("LeftButton")
    grip:SetScript("OnDragStart", function()
        if config().unlocked then moving = true; frame:StartMoving() end
    end)
    grip:SetScript("OnDragStop", stopMove)
    frame:SetScript("OnHide", stopMove)
    canvas = CreateFrame("Frame", nil, frame)
    canvas:SetPoint("TOPLEFT", 16, -64)
    canvas:SetSize(width - 32, 474)
    local art = canvas:CreateTexture(nil, "BACKGROUND")
    art:SetAllPoints()
    art:SetTexture("Interface\\AddOns\\Autosplit\\SszorakArena")
    local boss = canvas:CreateTexture(nil, "ARTWORK")
    boss:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
    boss:SetSize(24, 24)
    boss:SetPoint("CENTER", canvas, "TOPLEFT", canvas:GetWidth() * .44, -canvas:GetHeight() * .73)
    local caption = label(canvas, "GameFontNormalSmall", "TOP", boss, "BOTTOM", 0, -1, "SSZORAK")
    caption:SetTextColor(.94, .68, .41)
    local subtitle = label(frame, "GameFontHighlightSmall", "TOPLEFT", frame, "TOPLEFT", 18, -40,
        "THE VENOMOUS ABYSS  /  ASSIGNMENT MAP")
    subtitle:SetTextColor(.60, .82, .74)
    local legend = label(frame, "GameFontHighlightSmall", "TOPRIGHT", frame, "TOPRIGHT", -20, -40,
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
    label(frame, "GameFontHighlightSmall", "RIGHT", unlock, "LEFT", -213, 0, "Size")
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
        draft = M.Copy(config().layout)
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
        local _, leader, complete = roster()
        validateSession(leader)
        if not complete or not leader or leader.own or normalized(sender) ~= normalized(leader.name) then return end
        local received
        pending, received = M.Receive(pending, message, GetTime())
        if not received then return end
        incoming = received
        if addon.RefreshSszorakSettings then addon.RefreshSszorakSettings() end
        if not announced and not (frame and frame:IsShown()) then
            notify("Your raid leader shared the Sszorak Map. Type /netools sszorak to view it.")
        end
        announced = true
        refresh()
    elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
        if frame and frame:IsShown() then layoutWindow() end
    else
        if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
            local _, leader = roster()
            validateSession(leader)
        end
        refresh()
    end
end)
